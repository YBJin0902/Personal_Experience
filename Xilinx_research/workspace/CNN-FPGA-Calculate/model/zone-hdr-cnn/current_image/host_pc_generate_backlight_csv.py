#!/usr/bin/env python3
# -*- coding: utf-8 -*-

"""
Host PC reference inference for Adaptive Zone CNN.

Pipeline is intentionally matched to the FPGA RTL:

    RGB image
      -> RGB-to-Y:
         Y = (77*R + 150*G + 29*B + 128) >> 8
      -> adaptive 24 x 8 zones
      -> per-zone Mean / Max / Variance
      -> [1, 8, 24, 3] UINT8 feature tensor
      -> frozen INT8/UINT8 TFLite model (BUILTIN_REF)
      -> 192-zone backlight UINT8 output
      -> CSV

Primary output:
    backlight_map_uint8.csv

Also writes:
    host_preprocess_features.csv
    host_model_input_flat.csv
    host_backlight_flat.csv

The purpose of this script is to provide the Host-PC reference that can be
compared directly against the FPGA rtl_output.csv.
"""

import argparse
import csv
from pathlib import Path

import numpy as np
from PIL import Image
import tensorflow as tf


ZONE_COLS = 24
ZONE_ROWS = 8
ZONE_COUNT = ZONE_COLS * ZONE_ROWS


# ============================================================
# Integer helpers
# ============================================================

def round_half_up_unsigned(num, den):
    """
    FPGA-compatible positive integer round-half-up:

        floor((2*num + den) / (2*den))

    num >= 0, den > 0
    """
    num = int(num)
    den = int(den)

    if den <= 0:
        raise ValueError("den must be > 0")

    return (2 * num + den) // (2 * den)


# ============================================================
# FPGA-equivalent preprocessing
# ============================================================

def rgb_to_y8(rgb):
    """
    FPGA formula:

        Y8 = (77*R + 150*G + 29*B + 128) >> 8
    """

    rgb = np.asarray(rgb, dtype=np.int64)

    r = rgb[..., 0]
    g = rgb[..., 1]
    b = rgb[..., 2]

    y = (
        77 * r
        + 150 * g
        + 29 * b
        + 128
    ) >> 8

    return y.astype(np.uint8)


def extract_zone_features(image_path):
    """
    Return:
        features_u8: shape [1, 8, 24, 3], dtype uint8

    Channel order:
        0 = Mean
        1 = Max
        2 = Variance

    Zone order:
        zone_id = zone_y * 24 + zone_x

    Adaptive boundaries:
        x0 = floor(zone_x * W / 24)
        x1 = floor((zone_x + 1) * W / 24)

        y0 = floor(zone_y * H / 8)
        y1 = floor((zone_y + 1) * H / 8)
    """

    image = Image.open(image_path).convert("RGB")

    rgb = np.asarray(image, dtype=np.uint8)

    height, width, _ = rgb.shape

    if width < ZONE_COLS or height < ZONE_ROWS:
        raise RuntimeError(
            f"Image too small: {width}x{height}. "
            f"Need at least {ZONE_COLS}x{ZONE_ROWS}."
        )

    y8 = rgb_to_y8(rgb)

    features = np.zeros(
        (ZONE_ROWS, ZONE_COLS, 3),
        dtype=np.uint8
    )

    rows = []

    for zone_y in range(ZONE_ROWS):

        y0 = (zone_y * height) // ZONE_ROWS
        y1 = ((zone_y + 1) * height) // ZONE_ROWS

        for zone_x in range(ZONE_COLS):

            x0 = (zone_x * width) // ZONE_COLS
            x1 = ((zone_x + 1) * width) // ZONE_COLS

            zone = y8[y0:y1, x0:x1].astype(
                np.int64,
                copy=False
            ).reshape(-1)

            n = int(zone.size)

            if n <= 0:
                raise RuntimeError(
                    f"Empty zone at ({zone_x},{zone_y})"
                )

            s1 = int(zone.sum(dtype=np.int64))
            s2 = int(
                np.multiply(
                    zone,
                    zone,
                    dtype=np.int64
                ).sum(dtype=np.int64)
            )

            mean_u8 = round_half_up_unsigned(
                s1,
                n
            )

            max_u8 = int(zone.max())

            # FPGA-equivalent normalized variance:
            #
            #   var_num = N*S2 - S1^2
            #   var_den = N^2 * 255
            #   var_u8  = round_half_up(var_num / var_den)
            #
            var_num = (
                n * s2
                - s1 * s1
            )

            if var_num <= 0:
                variance_u8 = 0
            else:
                var_den = (
                    n
                    * n
                    * 255
                )

                variance_u8 = round_half_up_unsigned(
                    var_num,
                    var_den
                )

            mean_u8 = int(np.clip(mean_u8, 0, 255))
            max_u8 = int(np.clip(max_u8, 0, 255))
            variance_u8 = int(np.clip(variance_u8, 0, 255))

            features[
                zone_y,
                zone_x,
                0
            ] = mean_u8

            features[
                zone_y,
                zone_x,
                1
            ] = max_u8

            features[
                zone_y,
                zone_x,
                2
            ] = variance_u8

            zone_id = (
                zone_y * ZONE_COLS
                + zone_x
            )

            rows.append(
                {
                    "zone_id": zone_id,
                    "zone_x": zone_x,
                    "zone_y": zone_y,
                    "x0": x0,
                    "x1": x1,
                    "y0": y0,
                    "y1": y1,
                    "pixel_count": n,
                    "mean": mean_u8,
                    "max": max_u8,
                    "variance": variance_u8,
                }
            )

    return (
        features[np.newaxis, ...],
        rows,
        width,
        height
    )


# ============================================================
# CSV writers
# ============================================================

def write_preprocess_csv(path, rows):

    fieldnames = [
        "zone_id",
        "zone_x",
        "zone_y",
        "x0",
        "x1",
        "y0",
        "y1",
        "pixel_count",
        "mean",
        "max",
        "variance",
    ]

    with Path(path).open(
        "w",
        encoding="utf-8",
        newline=""
    ) as f:

        writer = csv.DictWriter(
            f,
            fieldnames=fieldnames
        )

        writer.writeheader()
        writer.writerows(rows)


def write_flat_input_csv(path, q_input):

    flat = np.asarray(
        q_input
    ).reshape(-1)

    with Path(path).open(
        "w",
        encoding="utf-8",
        newline=""
    ) as f:

        writer = csv.writer(f)

        writer.writerow([
            "addr",
            "zone_id",
            "channel",
            "channel_name",
            "value",
            "hex",
        ])

        channel_names = [
            "mean",
            "max",
            "variance",
        ]

        for addr, value in enumerate(flat):

            zone_id = addr // 3
            channel = addr % 3

            iv = int(value)

            if flat.dtype == np.int8:
                hex_value = f"0x{(iv & 0xFF):02X}"
            else:
                hex_value = f"0x{iv:02X}"

            writer.writerow([
                addr,
                zone_id,
                channel,
                channel_names[channel],
                iv,
                hex_value,
            ])


def write_backlight_map_csv(path, output_u8):
    """
    8 rows x 24 columns, no header.

    This matches the convenient matrix form previously used for
    backlight_map_uint8.csv.
    """

    matrix = np.asarray(
        output_u8,
        dtype=np.uint8
    ).reshape(
        ZONE_ROWS,
        ZONE_COLS
    )

    np.savetxt(
        path,
        matrix,
        fmt="%d",
        delimiter=","
    )


def write_backlight_flat_csv(path, output_u8):

    flat = np.asarray(
        output_u8,
        dtype=np.uint8
    ).reshape(-1)

    with Path(path).open(
        "w",
        encoding="utf-8",
        newline=""
    ) as f:

        writer = csv.writer(f)

        writer.writerow([
            "zone_id",
            "zone_x",
            "zone_y",
            "value",
            "hex",
        ])

        for zone_id, value in enumerate(flat):

            zone_x = zone_id % ZONE_COLS
            zone_y = zone_id // ZONE_COLS

            iv = int(value)

            writer.writerow([
                zone_id,
                zone_x,
                zone_y,
                iv,
                f"0x{iv:02X}",
            ])


# ============================================================
# TFLite input / output handling
# ============================================================

def build_model_input(features_u8, input_detail):
    """
    The verified FPGA pipeline uses the 576-byte [Mean, Max, Variance]
    tensor directly as the external quantized model input.

    Supported model input dtypes:
        uint8
        int8

    For INT8:
        q_int8 = q_uint8 - 128
    """

    expected_shape = tuple(
        int(x)
        for x in input_detail["shape"]
    )

    actual_shape = tuple(
        int(x)
        for x in features_u8.shape
    )

    if actual_shape != expected_shape:
        raise RuntimeError(
            f"Model input shape mismatch.\n"
            f"  preprocessing : {actual_shape}\n"
            f"  TFLite model  : {expected_shape}"
        )

    dtype = input_detail["dtype"]

    if dtype == np.uint8:

        return features_u8.astype(
            np.uint8,
            copy=False
        )

    if dtype == np.int8:

        return (
            features_u8.astype(np.int16)
            - 128
        ).astype(np.int8)

    raise RuntimeError(
        f"Unsupported model input dtype: {dtype}"
    )


def convert_model_output_to_u8(output, output_detail):
    """
    Convert final TFLite output to the FPGA visible UINT8 map.

    Verified project convention:

        final INT8 q
            -> UINT8 = q + 128
                     = bitwise XOR 0x80 at byte level

    If the TFLite external output is already uint8, no conversion is needed.
    """

    output = np.asarray(output)

    if output.size != ZONE_COUNT:
        raise RuntimeError(
            f"Expected 192 output elements, got {output.size}"
        )

    if output.dtype == np.uint8:

        return output.astype(
            np.uint8,
            copy=False
        ).reshape(-1)

    if output.dtype == np.int8:

        return (
            output.astype(np.int16)
            + 128
        ).astype(np.uint8).reshape(-1)

    raise RuntimeError(
        f"Unsupported model output dtype: {output.dtype}"
    )


# ============================================================
# Main
# ============================================================

def main():

    parser = argparse.ArgumentParser(
        description=(
            "FPGA-equivalent Host PC Adaptive Zone CNN inference"
        )
    )

    parser.add_argument(
        "--image",
        required=True,
        help="Input RGB image"
    )

    parser.add_argument(
        "--model",
        default=(
            "zone_cnn_v2_int8_final/"
            "zone_cnn_v2_int8.tflite"
        ),
        help="Frozen TFLite model"
    )

    parser.add_argument(
        "--output-dir",
        default="host_pc_output",
        help="Output directory"
    )

    args = parser.parse_args()

    output_dir = Path(
        args.output_dir
    )

    output_dir.mkdir(
        parents=True,
        exist_ok=True
    )

    # ========================================================
    # 1. FPGA-equivalent preprocessing
    # ========================================================

    (
        features_u8,
        feature_rows,
        width,
        height
    ) = extract_zone_features(
        args.image
    )

    preprocess_csv = (
        output_dir
        / "host_preprocess_features.csv"
    )

    write_preprocess_csv(
        preprocess_csv,
        feature_rows
    )

    # ========================================================
    # 2. TFLite BUILTIN_REF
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

    input_detail = (
        interpreter.get_input_details()[0]
    )

    output_detail = (
        interpreter.get_output_details()[0]
    )

    q_input = build_model_input(
        features_u8,
        input_detail
    )

    input_csv = (
        output_dir
        / "host_model_input_flat.csv"
    )

    write_flat_input_csv(
        input_csv,
        q_input
    )

    interpreter.set_tensor(
        input_detail["index"],
        q_input
    )

    interpreter.invoke()

    model_output = interpreter.get_tensor(
        output_detail["index"]
    )

    backlight_u8 = convert_model_output_to_u8(
        model_output,
        output_detail
    )

    # ========================================================
    # 3. Output CSV
    # ========================================================

    backlight_map_csv = (
        output_dir
        / "backlight_map_uint8.csv"
    )

    backlight_flat_csv = (
        output_dir
        / "host_backlight_flat.csv"
    )

    write_backlight_map_csv(
        backlight_map_csv,
        backlight_u8
    )

    write_backlight_flat_csv(
        backlight_flat_csv,
        backlight_u8
    )

    # ========================================================
    # Report
    # ========================================================

    print()
    print("=" * 80)
    print("Adaptive Zone CNN Host PC Reference")
    print("=" * 80)

    print(
        "Image        :",
        args.image
    )

    print(
        "Resolution   :",
        f"{width} x {height}"
    )

    print(
        "Model        :",
        args.model
    )

    print()

    print(
        "Model input  :",
        input_detail["shape"],
        input_detail["dtype"],
        "quant=",
        input_detail["quantization"]
    )

    print(
        "Model output :",
        output_detail["shape"],
        output_detail["dtype"],
        "quant=",
        output_detail["quantization"]
    )

    print()

    print(
        "First 24 output values:"
    )

    print(
        backlight_u8[:24].tolist()
    )

    print()

    print(
        "Generated:"
    )

    print(
        " ",
        preprocess_csv
    )

    print(
        " ",
        input_csv
    )

    print(
        " ",
        backlight_map_csv
    )

    print(
        " ",
        backlight_flat_csv
    )

    print("=" * 80)


if __name__ == "__main__":
    main()
