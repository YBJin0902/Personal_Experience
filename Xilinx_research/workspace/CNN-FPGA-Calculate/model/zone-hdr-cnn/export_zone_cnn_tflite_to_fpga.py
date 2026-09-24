#!/usr/bin/env python3
# -*- coding: utf-8 -*-

"""
Export a full-integer TFLite model into FPGA-oriented files.

Designed for TensorFlow Lite / TensorFlow 2.12 style INT8 models.

Outputs:
  fpga_model/
    model_config.json
    operator_table.csv
    tensor_table.csv
    conv_layers.json
    add_layers.json
    weights/
      opXXX_*.npy
      opXXX_*.mem
    bias/
      opXXX_*.npy
      opXXX_*.mem
    quant/
      opXXX_*.json

Important:
- CONV_2D weight tensors in TFLite normally use [Cout, Kh, Kw, Cin].
- .mem INT8 files use 2-digit two's-complement hexadecimal.
- .mem INT32 files use 8-digit two's-complement hexadecimal.
- quantized_multiplier / shift are exported using the standard Q31
  frexp representation. Exact FPGA requantization rounding will be
  validated in the next bit-accurate stage.
"""

import argparse
import csv
import json
import math
from pathlib import Path

import numpy as np
import tensorflow as tf


# ============================================================
# Helpers
# ============================================================

def dtype_name(dtype):
    try:
        return np.dtype(dtype).name
    except Exception:
        return str(dtype)


def tensor_shape(t):
    return [int(v) for v in t["shape"]]


def qp_to_dict(t):
    qp = t["quantization_parameters"]

    scales = (
        [float(x) for x in qp["scales"].tolist()]
        if qp["scales"].size
        else []
    )

    zero_points = (
        [int(x) for x in qp["zero_points"].tolist()]
        if qp["zero_points"].size
        else []
    )

    return {
        "scales": scales,
        "zero_points": zero_points,
        "quantized_dimension": int(
            qp["quantized_dimension"]
        ),
    }


def single_scale(t):
    qp = qp_to_dict(t)

    if len(qp["scales"]) != 1:
        raise ValueError(
            f"Tensor {t['name']} does not have a single scale: "
            f"{len(qp['scales'])}"
        )

    return qp["scales"][0]


def single_zero(t):
    qp = qp_to_dict(t)

    if len(qp["zero_points"]) != 1:
        raise ValueError(
            f"Tensor {t['name']} does not have a single zero-point: "
            f"{len(qp['zero_points'])}"
        )

    return qp["zero_points"][0]


def sanitize_name(name):
    chars = []

    for c in name:
        if c.isalnum():
            chars.append(c)
        else:
            chars.append("_")

    s = "".join(chars).strip("_")

    while "__" in s:
        s = s.replace("__", "_")

    return s[:80] or "tensor"


# ============================================================
# Quantized multiplier
# ============================================================

def quantize_multiplier(real_multiplier):
    """
    Standard Q31 representation:

        real_multiplier ~= q_fixed * 2^shift / 2^31

    q_fixed is int32.

    This exports representation only. The exact rounding/saturation
    sequence must still be reproduced and validated against TFLite
    in the bit-accurate reference stage.
    """
    if real_multiplier == 0.0:
        return 0, 0

    q, shift = math.frexp(real_multiplier)

    q_fixed = int(round(q * (1 << 31)))

    if q_fixed == (1 << 31):
        q_fixed //= 2
        shift += 1

    # Keep signed int32 range.
    q_fixed = max(
        -(1 << 31),
        min((1 << 31) - 1, q_fixed)
    )

    return int(q_fixed), int(shift)


# ============================================================
# .mem writers
# ============================================================

def write_int8_mem(path, arr):
    flat = np.asarray(
        arr,
        dtype=np.int8
    ).reshape(-1)

    with open(path, "w", encoding="utf-8") as f:
        for value in flat:
            u = int(value) & 0xFF
            f.write(f"{u:02X}\n")


def write_uint8_mem(path, arr):
    flat = np.asarray(
        arr,
        dtype=np.uint8
    ).reshape(-1)

    with open(path, "w", encoding="utf-8") as f:
        for value in flat:
            f.write(f"{int(value):02X}\n")


def write_int32_mem(path, arr):
    flat = np.asarray(
        arr,
        dtype=np.int32
    ).reshape(-1)

    with open(path, "w", encoding="utf-8") as f:
        for value in flat:
            u = int(value) & 0xFFFFFFFF
            f.write(f"{u:08X}\n")


# ============================================================
# Main export
# ============================================================

def main():
    ap = argparse.ArgumentParser()

    ap.add_argument(
        "--model",
        default=(
            "model/zone_cnn_v2_int8_final/"
            "zone_cnn_v2_int8.tflite"
        )
    )

    ap.add_argument(
        "--output",
        default=(
            "model/zone_cnn_v2_int8_final/"
            "fpga_model"
        )
    )

    args = ap.parse_args()

    model_path = Path(args.model)
    output_dir = Path(args.output)

    weights_dir = output_dir / "weights"
    bias_dir = output_dir / "bias"
    quant_dir = output_dir / "quant"

    for p in (
        output_dir,
        weights_dir,
        bias_dir,
        quant_dir
    ):
        p.mkdir(
            parents=True,
            exist_ok=True
        )

    interpreter = tf.lite.Interpreter(
        model_path=str(model_path)
    )

    interpreter.allocate_tensors()

    tensor_details = interpreter.get_tensor_details()

    tensor_by_index = {
        int(t["index"]): t
        for t in tensor_details
    }

    # TensorFlow Lite Interpreter private API, widely available in TF 2.12.
    if not hasattr(interpreter, "_get_ops_details"):
        raise RuntimeError(
            "This TensorFlow Lite Interpreter does not expose "
            "_get_ops_details(). Use TensorFlow 2.12 or compatible."
        )

    ops = interpreter._get_ops_details()

    input_details = interpreter.get_input_details()
    output_details = interpreter.get_output_details()

    print("=" * 88)
    print("TFLite -> FPGA model exporter")
    print("=" * 88)
    print("Model       :", model_path)
    print("Output      :", output_dir)
    print("Operators   :", len(ops))
    print("Tensors     :", len(tensor_details))
    print("Input       :", input_details[0]["shape"],
          dtype_name(input_details[0]["dtype"]))
    print("Output      :", output_details[0]["shape"],
          dtype_name(output_details[0]["dtype"]))
    print("=" * 88)

    # --------------------------------------------------------
    # Tensor table
    # --------------------------------------------------------

    tensor_rows = []

    for t in tensor_details:
        qp = qp_to_dict(t)

        tensor_rows.append({
            "index": int(t["index"]),
            "name": t["name"],
            "shape": "x".join(
                str(v) for v in tensor_shape(t)
            ),
            "dtype": dtype_name(t["dtype"]),
            "scale_count": len(qp["scales"]),
            "scales": ";".join(
                f"{v:.17g}"
                for v in qp["scales"]
            ),
            "zero_points": ";".join(
                str(v)
                for v in qp["zero_points"]
            ),
            "quantized_dimension":
                qp["quantized_dimension"],
        })

    with open(
        output_dir / "tensor_table.csv",
        "w",
        newline="",
        encoding="utf-8"
    ) as f:
        writer = csv.DictWriter(
            f,
            fieldnames=list(
                tensor_rows[0].keys()
            )
        )
        writer.writeheader()
        writer.writerows(tensor_rows)

    # --------------------------------------------------------
    # Operator parsing
    # --------------------------------------------------------

    operator_rows = []
    conv_layers = []
    add_layers = []

    for op_index, op in enumerate(ops):
        op_name = op["op_name"]

        input_indices = [
            int(x)
            for x in op["inputs"]
            if int(x) >= 0
        ]

        output_indices = [
            int(x)
            for x in op["outputs"]
            if int(x) >= 0
        ]

        input_names = [
            tensor_by_index[i]["name"]
            for i in input_indices
        ]

        output_names = [
            tensor_by_index[i]["name"]
            for i in output_indices
        ]

        operator_rows.append({
            "op_index": op_index,
            "op_name": op_name,
            "input_indices": ";".join(
                str(x)
                for x in input_indices
            ),
            "input_names": " | ".join(
                input_names
            ),
            "output_indices": ";".join(
                str(x)
                for x in output_indices
            ),
            "output_names": " | ".join(
                output_names
            ),
        })

        # ----------------------------------------------------
        # CONV_2D
        # ----------------------------------------------------

        if op_name == "CONV_2D":
            if len(input_indices) < 2:
                raise RuntimeError(
                    f"CONV_2D op {op_index} has too few inputs."
                )

            act_idx = input_indices[0]
            weight_idx = input_indices[1]

            bias_idx = (
                input_indices[2]
                if len(input_indices) >= 3
                else None
            )

            out_idx = output_indices[0]

            act_t = tensor_by_index[act_idx]
            weight_t = tensor_by_index[weight_idx]
            out_t = tensor_by_index[out_idx]

            weight = interpreter.get_tensor(
                weight_idx
            )

            if weight.dtype != np.int8:
                raise RuntimeError(
                    f"Conv op {op_index} weight is "
                    f"{weight.dtype}, expected int8."
                )

            bias = None
            bias_t = None

            if bias_idx is not None:
                bias_t = tensor_by_index[bias_idx]
                bias = interpreter.get_tensor(
                    bias_idx
                )

            act_scale = single_scale(act_t)
            act_zero = single_zero(act_t)

            out_scale = single_scale(out_t)
            out_zero = single_zero(out_t)

            weight_qp = qp_to_dict(weight_t)

            weight_scales = weight_qp["scales"]
            weight_zeros = weight_qp["zero_points"]

            if not weight_scales:
                raise RuntimeError(
                    f"Conv op {op_index} has no weight scales."
                )

            # TFLite Conv weight is typically:
            # [Cout, Kh, Kw, Cin]
            cout = int(weight.shape[0])

            if len(weight_scales) == 1:
                weight_scales = (
                    weight_scales * cout
                )

            if len(weight_zeros) == 1:
                weight_zeros = (
                    weight_zeros * cout
                )

            if len(weight_scales) != cout:
                raise RuntimeError(
                    f"Conv op {op_index}: weight scale count "
                    f"{len(weight_scales)} != Cout {cout}"
                )

            real_multipliers = []
            quantized_multipliers = []
            shifts = []

            for ws in weight_scales:
                rm = (
                    act_scale
                    * float(ws)
                    / out_scale
                )

                qm, sh = quantize_multiplier(
                    rm
                )

                real_multipliers.append(
                    float(rm)
                )

                quantized_multipliers.append(
                    int(qm)
                )

                shifts.append(
                    int(sh)
                )

            stem = (
                f"op{op_index:03d}_"
                f"{sanitize_name(out_t['name'])}"
            )

            np.save(
                weights_dir /
                f"{stem}_weight.npy",
                weight
            )

            write_int8_mem(
                weights_dir /
                f"{stem}_weight.mem",
                weight
            )

            if bias is not None:
                np.save(
                    bias_dir /
                    f"{stem}_bias.npy",
                    bias
                )

                if bias.dtype != np.int32:
                    raise RuntimeError(
                        f"Conv op {op_index} bias is "
                        f"{bias.dtype}, expected int32."
                    )

                write_int32_mem(
                    bias_dir /
                    f"{stem}_bias.mem",
                    bias
                )

            qinfo = {
                "op_index": op_index,
                "op_name": op_name,

                "input_tensor": {
                    "index": act_idx,
                    "name": act_t["name"],
                    "shape": tensor_shape(act_t),
                    "dtype": dtype_name(
                        act_t["dtype"]
                    ),
                    "scale": act_scale,
                    "zero_point": act_zero,
                },

                "weight_tensor": {
                    "index": weight_idx,
                    "name": weight_t["name"],
                    "shape": list(
                        map(int, weight.shape)
                    ),
                    "dtype": dtype_name(
                        weight.dtype
                    ),
                    "layout": "OHWI",
                    "scales": weight_scales,
                    "zero_points": weight_zeros,
                    "quantized_dimension":
                        weight_qp[
                            "quantized_dimension"
                        ],
                },

                "bias_tensor": (
                    {
                        "index": bias_idx,
                        "name": bias_t["name"],
                        "shape": list(
                            map(int, bias.shape)
                        ),
                        "dtype": dtype_name(
                            bias.dtype
                        ),
                        "quantization":
                            qp_to_dict(bias_t),
                    }
                    if bias is not None
                    else None
                ),

                "output_tensor": {
                    "index": out_idx,
                    "name": out_t["name"],
                    "shape": tensor_shape(out_t),
                    "dtype": dtype_name(
                        out_t["dtype"]
                    ),
                    "scale": out_scale,
                    "zero_point": out_zero,
                },

                "requantization": {
                    "real_multiplier":
                        real_multipliers,
                    "quantized_multiplier_q31":
                        quantized_multipliers,
                    "shift":
                        shifts,
                    "formula":
                        (
                            "real ~= "
                            "q31 * 2^shift / 2^31"
                        ),
                },

                "files": {
                    "weight_npy":
                        str(
                            Path("weights") /
                            f"{stem}_weight.npy"
                        ),
                    "weight_mem":
                        str(
                            Path("weights") /
                            f"{stem}_weight.mem"
                        ),
                    "bias_npy":
                        (
                            str(
                                Path("bias") /
                                f"{stem}_bias.npy"
                            )
                            if bias is not None
                            else None
                        ),
                    "bias_mem":
                        (
                            str(
                                Path("bias") /
                                f"{stem}_bias.mem"
                            )
                            if bias is not None
                            else None
                        ),
                },
            }

            (
                quant_dir /
                f"{stem}_quant.json"
            ).write_text(
                json.dumps(
                    qinfo,
                    indent=2
                ),
                encoding="utf-8"
            )

            conv_layers.append(qinfo)

        # ----------------------------------------------------
        # ADD
        # ----------------------------------------------------

        elif op_name == "ADD":
            if len(input_indices) != 2:
                raise RuntimeError(
                    f"ADD op {op_index} expected 2 inputs, "
                    f"got {len(input_indices)}"
                )

            a_t = tensor_by_index[
                input_indices[0]
            ]
            b_t = tensor_by_index[
                input_indices[1]
            ]
            o_t = tensor_by_index[
                output_indices[0]
            ]

            add_info = {
                "op_index": op_index,
                "op_name": "ADD",
                "input_a": {
                    "index": int(a_t["index"]),
                    "name": a_t["name"],
                    "shape": tensor_shape(a_t),
                    "dtype": dtype_name(
                        a_t["dtype"]
                    ),
                    "quantization":
                        qp_to_dict(a_t),
                },
                "input_b": {
                    "index": int(b_t["index"]),
                    "name": b_t["name"],
                    "shape": tensor_shape(b_t),
                    "dtype": dtype_name(
                        b_t["dtype"]
                    ),
                    "quantization":
                        qp_to_dict(b_t),
                },
                "output": {
                    "index": int(o_t["index"]),
                    "name": o_t["name"],
                    "shape": tensor_shape(o_t),
                    "dtype": dtype_name(
                        o_t["dtype"]
                    ),
                    "quantization":
                        qp_to_dict(o_t),
                },
            }

            add_layers.append(
                add_info
            )

            stem = (
                f"op{op_index:03d}_ADD"
            )

            (
                quant_dir /
                f"{stem}_quant.json"
            ).write_text(
                json.dumps(
                    add_info,
                    indent=2
                ),
                encoding="utf-8"
            )

    # --------------------------------------------------------
    # Tables / model config
    # --------------------------------------------------------

    with open(
        output_dir /
        "operator_table.csv",
        "w",
        newline="",
        encoding="utf-8"
    ) as f:
        writer = csv.DictWriter(
            f,
            fieldnames=list(
                operator_rows[0].keys()
            )
        )
        writer.writeheader()
        writer.writerows(
            operator_rows
        )

    (
        output_dir /
        "conv_layers.json"
    ).write_text(
        json.dumps(
            conv_layers,
            indent=2
        ),
        encoding="utf-8"
    )

    (
        output_dir /
        "add_layers.json"
    ).write_text(
        json.dumps(
            add_layers,
            indent=2
        ),
        encoding="utf-8"
    )

    model_config = {
        "source_model": str(
            model_path
        ),
        "tensorflow_version":
            tf.__version__,
        "operator_count":
            len(ops),
        "tensor_count":
            len(tensor_details),
        "conv_count":
            len(conv_layers),
        "add_count":
            len(add_layers),

        "input": {
            "index": int(
                input_details[0]["index"]
            ),
            "name":
                input_details[0]["name"],
            "shape":
                tensor_shape(
                    input_details[0]
                ),
            "dtype":
                dtype_name(
                    input_details[0][
                        "dtype"
                    ]
                ),
            "quantization":
                qp_to_dict(
                    input_details[0]
                ),
        },

        "output": {
            "index": int(
                output_details[0][
                    "index"
                ]
            ),
            "name":
                output_details[0]["name"],
            "shape":
                tensor_shape(
                    output_details[0]
                ),
            "dtype":
                dtype_name(
                    output_details[0][
                        "dtype"
                    ]
                ),
            "quantization":
                qp_to_dict(
                    output_details[0]
                ),
        },

        "fpga_target": {
            "grid_height": 8,
            "grid_width": 24,
            "input_channels": 3,
            "output_channels": 1,
            "weight_format": "int8",
            "bias_format": "int32",
            "accumulator_format":
                "int32",
            "weight_layout":
                "OHWI",
            "mem_format":
                "two_complement_hex_one_value_per_line",
        },
    }

    (
        output_dir /
        "model_config.json"
    ).write_text(
        json.dumps(
            model_config,
            indent=2
        ),
        encoding="utf-8"
    )

    # --------------------------------------------------------
    # Console summary
    # --------------------------------------------------------

    print()
    print("=" * 88)
    print("EXPORT COMPLETE")
    print("=" * 88)
    print(
        f"CONV_2D operators : "
        f"{len(conv_layers)}"
    )
    print(
        f"ADD operators     : "
        f"{len(add_layers)}"
    )

    print()
    print("Operator sequence:")

    for row in operator_rows:
        print(
            f"  OP {row['op_index']:02d} "
            f"{row['op_name']:<16} "
            f"-> {row['output_names']}"
        )

    print()
    print("FPGA model package:")
    print(output_dir)
    print("=" * 88)


if __name__ == "__main__":
    main()
