#!/usr/bin/env python3
# -*- coding: utf-8 -*-

import argparse
import math
from pathlib import Path

import numpy as np
import tensorflow as tf


INT32_MIN = -(1 << 31)
INT32_MAX = (1 << 31) - 1


# ============================================================
# Utility
# ============================================================

def to_unsigned(value, bits):
    return int(value) & ((1 << bits) - 1)


def write_int8_mem(path, values):
    values = np.asarray(values).reshape(-1)

    with path.open("w", encoding="ascii") as f:
        for v in values:
            f.write(
                f"{to_unsigned(int(v), 8):02X}\n"
            )


def write_uint8_mem(path, values):
    values = np.asarray(values).reshape(-1)

    with path.open("w", encoding="ascii") as f:
        for v in values:
            f.write(
                f"{int(v) & 0xFF:02X}\n"
            )


def find_tensor(details, index):

    for d in details:

        if int(d["index"]) == int(index):
            return d

    raise KeyError(
        f"Tensor index {index} not found"
    )


def tensor_quant(detail):

    scale, zp = detail["quantization"]

    return (
        float(scale),
        int(zp)
    )


# ============================================================
# Quantized multiplier
# ============================================================

def quantize_multiplier(real_multiplier):

    if real_multiplier == 0.0:
        return 0, 0

    significand, shift = math.frexp(
        float(real_multiplier)
    )

    q_fixed = int(
        math.floor(
            significand
            * (1 << 31)
            + 0.5
        )
    )

    if q_fixed == (1 << 31):

        q_fixed //= 2
        shift += 1

    if shift < -31:
        return 0, 0

    if shift > 30:

        raise RuntimeError(
            f"Invalid shift={shift}"
        )

    return (
        int(q_fixed),
        int(shift)
    )


# ============================================================
# TFLite ADD parameters
#
# Same formula already used by the verified quantized_add
# golden-vector generator.
# ============================================================

def build_add_params(
    scale_a,
    zp_a,
    scale_b,
    zp_b,
    scale_out,
    zp_out
):

    left_shift = 20

    twice_max_input_scale = (
        2.0
        *
        max(
            scale_a,
            scale_b
        )
    )

    real_a_multiplier = (
        scale_a
        /
        twice_max_input_scale
    )

    real_b_multiplier = (
        scale_b
        /
        twice_max_input_scale
    )

    real_output_multiplier = (
        twice_max_input_scale
        /
        (
            (1 << left_shift)
            * scale_out
        )
    )

    a_multiplier, a_shift = (
        quantize_multiplier(
            real_a_multiplier
        )
    )

    b_multiplier, b_shift = (
        quantize_multiplier(
            real_b_multiplier
        )
    )

    output_multiplier, output_shift = (
        quantize_multiplier(
            real_output_multiplier
        )
    )

    return {
        "left_shift":
            left_shift,

        "a_zero_point":
            int(zp_a),

        "b_zero_point":
            int(zp_b),

        "output_zero_point":
            int(zp_out),

        "a_multiplier":
            int(a_multiplier),

        "a_shift":
            int(a_shift),

        "b_multiplier":
            int(b_multiplier),

        "b_shift":
            int(b_shift),

        "output_multiplier":
            int(output_multiplier),

        "output_shift":
            int(output_shift),
    }


# ============================================================
# External model input
# ============================================================

def quantize_external_input(
    x,
    input_detail
):

    scale, zp = (
        input_detail["quantization"]
    )

    dtype = input_detail["dtype"]

    q = np.round(
        np.asarray(
            x,
            dtype=np.float32
        )
        / float(scale)
        + int(zp)
    )

    info = np.iinfo(dtype)

    return np.clip(
        q,
        info.min,
        info.max
    ).astype(
        dtype
    )


# ============================================================
# Export ADD
# ============================================================

def export_add(
    interpreter,
    details,
    ops,
    op_index,
    output_root
):

    op = ops[op_index]

    if op["op_name"] != "ADD":

        raise RuntimeError(
            f"OP{op_index} expected ADD, "
            f"got {op['op_name']}"
        )

    input_indices = list(
        op["inputs"]
    )

    output_indices = list(
        op["outputs"]
    )

    a_idx = int(
        input_indices[0]
    )

    b_idx = int(
        input_indices[1]
    )

    out_idx = int(
        output_indices[0]
    )

    a_detail = find_tensor(
        details,
        a_idx
    )

    b_detail = find_tensor(
        details,
        b_idx
    )

    out_detail = find_tensor(
        details,
        out_idx
    )

    scale_a, zp_a = tensor_quant(
        a_detail
    )

    scale_b, zp_b = tensor_quant(
        b_detail
    )

    scale_out, zp_out = tensor_quant(
        out_detail
    )

    params = build_add_params(
        scale_a,
        zp_a,
        scale_b,
        zp_b,
        scale_out,
        zp_out
    )

    # ========================================================
    # Activation
    #
    # Frozen graph:
    #
    # OP5 = residual ADD + fused ReLU
    # OP8 = baseline + correction, no fused activation
    # ========================================================

    if op_index == 5:

        activation_min = max(
            -128,
            zp_out
        )

        activation_max = 127

    else:

        activation_min = -128
        activation_max = 127

    # ========================================================
    # Runtime tensors
    # ========================================================

    a_tensor = interpreter.get_tensor(
        a_idx
    )

    b_tensor = interpreter.get_tensor(
        b_idx
    )

    out_tensor = interpreter.get_tensor(
        out_idx
    )

    if a_tensor.dtype != np.int8:
        raise RuntimeError(
            f"OP{op_index} input A not int8"
        )

    if b_tensor.dtype != np.int8:
        raise RuntimeError(
            f"OP{op_index} input B not int8"
        )

    if out_tensor.dtype != np.int8:
        raise RuntimeError(
            f"OP{op_index} output not int8"
        )

    # ========================================================
    # Directory
    # ========================================================

    tag = f"op{op_index:03d}"

    out_dir = (
        output_root
        /
        tag
    )

    out_dir.mkdir(
        parents=True,
        exist_ok=True
    )

    # ========================================================
    # Golden tensors
    # ========================================================

    write_int8_mem(
        out_dir
        /
        f"{tag}_input_a.mem",
        a_tensor
    )

    write_int8_mem(
        out_dir
        /
        f"{tag}_input_b.mem",
        b_tensor
    )

    write_int8_mem(
        out_dir
        /
        f"{tag}_output_golden.mem",
        out_tensor
    )

    # ========================================================
    # Config
    # ========================================================

    config_file = (
        out_dir
        /
        f"{tag}_config.vh"
    )

    macro = f"OP{op_index}"

    with config_file.open(
        "w",
        encoding="ascii"
    ) as f:

        guard = (
            f"{tag.upper()}_CONFIG_VH"
        )

        f.write(
            f"`ifndef {guard}\n"
        )

        f.write(
            f"`define {guard}\n\n"
        )

        f.write(
            f"`define {macro}_ELEMENTS "
            f"{out_tensor.size}\n\n"
        )

        f.write(
            f"`define {macro}_A_ZP "
            f"{params['a_zero_point']}\n"
        )

        f.write(
            f"`define {macro}_B_ZP "
            f"{params['b_zero_point']}\n"
        )

        f.write(
            f"`define {macro}_OUT_ZP "
            f"{params['output_zero_point']}\n\n"
        )

        f.write(
            f"`define {macro}_A_MULT "
            f"{params['a_multiplier']}\n"
        )

        f.write(
            f"`define {macro}_A_SHIFT "
            f"{params['a_shift']}\n\n"
        )

        f.write(
            f"`define {macro}_B_MULT "
            f"{params['b_multiplier']}\n"
        )

        f.write(
            f"`define {macro}_B_SHIFT "
            f"{params['b_shift']}\n\n"
        )

        f.write(
            f"`define {macro}_OUT_MULT "
            f"{params['output_multiplier']}\n"
        )

        f.write(
            f"`define {macro}_OUT_SHIFT "
            f"{params['output_shift']}\n\n"
        )

        f.write(
            f"`define {macro}_ACT_MIN "
            f"{activation_min}\n"
        )

        f.write(
            f"`define {macro}_ACT_MAX "
            f"{activation_max}\n\n"
        )

        f.write(
            f"`define {macro}_A_TENSOR "
            f"{a_idx}\n"
        )

        f.write(
            f"`define {macro}_B_TENSOR "
            f"{b_idx}\n"
        )

        f.write(
            f"`define {macro}_OUT_TENSOR "
            f"{out_idx}\n\n"
        )

        f.write(
            "`endif\n"
        )

    # ========================================================
    # Console report
    # ========================================================

    print()
    print(
        "=" * 90
    )

    print(
        f"OP{op_index} ADD"
    )

    print(
        "=" * 90
    )

    print(
        "A tensor :",
        a_idx,
        a_detail["name"]
    )

    print(
        "B tensor :",
        b_idx,
        b_detail["name"]
    )

    print(
        "Output   :",
        out_idx,
        out_detail["name"]
    )

    print(
        "Elements :",
        out_tensor.size
    )

    print(
        "A q      :",
        scale_a,
        zp_a
    )

    print(
        "B q      :",
        scale_b,
        zp_b
    )

    print(
        "OUT q    :",
        scale_out,
        zp_out
    )

    print(
        "A mult   :",
        params["a_multiplier"],
        params["a_shift"]
    )

    print(
        "B mult   :",
        params["b_multiplier"],
        params["b_shift"]
    )

    print(
        "OUT mult :",
        params["output_multiplier"],
        params["output_shift"]
    )

    print(
        "Clamp    :",
        activation_min,
        activation_max
    )


# ============================================================
# Export final OP9 / OP10 / OP11 information
# ============================================================

def export_final(
    interpreter,
    details,
    ops,
    output_root
):

    final_dir = (
        output_root
        /
        "final"
    )

    final_dir.mkdir(
        parents=True,
        exist_ok=True
    )

    target_ops = [
        9,
        10,
        11
    ]

    report = []

    for op_index in target_ops:

        op = ops[
            op_index
        ]

        input_indices = [
            int(x)
            for x in op["inputs"]
        ]

        output_indices = [
            int(x)
            for x in op["outputs"]
        ]

        print()
        print(
            "=" * 90
        )

        print(
            f"OP{op_index}: "
            f"{op['op_name']}"
        )

        print(
            "=" * 90
        )

        print(
            "Inputs :",
            input_indices
        )

        print(
            "Output :",
            output_indices
        )

        for tensor_idx in (
            input_indices
            +
            output_indices
        ):

            detail = find_tensor(
                details,
                tensor_idx
            )

            scale, zp = tensor_quant(
                detail
            )

            tensor_value = interpreter.get_tensor(
                tensor_idx
            )

            print(
                f"Tensor {tensor_idx}: "
                f"{detail['name']}"
            )

            print(
                "  shape :",
                detail["shape"]
            )

            print(
                "  dtype :",
                detail["dtype"]
            )

            print(
                "  q     :",
                scale,
                zp
            )

            print(
                "  value :",
                tensor_value
            )

        out_idx = output_indices[0]

        output_tensor = (
            interpreter.get_tensor(
                out_idx
            )
        )

        # ----------------------------------------------------
        # Export Golden output of every final op.
        # ----------------------------------------------------

        if output_tensor.dtype == np.int8:

            write_int8_mem(
                final_dir
                /
                f"op{op_index:03d}_output_golden.mem",
                output_tensor
            )

        elif output_tensor.dtype == np.uint8:

            write_uint8_mem(
                final_dir
                /
                f"op{op_index:03d}_output_golden.mem",
                output_tensor
            )

        else:

            raise RuntimeError(
                f"Unsupported final dtype: "
                f"{output_tensor.dtype}"
            )

        report.append(
            (
                op_index,
                op["op_name"],
                input_indices,
                output_indices
            )
        )

    # ========================================================
    # Generate raw report.
    #//
    #// We intentionally do NOT guess MINIMUM constant or
    #// QUANTIZE arithmetic here.
    #//
    #// They will be derived from the actual frozen graph.
    # ========================================================

    with (
        final_dir
        /
        "final_operator_report.txt"
    ).open(
        "w",
        encoding="utf-8"
    ) as f:

        for (
            op_index,
            op_name,
            inputs,
            outputs
        ) in report:

            f.write(
                f"OP{op_index} "
                f"{op_name}\n"
            )

            f.write(
                f"inputs={inputs}\n"
            )

            f.write(
                f"outputs={outputs}\n\n"
            )


# ============================================================
# Main
# ============================================================

def main():

    parser = argparse.ArgumentParser()

    parser.add_argument(
        "--model",
        default=(
            "zone_cnn_v2_int8_final/"
            "zone_cnn_v2_int8.tflite"
        )
    )

    parser.add_argument(
        "--cache",
        default=(
            "model/zone_cnn_v1/"
            "zone_dataset_cache.npz"
        )
    )

    parser.add_argument(
        "--sample",
        type=int,
        default=0
    )

    parser.add_argument(
        "--output-dir",
        default=(
            "zone_cnn_v2_int8_final/"
            "fpga_model"
        )
    )

    args = parser.parse_args()

    # ========================================================
    # BUILTIN_REF interpreter
    # ========================================================

    interpreter = tf.lite.Interpreter(
        model_path=args.model,

        experimental_op_resolver_type=(
            tf.lite.experimental
            .OpResolverType
            .BUILTIN_REF
        ),

        experimental_preserve_all_tensors=True
    )

    interpreter.allocate_tensors()

    details = (
        interpreter.get_tensor_details()
    )

    ops = (
        interpreter._get_ops_details()
    )

    input_detail = (
        interpreter.get_input_details()[0]
    )

    # ========================================================
    # Run sample
    # ========================================================

    cache = np.load(
        args.cache
    )

    x_test = cache[
        "x_test"
    ]

    x = x_test[
        args.sample:
        args.sample + 1
    ]

    q_input = quantize_external_input(
        x,
        input_detail
    )

    interpreter.set_tensor(
        input_detail["index"],
        q_input
    )

    interpreter.invoke()

    output_root = Path(
        args.output_dir
    )

    # ========================================================
    # OP5 / OP8
    # ========================================================

    export_add(
        interpreter,
        details,
        ops,
        5,
        output_root
    )

    export_add(
        interpreter,
        details,
        ops,
        8,
        output_root
    )

    # ========================================================
    # OP9 / OP10 / OP11
    # ========================================================

    export_final(
        interpreter,
        details,
        ops,
        output_root
    )

    print()
    print(
        "=" * 90
    )

    print(
        "NON-CONV FPGA BUNDLE EXPORT COMPLETE"
    )

    print(
        "=" * 90
    )


if __name__ == "__main__":
    main()