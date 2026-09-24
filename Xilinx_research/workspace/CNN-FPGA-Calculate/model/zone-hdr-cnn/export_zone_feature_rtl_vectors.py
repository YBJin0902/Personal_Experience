#!/usr/bin/env python3
# -*- coding: utf-8 -*-

import argparse
import csv
from pathlib import Path

import cv2
import numpy as np


GRID_W = 24
GRID_H = 8
NUM_ZONES = 192


def round_div_half_up(num, den):

    if den <= 0:
        raise ValueError("denominator <= 0")

    return (
        num + den // 2
    ) // den


def load_mapping(path):

    mapping = {}

    with open(
        path,
        "r",
        encoding="utf-8"
    ) as f:

        reader = csv.DictReader(f)

        for row in reader:

            mapping[
                int(row["test_index"])
            ] = row["filename"]

    return mapping


def load_rgb(path):

    image = cv2.imread(
        str(path),
        cv2.IMREAD_UNCHANGED
    )

    if image is None:
        raise RuntimeError(
            f"Cannot load {path}"
        )

    image = cv2.cvtColor(
        image,
        cv2.COLOR_BGR2RGB
    )

    return image


def rgb_to_rgb8(rgb):

    if rgb.dtype == np.uint8:
        return rgb.copy()

    if rgb.dtype != np.uint16:
        raise RuntimeError(
            f"Unsupported dtype: {rgb.dtype}"
        )

    x = rgb.astype(np.uint32)

    # Frozen dataset -> RGB888 conversion:
    #
    # round(x / 257)
    return (
        (x + 128) // 257
    ).clip(
        0,
        255
    ).astype(np.uint8)


def rgb8_to_y8(rgb8):

    x = rgb8.astype(np.uint32)

    r = x[:, :, 0]
    g = x[:, :, 1]
    b = x[:, :, 2]

    # Frozen RGB -> Y V2:
    #
    # round((77R+150G+29B)/256)
    y = (
        77 * r
        +
        150 * g
        +
        29 * b
        +
        128
    ) >> 8

    return y.astype(np.uint8)


def write_mem(
    path,
    values,
    hex_digits
):

    path = Path(path)

    with open(
        path,
        "w",
        encoding="utf-8"
    ) as f:

        for v in values:

            f.write(
                f"{int(v):0{hex_digits}x}\n"
            )


def write_int8_mem(
    path,
    values
):

    with open(
        path,
        "w",
        encoding="utf-8"
    ) as f:

        for value in values:

            value = int(value)

            if value < -128 or value > 127:
                raise RuntimeError(
                    f"INT8 overflow: {value}"
                )

            f.write(
                f"{value & 0xFF:02x}\n"
            )


def main():

    ap = argparse.ArgumentParser()

    ap.add_argument(
        "--input-dir",
        default=(
            "../local-dimming/alg_Ground_Truth/"
            "dataset/sim_hdr_v4/input"
        )
    )

    ap.add_argument(
        "--mapping",
        default=(
            "zone_cnn_v2_int8_final/"
            "fpga_model/"
            "recovered_test_mapping.csv"
        )
    )

    ap.add_argument(
        "--sample",
        type=int,
        default=0
    )

    ap.add_argument(
        "--output-dir",
        default=(
            "zone_cnn_v2_int8_final/"
            "fpga_model/"
            "zone_feature_rtl_vectors/"
            "sample_000"
        )
    )

    args = ap.parse_args()

    input_dir = Path(
        args.input_dir
    )

    output_dir = Path(
        args.output_dir
    )

    output_dir.mkdir(
        parents=True,
        exist_ok=True
    )

    mapping = load_mapping(
        args.mapping
    )

    filename = mapping[
        args.sample
    ]

    path = (
        input_dir
        /
        filename
    )

    print("=" * 80)
    print("ZONE FEATURE RTL VECTOR EXPORT")
    print("=" * 80)
    print("Sample :", args.sample)
    print("Image  :", filename)

    rgb = load_rgb(
        path
    )

    rgb8 = rgb_to_rgb8(
        rgb
    )

    y8 = rgb8_to_y8(
        rgb8
    )

    h, w = y8.shape

    count_list = []
    sum_list = []
    max_list = []
    sum2_list = []

    feature_int8 = []

    for zy in range(
        GRID_H
    ):

        y0 = (
            zy * h
        ) // GRID_H

        y1 = (
            (zy + 1) * h
        ) // GRID_H

        for zx in range(
            GRID_W
        ):

            x0 = (
                zx * w
            ) // GRID_W

            x1 = (
                (zx + 1) * w
            ) // GRID_W

            zone = y8[
                y0:y1,
                x0:x1
            ].astype(np.uint64)

            flat = zone.reshape(-1)

            n = int(
                flat.size
            )

            s1 = int(
                np.sum(
                    flat,
                    dtype=np.uint64
                )
            )

            s2 = int(
                np.sum(
                    flat * flat,
                    dtype=np.uint64
                )
            )

            max_y = int(
                np.max(flat)
            )

            # ================================================================
            # FPGA feature formula
            # ================================================================

            mean_u8 = round_div_half_up(
                s1,
                n
            )

            var_num = (
                n * s2
                -
                s1 * s1
            )

            var_den = (
                n
                *
                n
                *
                255
            )

            var_u8 = round_div_half_up(
                var_num,
                var_den
            )

            mean_u8 = int(
                np.clip(
                    mean_u8,
                    0,
                    255
                )
            )

            max_y = int(
                np.clip(
                    max_y,
                    0,
                    255
                )
            )

            var_u8 = int(
                np.clip(
                    var_u8,
                    0,
                    255
                )
            )

            count_list.append(n)
            sum_list.append(s1)
            max_list.append(max_y)
            sum2_list.append(s2)

            # NHWC
            feature_int8.extend(
                [
                    mean_u8 - 128,
                    max_y - 128,
                    var_u8 - 128,
                ]
            )

    assert len(count_list) == 192
    assert len(feature_int8) == 576

    write_mem(
        output_dir /
        "zone_count.mem",
        count_list,
        8
    )

    write_mem(
        output_dir /
        "zone_sum_y.mem",
        sum_list,
        10
    )

    write_mem(
        output_dir /
        "zone_max_y.mem",
        max_list,
        2
    )

    write_mem(
        output_dir /
        "zone_sum_y2.mem",
        sum2_list,
        12
    )

    write_int8_mem(
        output_dir /
        "fpga_feature_int8.mem",
        feature_int8
    )

    print()
    print("Zones    :", len(count_list))
    print("Features :", len(feature_int8))

    print()
    print("Output:")
    print(
        output_dir /
        "zone_count.mem"
    )
    print(
        output_dir /
        "zone_sum_y.mem"
    )
    print(
        output_dir /
        "zone_max_y.mem"
    )
    print(
        output_dir /
        "zone_sum_y2.mem"
    )
    print(
        output_dir /
        "fpga_feature_int8.mem"
    )

    print("=" * 80)
    print("RESULT: RTL VECTORS EXPORTED")
    print("=" * 80)


if __name__ == "__main__":
    main()