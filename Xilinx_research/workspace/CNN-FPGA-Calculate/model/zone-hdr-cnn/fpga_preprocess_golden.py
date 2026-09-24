#!/usr/bin/env python3
# -*- coding: utf-8 -*-

import argparse
import csv
from pathlib import Path

import cv2
import numpy as np


GRID_H = 8
GRID_W = 24
CHANNELS = 3

NUM_ZONES = GRID_H * GRID_W
FEATURE_SIZE = NUM_ZONES * CHANNELS


# ============================================================================
# MEM writer
# ============================================================================

def write_int8_mem(path, values):

    path = Path(path)
    path.parent.mkdir(
        parents=True,
        exist_ok=True
    )

    values = np.asarray(
        values,
        dtype=np.int32
    ).reshape(-1)

    with open(
        path,
        "w",
        encoding="utf-8"
    ) as f:

        for value in values:

            value = int(value)

            if value < -128 or value > 127:
                raise ValueError(
                    f"INT8 out of range: {value}"
                )

            f.write(
                f"{value & 0xFF:02x}\n"
            )


# ============================================================================
# Exact positive integer rounding
# ============================================================================

def round_div_half_up(num, den):

    if den <= 0:
        raise ValueError(
            "den must be > 0"
        )

    if num < 0:
        raise ValueError(
            "num must be >= 0"
        )

    return (
        num
        +
        den // 2
    ) // den


def round_div_even(num, den):
    """
    Exact positive integer round-to-nearest,
    ties-to-even.
    """

    if den <= 0:
        raise ValueError(
            "den must be > 0"
        )

    if num < 0:
        raise ValueError(
            "num must be >= 0"
        )

    q = num // den
    r = num % den

    twice_r = 2 * r

    if twice_r < den:
        return q

    if twice_r > den:
        return q + 1

    # Exact .5 tie
    if q & 1:
        return q + 1

    return q


# ============================================================================
# Load source image
# ============================================================================

def load_rgb_raw(path):

    image = cv2.imread(
        str(path),
        cv2.IMREAD_UNCHANGED
    )

    if image is None:
        raise RuntimeError(
            f"Failed to load {path}"
        )

    if (
        image.ndim != 3
        or image.shape[2] != 3
    ):
        raise RuntimeError(
            f"Expected RGB image, got "
            f"{image.shape}: {path}"
        )

    # OpenCV BGR -> RGB

    image = cv2.cvtColor(
        image,
        cv2.COLOR_BGR2RGB
    )

    if image.dtype not in (
        np.uint8,
        np.uint16
    ):
        raise RuntimeError(
            f"Unsupported dtype "
            f"{image.dtype}: {path}"
        )

    return image


# ============================================================================
# RGB16 / RGB8 -> FPGA RGB888
# ============================================================================

def rgb_to_8bit(
    rgb,
    mode
):

    if rgb.dtype == np.uint8:

        return rgb.copy()

    if rgb.dtype != np.uint16:

        raise RuntimeError(
            f"Unsupported RGB dtype: "
            f"{rgb.dtype}"
        )

    x = rgb.astype(
        np.uint32
    )

    if mode == "high_byte":

        # --------------------------------------------------------
        # Hardware-friendly:
        #
        # uint8 = uint16 >> 8
        # --------------------------------------------------------

        return (
            x >> 8
        ).astype(
            np.uint8
        )

    elif mode == "nearest":

        # --------------------------------------------------------
        # 65535 / 255 = 257
        #
        # nearest integer:
        #
        # round(x / 257)
        #
        # denominator is odd, therefore exact half ties cannot
        # occur for integer x.
        # --------------------------------------------------------

        return (
            (
                x + 128
            )
            //
            257
        ).clip(
            0,
            255
        ).astype(
            np.uint8
        )

    else:

        raise ValueError(
            f"Unknown rgb mode: {mode}"
        )


# ============================================================================
# FPGA RGB888 -> Y8
#
# Frozen RTL formula:
#
# Y8 = (77R + 150G + 29B) >> 8
# ============================================================================

def rgb8_to_y8(
    rgb8,
    y_rounding="floor"
):

    rgb32 = rgb8.astype(
        np.uint32
    )

    r = rgb32[:, :, 0]
    g = rgb32[:, :, 1]
    b = rgb32[:, :, 2]

    weighted_sum = (
        77 * r
        +
        150 * g
        +
        29 * b
    )

    if y_rounding == "floor":

        y = (
            weighted_sum
            >>
            8
        )

    elif y_rounding == "nearest":

        # ----------------------------------------------------
        # Divide by 256 with round-to-nearest.
        #
        # weighted_sum >= 0
        #
        # round(x / 256)
        # =
        # (x + 128) >> 8
        # ----------------------------------------------------

        y = (
            weighted_sum
            +
            128
        ) >> 8

    else:

        raise ValueError(
            f"Unknown Y rounding: "
            f"{y_rounding}"
        )

    y = np.clip(
        y,
        0,
        255
    )

    return y.astype(
        np.uint8
    )


# ============================================================================
# Quantize frozen float feature
#
# Confirmed:
#
# INT8 = round(feature * 255) - 128
#
# ============================================================================

def quantize_original_feature(x):

    x = np.asarray(
        x,
        dtype=np.float32
    )

    q_u8 = np.rint(
        np.clip(
            x,
            0.0,
            1.0
        )
        *
        np.float32(255.0)
    )

    q_u8 = np.clip(
        q_u8,
        0,
        255
    ).astype(
        np.int32
    )

    return (
        q_u8
        -
        128
    ).astype(
        np.int32
    )


# ============================================================================
# Calculate one zone's FPGA integer features
#
# Input:
#   integer Y8 pixels
#
# Output:
#   UINT8:
#
#       Mean
#       Max
#       Variance
#
# ============================================================================

def calculate_zone_integer_feature(
    zone,
    rounding
):

    flat = np.asarray(
        zone,
        dtype=np.uint64
    ).reshape(-1)

    n = int(
        flat.size
    )

    if n == 0:
        raise RuntimeError(
            "Empty zone"
        )

    # ------------------------------------------------------------------------
    # Accumulator-equivalent values
    # ------------------------------------------------------------------------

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
        np.max(
            flat
        )
    )

    if rounding == "half_up":

        round_div = (
            round_div_half_up
        )

    elif rounding == "even":

        round_div = (
            round_div_even
        )

    else:

        raise ValueError(
            f"Unknown rounding: {rounding}"
        )

    # ========================================================================
    # Mean
    #
    # q_mean_u8 = round(S1/N)
    # ========================================================================

    mean_u8 = round_div(
        s1,
        n
    )

    # ========================================================================
    # Max
    # ========================================================================

    max_u8 = max_y

    # ========================================================================
    # Variance
    #
    # Var(Y)
    #
    #   N*S2 - S1^2
    # = ----------------
    #          N^2
    #
    # Quantized normalized variance:
    #
    #   Var(Y)
    # q = -------
    #      255
    #
    # Therefore:
    #
    #       N*S2 - S1^2
    # q = -----------------
    #          N^2 * 255
    # ========================================================================

    var_num = (
        n * s2
        -
        s1 * s1
    )

    # Numerical protection.
    if var_num < 0:
        var_num = 0

    var_den = (
        n
        *
        n
        *
        255
    )

    var_u8 = round_div(
        var_num,
        var_den
    )

    # ========================================================================
    # Clamp
    # ========================================================================

    mean_u8 = min(
        max(
            mean_u8,
            0
        ),
        255
    )

    max_u8 = min(
        max(
            max_u8,
            0
        ),
        255
    )

    var_u8 = min(
        max(
            var_u8,
            0
        ),
        255
    )

    return (
        mean_u8,
        max_u8,
        var_u8
    )


# ============================================================================
# Complete FPGA preprocessing
# ============================================================================

def fpga_preprocess(
    rgb_raw,
    rgb_mode,
    feature_rounding,
    y_rounding
):

    rgb8 = rgb_to_8bit(
        rgb_raw,
        rgb_mode
    )

    y8 = rgb8_to_y8(
        rgb8,
        y_rounding
    )

    h, w = y8.shape

    feature_u8 = np.zeros(
        (
            GRID_H,
            GRID_W,
            CHANNELS
        ),
        dtype=np.uint8
    )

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
            ]

            (
                mean_u8,
                max_u8,
                var_u8
            ) = calculate_zone_integer_feature(
                zone,
                feature_rounding
            )

            feature_u8[
                zy,
                zx,
                0
            ] = mean_u8

            feature_u8[
                zy,
                zx,
                1
            ] = max_u8

            feature_u8[
                zy,
                zx,
                2
            ] = var_u8

    feature_i8 = (
        feature_u8.astype(
            np.int32
        )
        -
        128
    )

    return (
        feature_i8,
        feature_u8,
        y8
    )


# ============================================================================
# Statistics
# ============================================================================

def calculate_error_stats(
    actual,
    target
):

    actual = np.asarray(
        actual,
        dtype=np.int32
    )

    target = np.asarray(
        target,
        dtype=np.int32
    )

    diff = (
        actual
        -
        target
    )

    abs_diff = np.abs(
        diff
    )

    total = int(
        diff.size
    )

    exact = int(
        np.count_nonzero(
            abs_diff == 0
        )
    )

    within1 = int(
        np.count_nonzero(
            abs_diff <= 1
        )
    )

    within2 = int(
        np.count_nonzero(
            abs_diff <= 2
        )
    )

    max_abs = int(
        np.max(
            abs_diff
        )
    )

    mae = float(
        np.mean(
            abs_diff
        )
    )

    return {
        "total":
            total,

        "exact":
            exact,

        "within1":
            within1,

        "within2":
            within2,

        "max_abs":
            max_abs,

        "mae":
            mae,
    }


def print_channel_stats(
    name,
    stats
):

    total = stats[
        "total"
    ]

    print(
        f"{name:12s} "
        f"exact={stats['exact']:6d}/{total:<6d} "
        f"({100.0 * stats['exact']/total:7.3f}%) "
        f"<=1={stats['within1']:6d}/{total:<6d} "
        f"({100.0 * stats['within1']/total:7.3f}%) "
        f"<=2={stats['within2']:6d}/{total:<6d} "
        f"max={stats['max_abs']:3d} "
        f"MAE={stats['mae']:.6f}"
    )


# ============================================================================
# Load recovered mapping
# ============================================================================

def load_mapping(path):

    mapping = {}

    with open(
        path,
        "r",
        encoding="utf-8"
    ) as f:

        reader = csv.DictReader(
            f
        )

        for row in reader:

            test_idx = int(
                row[
                    "test_index"
                ]
            )

            mapping[
                test_idx
            ] = row[
                "filename"
            ]

    return mapping


# ============================================================================
# Main
# ============================================================================

def main():

    parser = argparse.ArgumentParser()

    parser.add_argument(
        "--cache",
        default=(
            "model/zone_cnn_v1/"
            "zone_dataset_cache.npz"
        )
    )

    parser.add_argument(
        "--input-dir",
        default=(
            "alg_Ground_Truth/"
            "dataset/sim_hdr_v4/input"
        )
    )

    parser.add_argument(
        "--mapping",
        default=(
            "zone_cnn_v2_int8_final/"
            "fpga_model/"
            "recovered_test_mapping.csv"
        )
    )

    parser.add_argument(
        "--output-dir",
        default=(
            "zone_cnn_v2_int8_final/"
            "fpga_model/"
            "fpga_preprocess_golden"
        )
    )

    parser.add_argument(
        "--export-sample",
        type=int,
        default=0
    )

    args = parser.parse_args()

    cache_path = Path(
        args.cache
    )

    input_dir = Path(
        args.input_dir
    )

    mapping_path = Path(
        args.mapping
    )

    output_dir = Path(
        args.output_dir
    )

    output_dir.mkdir(
        parents=True,
        exist_ok=True
    )

    # ========================================================================
    # Load cache
    # ========================================================================

    data = np.load(
        cache_path
    )

    x_test = np.asarray(
        data["x_test"],
        dtype=np.float32
    )

    # Frozen model INT8 inputs.

    target_i8 = quantize_original_feature(
        x_test
    )

    # ========================================================================
    # Load mapping
    # ========================================================================

    mapping = load_mapping(
        mapping_path
    )

    if len(mapping) != len(x_test):

        raise RuntimeError(
            f"Mapping has {len(mapping)} samples, "
            f"x_test has {len(x_test)}"
        )

    # ========================================================================
    # Candidate configurations
    # ========================================================================

    candidates = [
        (
            "nearest",
            "floor",
            "half_up",
        ),
        (
            "nearest",
            "floor",
            "even",
        ),
        (
            "nearest",
            "nearest",
            "half_up",
        ),
        (
            "nearest",
            "nearest",
            "even",
        ),
    ]

    candidate_outputs = {}

    # ========================================================================
    # Header
    # ========================================================================

    print(
        "=" * 100
    )

    print(
        "REAL IMAGE FPGA PREPROCESSING GOLDEN"
    )

    print(
        "=" * 100
    )

    print(
        "x_test      :",
        x_test.shape
    )

    print(
        "Input dir   :",
        input_dir
    )

    print(
        "Mapping     :",
        mapping_path
    )

    print(
        "Samples     :",
        len(x_test)
    )

    print(
        "=" * 100
    )

    # ========================================================================
    # Run candidate configurations
    # ========================================================================

    for (
        rgb_mode,
        y_rounding,
        feature_rounding
    ) in candidates:

        name = (
            f"{rgb_mode}"
            f"+Y_{y_rounding}"
            f"+F_{feature_rounding}"
        )

        print()
        print(
            "-" * 100
        )

        print(
            "Running:",
            name
        )

        result = np.zeros(
            (
                len(x_test),
                GRID_H,
                GRID_W,
                CHANNELS
            ),
            dtype=np.int32
        )

        for test_idx in range(
            len(x_test)
        ):

            filename = mapping[
                test_idx
            ]

            path = (
                input_dir
                /
                filename
            )

            rgb_raw = load_rgb_raw(
                path
            )

            (
                feature_i8,
                _,
                _
            ) = fpga_preprocess(
                rgb_raw,
                rgb_mode,
                feature_rounding,
                y_rounding
            )

            result[
                test_idx
            ] = feature_i8

        candidate_outputs[
            name
        ] = result

    # ========================================================================
    # Compare
    # ========================================================================

    print()
    print(
        "=" * 100
    )

    print(
        "FPGA VS FROZEN MODEL INPUT"
    )

    print(
        "=" * 100
    )

    scores = []

    for name, result in (
        candidate_outputs.items()
    ):

        print()
        print(
            name
        )

        print(
            "-" * 100
        )

        # --------------------------------------------------------
        # Channel 0
        # --------------------------------------------------------

        mean_stats = calculate_error_stats(
            result[
                :,
                :,
                :,
                0
            ],
            target_i8[
                :,
                :,
                :,
                0
            ]
        )

        max_stats = calculate_error_stats(
            result[
                :,
                :,
                :,
                1
            ],
            target_i8[
                :,
                :,
                :,
                1
            ]
        )

        var_stats = calculate_error_stats(
            result[
                :,
                :,
                :,
                2
            ],
            target_i8[
                :,
                :,
                :,
                2
            ]
        )

        total_stats = calculate_error_stats(
            result,
            target_i8
        )

        print_channel_stats(
            "Mean",
            mean_stats
        )

        print_channel_stats(
            "Max",
            max_stats
        )

        print_channel_stats(
            "Variance",
            var_stats
        )

        print_channel_stats(
            "TOTAL",
            total_stats
        )

        scores.append(
            (
                total_stats[
                    "exact"
                ],
                -total_stats[
                    "mae"
                ],
                -total_stats[
                    "max_abs"
                ],
                name
            )
        )

    # ========================================================================
    # Select best
    #
    # Priority:
    #
    # 1. exact matches
    # 2. MAE
    # 3. maximum error
    # ========================================================================

    scores.sort(
        reverse=True
    )

    best_name = scores[
        0
    ][
        3
    ]

    best = candidate_outputs[
        best_name
    ]

    print()
    print(
        "=" * 100
    )

    print(
        "BEST FPGA PREPROCESSING CONFIGURATION"
    )

    print(
        "=" * 100
    )

    print(
        "Best candidate:",
        best_name
    )

    best_total = calculate_error_stats(
        best,
        target_i8
    )

    print_channel_stats(
        "TOTAL",
        best_total
    )

    # ========================================================================
    # Difference histogram
    # ========================================================================

    diff = (
        best.astype(
            np.int32
        )
        -
        target_i8.astype(
            np.int32
        )
    )

    print()
    print(
        "Difference histogram:"
    )

    unique_diff, counts = np.unique(
        diff,
        return_counts=True
    )

    for d, count in zip(
        unique_diff,
        counts
    ):

        if abs(
            int(d)
        ) <= 10:

            print(
                f"  diff={int(d):+3d} "
                f": {int(count):6d}"
            )

    # ========================================================================
    # Export sample
    # ========================================================================

    sample = args.export_sample

    if (
        sample < 0
        or sample >= len(x_test)
    ):

        raise ValueError(
            f"Invalid sample {sample}"
        )

    sample_dir = (
        output_dir
        /
        f"sample_{sample:03d}"
    )

    sample_dir.mkdir(
        parents=True,
        exist_ok=True
    )

    # FPGA Golden

    write_int8_mem(
        sample_dir
        /
        "fpga_feature_int8.mem",
        best[
            sample
        ]
    )

    # Original model Golden

    write_int8_mem(
        sample_dir
        /
        "model_feature_int8.mem",
        target_i8[
            sample
        ]
    )

    # Difference

    np.save(
        sample_dir
        /
        "fpga_feature_int8.npy",
        best[
            sample
        ].astype(
            np.int8
        )
    )

    np.save(
        sample_dir
        /
        "model_feature_int8.npy",
        target_i8[
            sample
        ].astype(
            np.int8
        )
    )

    np.save(
        sample_dir
        /
        "difference.npy",
        diff[
            sample
        ]
    )

    # ========================================================================
    # Also save ALL best FPGA features
    # ========================================================================

    np.save(
        output_dir
        /
        "fpga_x_test_int8.npy",
        best.astype(
            np.int8
        )
    )

    np.save(
        output_dir
        /
        "model_x_test_int8.npy",
        target_i8.astype(
            np.int8
        )
    )

    np.save(
        output_dir
        /
        "fpga_vs_model_diff.npy",
        diff.astype(
            np.int16
        )
    )

    # ========================================================================
    # Summary text
    # ========================================================================

    summary_path = (
        output_dir
        /
        "summary.txt"
    )

    with open(
        summary_path,
        "w",
        encoding="utf-8"
    ) as f:

        f.write(
            f"Best candidate: "
            f"{best_name}\n"
        )

        f.write(
            f"Total values: "
            f"{best_total['total']}\n"
        )

        f.write(
            f"Exact: "
            f"{best_total['exact']}\n"
        )

        f.write(
            f"Within 1: "
            f"{best_total['within1']}\n"
        )

        f.write(
            f"Within 2: "
            f"{best_total['within2']}\n"
        )

        f.write(
            f"Max abs error: "
            f"{best_total['max_abs']}\n"
        )

        f.write(
            f"MAE: "
            f"{best_total['mae']}\n"
        )

    print()
    print(
        "Export sample :",
        sample
    )

    print(
        "Export dir    :",
        sample_dir
    )

    print(
        "Summary       :",
        summary_path
    )

    print(
        "=" * 100
    )


if __name__ == "__main__":
    main()