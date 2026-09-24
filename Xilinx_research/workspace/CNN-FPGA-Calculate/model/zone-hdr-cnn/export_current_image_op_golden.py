#!/usr/bin/env python3
# -*- coding: utf-8 -*-

"""
Generate OP1~OP11 Golden outputs for ONE CURRENT IMAGE preprocessing result.

Purpose
-------
The older export scripts select x_test[sample] from zone_dataset_cache.npz.
Therefore their opXXX_output_golden.mem files are the activations for that
specific cached sample.

This script instead uses the 192-zone preprocessing features generated from
the CURRENT test image:

    zone_id, zone_x, zone_y, mean, max, variance

or

    zone_id, zone_x, zone_y, mean_u8, max_u8, variance_u8, ...

It reshapes them to the TFLite model input:

    [1, 8, 24, 3]

and runs the frozen TFLite model with BUILTIN_REF +
experimental_preserve_all_tensors=True.

It then exports the actual runtime output tensor of every TFLite operator
OP1~OP11, so these files can be compared directly with the RTL OP dumps.
"""

import argparse
import csv
from pathlib import Path

import numpy as np
import tensorflow as tf


# ============================================================
# Helpers
# ============================================================

def to_unsigned(value, bits):
    return int(value) & ((1 << bits) - 1)


def write_int8_mem(path, values):
    values = np.asarray(values).reshape(-1)
    with path.open("w", encoding="ascii") as f:
        for v in values:
            f.write(f"{to_unsigned(int(v), 8):02X}\n")


def write_uint8_mem(path, values):
    values = np.asarray(values).reshape(-1)
    with path.open("w", encoding="ascii") as f:
        for v in values:
            f.write(f"{int(v) & 0xFF:02X}\n")


def write_int32_mem(path, values):
    values = np.asarray(values).reshape(-1)
    with path.open("w", encoding="ascii") as f:
        for v in values:
            f.write(f"{to_unsigned(int(v), 32):08X}\n")


def write_tensor_mem(path, tensor):
    tensor = np.asarray(tensor)

    if tensor.dtype == np.int8:
        write_int8_mem(path, tensor)

    elif tensor.dtype == np.uint8:
        write_uint8_mem(path, tensor)

    elif tensor.dtype == np.int32:
        write_int32_mem(path, tensor)

    else:
        raise RuntimeError(
            f"Unsupported tensor dtype for MEM export: {tensor.dtype}"
        )


def signed_value_for_csv(v, dtype):
    if dtype == np.int8:
        return int(np.int8(v))
    if dtype == np.uint8:
        return int(np.uint8(v))
    if dtype == np.int32:
        return int(np.int32(v))
    return int(v)


def load_feature_csv(path):
    """
    Return raw UINT8 features with shape [1, 8, 24, 3].

    Supported columns:
      mean,max,variance
    or
      mean_u8,max_u8,variance_u8
    """

    path = Path(path)

    with path.open("r", encoding="utf-8-sig", newline="") as f:
        reader = csv.DictReader(f)
        rows = list(reader)

    if len(rows) != 192:
        raise RuntimeError(
            f"{path} contains {len(rows)} zones; expected exactly 192."
        )

    cols = set(rows[0].keys())

    if {"mean_u8", "max_u8", "variance_u8"}.issubset(cols):
        feature_cols = ("mean_u8", "max_u8", "variance_u8")

    elif {"mean", "max", "variance"}.issubset(cols):
        feature_cols = ("mean", "max", "variance")

    else:
        raise RuntimeError(
            "Feature CSV must contain either "
            "mean,max,variance or mean_u8,max_u8,variance_u8."
        )

    # Sort explicitly by zone_id so file row ordering cannot silently break NHWC.
    try:
        rows.sort(key=lambda r: int(r["zone_id"]))
    except Exception as exc:
        raise RuntimeError("CSV must contain a valid zone_id column.") from exc

    zone_ids = [int(r["zone_id"]) for r in rows]

    if zone_ids != list(range(192)):
        raise RuntimeError(
            "zone_id must contain every integer 0..191 exactly once."
        )

    flat = []

    for r in rows:
        for name in feature_cols:
            v = int(r[name])

            if not (0 <= v <= 255):
                raise RuntimeError(
                    f"UINT8 feature out of range at zone {r['zone_id']} "
                    f"{name}={v}"
                )

            flat.append(v)

    # zone_id = y*24+x and channel order = Mean, Max, Variance.
    x_u8 = np.asarray(flat, dtype=np.uint8).reshape(1, 8, 24, 3)

    return x_u8, feature_cols


def build_external_model_input(feature_u8, input_detail):
    """
    Convert the FPGA preprocessing UINT8 map to the exact EXTERNAL TFLite
    input tensor.

    The frozen model used in this project is expected to expose UINT8 input.
    A signed INT8 fallback is included for robustness.
    """

    expected_shape = tuple(int(x) for x in input_detail["shape"])
    actual_shape = tuple(int(x) for x in feature_u8.shape)

    if actual_shape != expected_shape:
        raise RuntimeError(
            f"Input shape mismatch: feature CSV gives {actual_shape}, "
            f"model expects {expected_shape}"
        )

    dtype = input_detail["dtype"]

    if dtype == np.uint8:
        # The preprocessing values are already the quantized external input.
        return feature_u8.astype(np.uint8, copy=False)

    if dtype == np.int8:
        # Only use this when the actual frozen model exposes signed INT8 input.
        # This project convention maps raw UINT8 0..255 to signed INT8 by -128.
        return (feature_u8.astype(np.int16) - 128).astype(np.int8)

    raise RuntimeError(
        f"Unsupported external input dtype: {dtype}. "
        "Expected uint8 or int8."
    )


def write_op_csv(path, tensor):
    flat = np.asarray(tensor).reshape(-1)

    with Path(path).open("w", encoding="utf-8", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(["addr", "value", "hex"])

        for i, v in enumerate(flat):
            iv = signed_value_for_csv(v, flat.dtype)

            if flat.dtype in (np.int8, np.uint8):
                hx = f"0x{to_unsigned(iv, 8):02X}"
            elif flat.dtype == np.int32:
                hx = f"0x{to_unsigned(iv, 32):08X}"
            else:
                hx = ""

            writer.writerow([i, iv, hx])


# ============================================================
# Main
# ============================================================

def main():

    parser = argparse.ArgumentParser()

    parser.add_argument(
        "--model",
        default="zone_cnn_v2_int8_final/zone_cnn_v2_int8.tflite",
        help="Frozen INT8 TFLite model"
    )

    parser.add_argument(
        "--features",
        default="host_preprocess_features.csv",
        help="Current image preprocessing CSV (192 zones)"
    )

    parser.add_argument(
        "--output-dir",
        default="current_image_op_golden",
        help="Directory for OP1~OP11 current-image Golden tensors"
    )

    args = parser.parse_args()

    output_dir = Path(args.output_dir)
    output_dir.mkdir(parents=True, exist_ok=True)

    # --------------------------------------------------------
    # Load CURRENT image preprocessing features
    # --------------------------------------------------------

    feature_u8, feature_cols = load_feature_csv(args.features)

    print("=" * 90)
    print("CURRENT IMAGE OP GOLDEN EXPORT")
    print("=" * 90)
    print("Feature CSV :", args.features)
    print("Feature cols:", feature_cols)
    print("Feature shape:", feature_u8.shape)
    print()

    # --------------------------------------------------------
    # BUILTIN_REF + preserve all tensors
    # --------------------------------------------------------

    interpreter = tf.lite.Interpreter(
        model_path=args.model,
        experimental_op_resolver_type=(
            tf.lite.experimental.OpResolverType.BUILTIN_REF
        ),
        experimental_preserve_all_tensors=True
    )

    interpreter.allocate_tensors()

    input_detail = interpreter.get_input_details()[0]
    ops = interpreter._get_ops_details()
    tensor_details = interpreter.get_tensor_details()

    print("Model input:")
    print("  index :", input_detail["index"])
    print("  name  :", input_detail["name"])
    print("  shape :", input_detail["shape"])
    print("  dtype :", input_detail["dtype"])
    print("  quant :", input_detail["quantization"])
    print()

    q_input = build_external_model_input(
        feature_u8,
        input_detail
    )

    # Export exact current model input.
    write_tensor_mem(
        output_dir / "current_model_input.mem",
        q_input
    )

    np.save(
        output_dir / "current_model_input.npy",
        q_input
    )

    # --------------------------------------------------------
    # Invoke
    # --------------------------------------------------------

    interpreter.set_tensor(
        input_detail["index"],
        q_input
    )

    interpreter.invoke()

    # --------------------------------------------------------
    # Dump OP1~OP11 actual runtime outputs
    # --------------------------------------------------------

    op_report_rows = []

    for op_index, op in enumerate(ops):

        # This project uses OP0~OP11. OP0 is normally the input conversion/
        # quantize stage; the RTL debug files requested are OP1~OP8.
        if op_index < 1 or op_index > 11:
            continue

        outputs = [int(x) for x in op["outputs"]]

        if len(outputs) != 1:
            raise RuntimeError(
                f"OP{op_index} {op['op_name']} has {len(outputs)} outputs; "
                "this script expects one output."
            )

        out_idx = outputs[0]
        out_tensor = interpreter.get_tensor(out_idx)

        tag = f"op{op_index:03d}"

        mem_path = output_dir / f"{tag}_output_golden.mem"
        csv_path = output_dir / f"{tag}_output_golden.csv"

        write_tensor_mem(mem_path, out_tensor)
        write_op_csv(csv_path, out_tensor)

        op_report_rows.append([
            op_index,
            op["op_name"],
            out_idx,
            str(tuple(int(x) for x in out_tensor.shape)),
            str(out_tensor.dtype),
            int(out_tensor.size),
        ])

        print(
            f"OP{op_index:02d} "
            f"{op['op_name']:<12} "
            f"shape={tuple(out_tensor.shape)} "
            f"dtype={out_tensor.dtype} "
            f"elements={out_tensor.size}"
        )

    # --------------------------------------------------------
    # Final model output
    # --------------------------------------------------------

    output_detail = interpreter.get_output_details()[0]
    final_output = interpreter.get_tensor(output_detail["index"])

    write_tensor_mem(
        output_dir / "current_final_output.mem",
        final_output
    )

    write_op_csv(
        output_dir / "current_final_output.csv",
        final_output
    )

    # --------------------------------------------------------
    # Report
    # --------------------------------------------------------

    with (output_dir / "op_report.csv").open(
        "w", encoding="utf-8", newline=""
    ) as f:
        writer = csv.writer(f)
        writer.writerow([
            "op_index",
            "op_name",
            "output_tensor_index",
            "shape",
            "dtype",
            "elements",
        ])
        writer.writerows(op_report_rows)

    print()
    print("=" * 90)
    print("EXPORT COMPLETE")
    print("=" * 90)
    print("Output directory:", output_dir)
    print()
    print("Use these files against the SAME current-image RTL dumps:")
    print("  op001_output_golden.csv  <-> rtl_op1_int8.csv")
    print("  op002_output_golden.csv  <-> rtl_op2_int8.csv")
    print("  ...")
    print("  op008_output_golden.csv  <-> rtl_op8_int8.csv")
    print("=" * 90)


if __name__ == "__main__":
    main()
