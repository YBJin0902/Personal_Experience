#!/usr/bin/env python3
# -*- coding: utf-8 -*-

import argparse
import csv
from pathlib import Path

import cv2
import numpy as np


GRID_H = 8
GRID_W = 24


# ============================================================================
# Load RGB PNG
#
# Dataset PNG is expected to be RGB content saved by OpenCV.
# OpenCV reads as BGR, therefore convert back to RGB.
#
# Supports:
#   uint8
#   uint16
# ============================================================================

def load_rgb_float(path):

    image = cv2.imread(
        str(path),
        cv2.IMREAD_UNCHANGED
    )

    if image is None:
        raise RuntimeError(
            f"Failed to read image: {path}"
        )

    if image.ndim != 3 or image.shape[2] != 3:
        raise RuntimeError(
            f"Expected 3-channel image: {path}, "
            f"shape={image.shape}"
        )

    image = cv2.cvtColor(
        image,
        cv2.COLOR_BGR2RGB
    )

    if image.dtype == np.uint16:

        rgb = (
            image.astype(np.float32)
            /
            np.float32(65535.0)
        )

    elif image.dtype == np.uint8:

        rgb = (
            image.astype(np.float32)
            /
            np.float32(255.0)
        )

    else:

        raise RuntimeError(
            f"Unsupported image dtype: "
            f"{image.dtype} ({path})"
        )

    return rgb


# ============================================================================
# Original floating-point zone features
#
# Feature channels:
#
#   0 Mean luminance
#   1 Max luminance
#   2 Variance luminance
#
# Frozen spatial definition:
#
# x0 = floor(zx     * W / 24)
# x1 = floor((zx+1) * W / 24)
#
# y0 = floor(zy     * H / 8)
# y1 = floor((zy+1) * H / 8)
#
# ============================================================================

def extract_float_features(rgb):

    h, w, _ = rgb.shape

    # ------------------------------------------------------------------------
    # Training/reference luminance
    #
    # Keep float32 arithmetic because cache is float32.
    # ------------------------------------------------------------------------

    r = rgb[:, :, 0]
    g = rgb[:, :, 1]
    b = rgb[:, :, 2]

    y = (
        np.float32(0.299) * r
        +
        np.float32(0.587) * g
        +
        np.float32(0.114) * b
    ).astype(np.float32)

    features = np.zeros(
        (
            GRID_H,
            GRID_W,
            3
        ),
        dtype=np.float32
    )

    for zy in range(GRID_H):

        y0 = (
            zy * h
        ) // GRID_H

        y1 = (
            (zy + 1) * h
        ) // GRID_H

        for zx in range(GRID_W):

            x0 = (
                zx * w
            ) // GRID_W

            x1 = (
                (zx + 1) * w
            ) // GRID_W

            zone = y[
                y0:y1,
                x0:x1
            ]

            if zone.size == 0:
                raise RuntimeError(
                    f"Empty zone ({zx},{zy}) "
                    f"for image size {w}x{h}"
                )

            features[
                zy,
                zx,
                0
            ] = np.mean(
                zone,
                dtype=np.float32
            )

            features[
                zy,
                zx,
                1
            ] = np.max(
                zone
            )

            features[
                zy,
                zx,
                2
            ] = np.var(
                zone,
                dtype=np.float32
            )

    return features


# ============================================================================
# Distance
# ============================================================================

def feature_error(a, b):

    diff = (
        a.astype(np.float64)
        -
        b.astype(np.float64)
    )

    mae = float(
        np.mean(
            np.abs(diff)
        )
    )

    max_abs = float(
        np.max(
            np.abs(diff)
        )
    )

    rmse = float(
        np.sqrt(
            np.mean(
                diff * diff
            )
        )
    )

    return (
        mae,
        rmse,
        max_abs
    )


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
        "--output",
        default=(
            "zone_cnn_v2_int8_final/"
            "fpga_model/"
            "recovered_test_mapping.csv"
        )
    )

    parser.add_argument(
        "--limit-images",
        type=int,
        default=0,
        help="0 = all images"
    )

    args = parser.parse_args()

    cache_path = Path(
        args.cache
    )

    input_dir = Path(
        args.input_dir
    )

    output_path = Path(
        args.output
    )

    output_path.parent.mkdir(
        parents=True,
        exist_ok=True
    )

    # ========================================================================
    # Cache
    # ========================================================================

    data = np.load(
        cache_path
    )

    x_test = np.asarray(
        data["x_test"],
        dtype=np.float32
    )

    print(
        "=" * 90
    )

    print(
        "RECOVER TEST IMAGE MAPPING"
    )

    print(
        "=" * 90
    )

    print(
        "Cache     :",
        cache_path
    )

    print(
        "Input dir :",
        input_dir
    )

    print(
        "x_test    :",
        x_test.shape
    )

    if (
        x_test.ndim != 4
        or
        x_test.shape[1:]
        !=
        (
            GRID_H,
            GRID_W,
            3
        )
    ):
        raise RuntimeError(
            "Unexpected x_test shape: "
            f"{x_test.shape}"
        )

    # ========================================================================
    # Images
    # ========================================================================

    image_paths = sorted(
        input_dir.glob(
            "*.png"
        )
    )

    if args.limit_images > 0:

        image_paths = image_paths[
            :args.limit_images
        ]

    if not image_paths:
        raise RuntimeError(
            f"No PNG files found: "
            f"{input_dir}"
        )

    print(
        "Images    :",
        len(image_paths)
    )

    # ========================================================================
    # Precompute features for every image
    # ========================================================================

    print()
    print(
        "Computing feature tensors for all images..."
    )

    image_features = []

    valid_paths = []

    for idx, path in enumerate(
        image_paths
    ):

        try:

            rgb = load_rgb_float(
                path
            )

            feature = (
                extract_float_features(
                    rgb
                )
            )

            image_features.append(
                feature
            )

            valid_paths.append(
                path
            )

        except Exception as exc:

            print(
                "[SKIP]",
                path.name,
                ":",
                exc
            )

        if (
            (idx + 1) % 50
            ==
            0
        ):
            print(
                f"  processed "
                f"{idx + 1}/"
                f"{len(image_paths)}"
            )

    if not image_features:
        raise RuntimeError(
            "No valid image features generated."
        )

    image_features = np.stack(
        image_features,
        axis=0
    ).astype(
        np.float32
    )

    print(
        "Candidate feature tensor:",
        image_features.shape
    )

    # ========================================================================
    # Match every x_test sample
    #
    # Use full 576-value MAE.
    # ========================================================================

    results = []

    used_candidates = set()

    print()
    print(
        "=" * 90
    )

    print(
        "MATCHING"
    )

    print(
        "=" * 90
    )

    for test_idx in range(
        x_test.shape[0]
    ):

        target = x_test[
            test_idx
        ]

        diff = (
            image_features.astype(
                np.float64
            )
            -
            target[
                None,
                ...
            ].astype(
                np.float64
            )
        )

        mae = np.mean(
            np.abs(
                diff
            ),
            axis=(
                1,
                2,
                3
            )
        )

        best_order = np.argsort(
            mae
        )

        best_idx = int(
            best_order[0]
        )

        second_idx = int(
            best_order[1]
        ) if len(best_order) > 1 else best_idx

        best_path = valid_paths[
            best_idx
        ]

        best_feature = image_features[
            best_idx
        ]

        (
            best_mae,
            best_rmse,
            best_max
        ) = feature_error(
            best_feature,
            target
        )

        second_mae = float(
            mae[
                second_idx
            ]
        )

        unique = (
            best_idx
            not in used_candidates
        )

        used_candidates.add(
            best_idx
        )

        results.append(
            {
                "test_index":
                    test_idx,

                "filename":
                    best_path.name,

                "candidate_index":
                    best_idx,

                "mae":
                    best_mae,

                "rmse":
                    best_rmse,

                "max_abs":
                    best_max,

                "second_best_mae":
                    second_mae,

                "unique_candidate":
                    int(unique),
            }
        )

        print(
            f"x_test[{test_idx:3d}] "
            f"-> "
            f"{best_path.name:30s} "
            f"MAE={best_mae:.10e} "
            f"MAX={best_max:.10e} "
            f"2nd={second_mae:.10e}"
        )

    # ========================================================================
    # Save mapping
    # ========================================================================

    with open(
        output_path,
        "w",
        newline="",
        encoding="utf-8"
    ) as f:

        writer = csv.DictWriter(
            f,
            fieldnames=[
                "test_index",
                "filename",
                "candidate_index",
                "mae",
                "rmse",
                "max_abs",
                "second_best_mae",
                "unique_candidate",
            ]
        )

        writer.writeheader()

        writer.writerows(
            results
        )

    # ========================================================================
    # Summary
    # ========================================================================

    maes = np.asarray(
        [
            r["mae"]
            for r in results
        ],
        dtype=np.float64
    )

    max_errors = np.asarray(
        [
            r["max_abs"]
            for r in results
        ],
        dtype=np.float64
    )

    unique_count = sum(
        int(
            r["unique_candidate"]
        )
        for r in results
    )

    exact_like = int(
        np.count_nonzero(
            maes < 1e-7
        )
    )

    near_exact = int(
        np.count_nonzero(
            maes < 1e-5
        )
    )

    print()
    print(
        "=" * 90
    )

    print(
        "RECOVERY RESULT"
    )

    print(
        "=" * 90
    )

    print(
        "x_test samples :",
        len(results)
    )

    print(
        "Unique images  :",
        unique_count,
        "/",
        len(results)
    )

    print(
        "MAE < 1e-7     :",
        exact_like,
        "/",
        len(results)
    )

    print(
        "MAE < 1e-5     :",
        near_exact,
        "/",
        len(results)
    )

    print(
        "Mean best MAE  :",
        float(
            np.mean(
                maes
            )
        )
    )

    print(
        "Worst best MAE :",
        float(
            np.max(
                maes
            )
        )
    )

    print(
        "Worst max abs  :",
        float(
            np.max(
                max_errors
            )
        )
    )

    print(
        "Mapping CSV    :",
        output_path
    )

    print(
        "=" * 90
    )


if __name__ == "__main__":
    main()