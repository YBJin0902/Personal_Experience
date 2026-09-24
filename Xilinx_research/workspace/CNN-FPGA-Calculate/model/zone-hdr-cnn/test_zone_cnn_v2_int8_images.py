#!/usr/bin/env python3
# -*- coding: utf-8 -*-

import argparse
import csv
import json
from pathlib import Path

import cv2
import numpy as np
import tensorflow as tf


# ============================================================
# Image / feature extraction
# ============================================================

def read_rgb(path: Path):
    img = cv2.imread(
        str(path),
        cv2.IMREAD_UNCHANGED
    )

    if img is None:
        raise RuntimeError(
            f"Failed to read image: {path}"
        )

    if img.ndim != 3 or img.shape[2] != 3:
        raise RuntimeError(
            f"Expected RGB image: {path}"
        )

    img = cv2.cvtColor(
        img,
        cv2.COLOR_BGR2RGB
    )

    if img.dtype == np.uint16:
        div = 65535.0
    elif img.dtype == np.uint8:
        div = 255.0
    else:
        raise RuntimeError(
            f"Unsupported dtype {img.dtype}: {path}"
        )

    return np.clip(
        img.astype(np.float32) / div,
        0.0,
        1.0
    )


def luma(rgb):
    return (
        0.299 * rgb[..., 0]
        + 0.587 * rgb[..., 1]
        + 0.114 * rgb[..., 2]
    ).astype(np.float32)


def make_bounds(length, zones):
    b = np.floor(
        np.arange(
            zones + 1,
            dtype=np.float64
        )
        * float(length)
        / float(zones)
    ).astype(np.int32)

    b[-1] = length

    return b


def extract_zone_features(
    rgb,
    grid_w=24,
    grid_h=8
):
    h, w = rgb.shape[:2]

    y = luma(rgb)

    xb = make_bounds(
        w,
        grid_w
    )

    yb = make_bounds(
        h,
        grid_h
    )

    features = np.zeros(
        (
            grid_h,
            grid_w,
            3
        ),
        dtype=np.float32
    )

    meta = []

    for zy in range(grid_h):
        for zx in range(grid_w):
            zone = y[
                yb[zy]:yb[zy + 1],
                xb[zx]:xb[zx + 1]
            ]

            mean_y = float(
                zone.mean()
            )

            max_y = float(
                zone.max()
            )

            var_y = float(
                zone.var()
            )

            features[
                zy,
                zx
            ] = [
                mean_y,
                max_y,
                var_y
            ]

            meta.append({
                "zone_id":
                    zy * grid_w + zx,

                "zone_x":
                    zx,

                "zone_y":
                    zy,

                "x_start":
                    int(xb[zx]),

                "x_end_exclusive":
                    int(xb[zx + 1]),

                "y_start":
                    int(yb[zy]),

                "y_end_exclusive":
                    int(yb[zy + 1]),

                "pixel_count":
                    int(zone.size),

                "mean_y":
                    mean_y,

                "max_y":
                    max_y,

                "variance_y":
                    var_y,
            })

    return (
        features,
        meta,
        xb,
        yb
    )


def make_zone_target(
    rgb,
    grid_w=24,
    grid_h=8,
    mean_weight=0.70
):
    h, w = rgb.shape[:2]

    y = luma(rgb)

    xb = make_bounds(
        w,
        grid_w
    )

    yb = make_bounds(
        h,
        grid_h
    )

    target = np.zeros(
        (
            grid_h,
            grid_w
        ),
        dtype=np.float32
    )

    for zy in range(grid_h):
        for zx in range(grid_w):
            zone = y[
                yb[zy]:yb[zy + 1],
                xb[zx]:xb[zx + 1]
            ]

            target[
                zy,
                zx
            ] = np.clip(
                mean_weight
                * zone.mean()
                + (
                    1.0
                    - mean_weight
                )
                * zone.max(),
                0.0,
                1.0
            )

    return target


# ============================================================
# TFLite inference
# ============================================================

def quantize_input(
    x_float,
    input_detail
):
    scale, zero = (
        input_detail[
            "quantization"
        ]
    )

    if scale == 0:
        raise RuntimeError(
            "Input scale is zero."
        )

    q = np.round(
        x_float
        / scale
        + zero
    )

    info = np.iinfo(
        input_detail[
            "dtype"
        ]
    )

    return np.clip(
        q,
        info.min,
        info.max
    ).astype(
        input_detail[
            "dtype"
        ]
    )


def dequantize_output(
    q,
    output_detail
):
    scale, zero = (
        output_detail[
            "quantization"
        ]
    )

    if scale == 0:
        raise RuntimeError(
            "Output scale is zero."
        )

    return (
        q.astype(
            np.float32
        )
        - zero
    ) * scale


def infer_int8(
    interpreter,
    input_detail,
    output_detail,
    features
):
    x_float = (
        features[
            None,
            ...
        ].astype(
            np.float32
        )
    )

    x_q = quantize_input(
        x_float,
        input_detail
    )

    interpreter.set_tensor(
        input_detail[
            "index"
        ],
        x_q
    )

    interpreter.invoke()

    y_q = interpreter.get_tensor(
        output_detail[
            "index"
        ]
    )

    y_float = dequantize_output(
        y_q,
        output_detail
    )

    y_float = np.clip(
        y_float[
            0,
            ...,
            0
        ],
        0.0,
        1.0
    )

    # Since final output is uint8 scale=1/255 zp=0,
    # this is already the direct backlight map.
    y_u8 = y_q[
        0,
        ...,
        0
    ].astype(
        np.uint8
    )

    return (
        y_float,
        y_u8,
        x_q
    )


# ============================================================
# Visualization
# ============================================================

def save_heatmap(
    path,
    map_float,
    scale=50
):
    q = np.clip(
        map_float
        * 255.0,
        0,
        255
    ).astype(
        np.uint8
    )

    q = cv2.resize(
        q,
        (
            q.shape[1]
            * scale,

            q.shape[0]
            * scale
        ),
        interpolation=
            cv2.INTER_NEAREST
    )

    heat = cv2.applyColorMap(
        q,
        cv2.COLORMAP_TURBO
    )

    cv2.imwrite(
        str(path),
        heat
    )


def save_overlay(
    path,
    rgb,
    pred_u8,
    xb,
    yb
):
    img = cv2.cvtColor(
        np.clip(
            rgb * 255.0,
            0,
            255
        ).astype(
            np.uint8
        ),
        cv2.COLOR_RGB2BGR
    )

    h, w = img.shape[:2]

    ratio = min(
        1.0,
        1600.0
        / float(w)
    )

    if ratio < 1.0:
        img = cv2.resize(
            img,
            (
                int(
                    round(
                        w * ratio
                    )
                ),
                int(
                    round(
                        h * ratio
                    )
                )
            ),
            interpolation=
                cv2.INTER_AREA
        )

    for x in xb:
        px = int(
            round(
                x * ratio
            )
        )

        cv2.line(
            img,
            (
                px,
                0
            ),
            (
                px,
                img.shape[0] - 1
            ),
            (
                0,
                255,
                0
            ),
            1
        )

    for y in yb:
        py = int(
            round(
                y * ratio
            )
        )

        cv2.line(
            img,
            (
                0,
                py
            ),
            (
                img.shape[1] - 1,
                py
            ),
            (
                0,
                255,
                0
            ),
            1
        )

    for zy in range(
        pred_u8.shape[0]
    ):
        for zx in range(
            pred_u8.shape[1]
        ):
            cx = int(
                round(
                    (
                        xb[zx]
                        + xb[zx + 1]
                    )
                    * 0.5
                    * ratio
                )
            )

            cy = int(
                round(
                    (
                        yb[zy]
                        + yb[zy + 1]
                    )
                    * 0.5
                    * ratio
                )
            )

            value = int(
                pred_u8[
                    zy,
                    zx
                ]
            )

            cv2.putText(
                img,
                str(value),
                (
                    cx - 10,
                    cy + 4
                ),
                cv2.FONT_HERSHEY_SIMPLEX,
                0.32,
                (
                    0,
                    0,
                    255
                ),
                1,
                cv2.LINE_AA
            )

    cv2.imwrite(
        str(path),
        img
    )


# ============================================================
# Batch test
# ============================================================

def find_images(
    input_dir
):
    exts = {
        ".png",
        ".jpg",
        ".jpeg",
        ".bmp",
        ".tif",
        ".tiff"
    }

    return sorted(
        [
            p
            for p
            in input_dir.iterdir()
            if (
                p.is_file()
                and p.suffix.lower()
                in exts
            )
        ]
    )


def test_one(
    interpreter,
    input_detail,
    output_detail,
    image_path,
    target_path,
    output_dir,
    grid_w,
    grid_h,
    gt_mean_weight
):
    rgb = read_rgb(
        image_path
    )

    h, w = rgb.shape[:2]

    (
        features,
        meta,
        xb,
        yb
    ) = extract_zone_features(
        rgb,
        grid_w,
        grid_h
    )

    (
        pred_float,
        pred_u8,
        input_q
    ) = infer_int8(
        interpreter,
        input_detail,
        output_detail,
        features
    )

    image_out = (
        output_dir
        / image_path.stem
    )

    image_out.mkdir(
        parents=True,
        exist_ok=True
    )

    gt = None
    metrics = {}

    if (
        target_path is not None
        and target_path.exists()
    ):
        target_rgb = read_rgb(
            target_path
        )

        gt = make_zone_target(
            target_rgb,
            grid_w,
            grid_h,
            gt_mean_weight
        )

        error = (
            pred_float
            - gt
        )

        metrics = {
            "mae":
                float(
                    np.mean(
                        np.abs(
                            error
                        )
                    )
                ),

            "rmse":
                float(
                    np.sqrt(
                        np.mean(
                            error
                            * error
                        )
                    )
                ),

            "max_abs_error":
                float(
                    np.max(
                        np.abs(
                            error
                        )
                    )
                ),

            "gt_mean":
                float(
                    gt.mean()
                ),
        }

    # --------------------------------------------------------
    # CSV maps
    # --------------------------------------------------------

    np.savetxt(
        image_out
        / "backlight_map_uint8.csv",
        pred_u8,
        fmt="%d",
        delimiter=","
    )

    np.savetxt(
        image_out
        / "backlight_map_float.csv",
        pred_float,
        fmt="%.8f",
        delimiter=","
    )

    # Quantized CNN input for FPGA checking.
    np.save(
        image_out
        / "zone_input_uint8.npy",
        input_q
    )

    # --------------------------------------------------------
    # Images
    # --------------------------------------------------------

    save_heatmap(
        image_out
        / "backlight_heatmap.png",
        pred_float
    )

    save_overlay(
        image_out
        / "zone_overlay.png",
        rgb,
        pred_u8,
        xb,
        yb
    )

    if gt is not None:
        save_heatmap(
            image_out
            / "ground_truth_heatmap.png",
            gt
        )

        save_heatmap(
            image_out
            / "absolute_error_heatmap.png",
            np.abs(
                pred_float
                - gt
            )
        )

    # --------------------------------------------------------
    # Zone output CSV
    # --------------------------------------------------------

    fields = [
        "zone_id",
        "zone_x",
        "zone_y",
        "x_start",
        "x_end_exclusive",
        "y_start",
        "y_end_exclusive",
        "pixel_count",
        "mean_y",
        "max_y",
        "variance_y",
        "prediction_float",
        "prediction_uint8",
    ]

    if gt is not None:
        fields += [
            "ground_truth",
            "abs_error",
        ]

    with open(
        image_out
        / "zone_output.csv",
        "w",
        newline="",
        encoding="utf-8"
    ) as f:
        writer = csv.DictWriter(
            f,
            fieldnames=fields
        )

        writer.writeheader()

        for row in meta:
            zy = row[
                "zone_y"
            ]

            zx = row[
                "zone_x"
            ]

            out = dict(
                row
            )

            out[
                "prediction_float"
            ] = float(
                pred_float[
                    zy,
                    zx
                ]
            )

            out[
                "prediction_uint8"
            ] = int(
                pred_u8[
                    zy,
                    zx
                ]
            )

            if gt is not None:
                out[
                    "ground_truth"
                ] = float(
                    gt[
                        zy,
                        zx
                    ]
                )

                out[
                    "abs_error"
                ] = float(
                    abs(
                        pred_float[
                            zy,
                            zx
                        ]
                        - gt[
                            zy,
                            zx
                        ]
                    )
                )

            writer.writerow(
                out
            )

    summary = {
        "file":
            image_path.name,

        "width":
            int(w),

        "height":
            int(h),

        "prediction_min":
            float(
                pred_float.min()
            ),

        "prediction_max":
            float(
                pred_float.max()
            ),

        "prediction_mean":
            float(
                pred_float.mean()
            ),

        "prediction_uint8_min":
            int(
                pred_u8.min()
            ),

        "prediction_uint8_max":
            int(
                pred_u8.max()
            ),

        "prediction_uint8_mean":
            float(
                pred_u8.mean()
            ),

        "all_zero":
            bool(
                np.all(
                    pred_u8 == 0
                )
            ),

        **metrics
    }

    (
        image_out
        / "test_summary.json"
    ).write_text(
        json.dumps(
            summary,
            indent=2
        ),
        encoding="utf-8"
    )

    return summary


def main():
    ap = argparse.ArgumentParser()

    ap.add_argument(
        "--model",
        default=(
            "zone_cnn_v2_int8_final/"
            "zone_cnn_v2_int8.tflite"
        )
    )

    ap.add_argument(
        "--input-dir",
        default=(
            "alg_Ground_Truth/"
            "dataset/sim_hdr_v4/input"
        )
    )

    ap.add_argument(
        "--target-dir",
        default=(
            "alg_Ground_Truth/"
            "dataset/sim_hdr_v4/target"
        )
    )

    ap.add_argument(
        "--output",
        default=(
            "result/"
            "zone_cnn_v2_int8_images"
        )
    )

    ap.add_argument(
        "--limit",
        type=int,
        default=10
    )

    ap.add_argument(
        "--start",
        type=int,
        default=0
    )

    ap.add_argument(
        "--grid-width",
        type=int,
        default=24
    )

    ap.add_argument(
        "--grid-height",
        type=int,
        default=8
    )

    ap.add_argument(
        "--gt-mean-weight",
        type=float,
        default=0.70
    )

    ap.add_argument(
        "--no-target",
        action="store_true"
    )

    ap.add_argument(
        "--builtin-ref",
        action="store_true",
        help=(
            "Use TFLite BUILTIN_REF kernels "
            "instead of optimized kernels."
        )
    )

    args = ap.parse_args()

    input_dir = Path(
        args.input_dir
    )

    target_dir = Path(
        args.target_dir
    )

    output_dir = Path(
        args.output
    )

    output_dir.mkdir(
        parents=True,
        exist_ok=True
    )

    resolver = (
        tf.lite.experimental.OpResolverType.BUILTIN_REF
        if args.builtin_ref
        else tf.lite.experimental.OpResolverType.BUILTIN
    )

    interpreter = tf.lite.Interpreter(
        model_path=args.model,
        experimental_op_resolver_type=resolver
    )

    interpreter.allocate_tensors()

    input_detail = (
        interpreter.get_input_details()[0]
    )

    output_detail = (
        interpreter.get_output_details()[0]
    )

    images = find_images(
        input_dir
    )

    images = images[
        args.start:
    ]

    if args.limit > 0:
        images = images[
            :args.limit
        ]

    if not images:
        raise RuntimeError(
            "No input images found."
        )

    print("=" * 88)
    print("Adaptive Zone CNN V2 - INT8 Image Batch Test")
    print("=" * 88)
    print("Model      :", args.model)
    print(
        "Kernel     :",
        (
            "BUILTIN_REF"
            if args.builtin_ref
            else "BUILTIN optimized"
        )
    )
    print("Input dir  :", input_dir)
    print("Target dir :", target_dir)
    print("Images     :", len(images))
    print(
        "Input      :",
        input_detail[
            "shape"
        ],
        input_detail[
            "dtype"
        ],
        input_detail[
            "quantization"
        ]
    )
    print(
        "Output     :",
        output_detail[
            "shape"
        ],
        output_detail[
            "dtype"
        ],
        output_detail[
            "quantization"
        ]
    )
    print("=" * 88)

    rows = []

    for i, image_path in enumerate(
        images,
        start=1
    ):
        target_path = None

        if not args.no_target:
            candidate = (
                target_dir
                / image_path.name
            )

            if candidate.exists():
                target_path = (
                    candidate
                )

        try:
            result = test_one(
                interpreter,
                input_detail,
                output_detail,
                image_path,
                target_path,
                output_dir,
                args.grid_width,
                args.grid_height,
                args.gt_mean_weight
            )

            rows.append(
                result
            )

            print(
                f"[{i:3d}/{len(images):3d}] "
                f"{image_path.name:<28} "
                f"range="
                f"{result['prediction_uint8_min']:3d}"
                f"~"
                f"{result['prediction_uint8_max']:3d} "
                f"mean="
                f"{result['prediction_uint8_mean']:.2f} "
                f"zero="
                f"{result['all_zero']}",
                end=""
            )

            if "mae" in result:
                print(
                    f"  MAE="
                    f"{result['mae']:.6f} "
                    f"RMSE="
                    f"{result['rmse']:.6f}"
                )
            else:
                print()

        except Exception as exc:
            print(
                f"[{i:3d}/{len(images):3d}] "
                f"{image_path.name} "
                f"ERROR: {exc}"
            )

    if not rows:
        raise RuntimeError(
            "All image tests failed."
        )

    # --------------------------------------------------------
    # Batch summary
    # --------------------------------------------------------

    fields = [
        "file",
        "width",
        "height",
        "prediction_min",
        "prediction_max",
        "prediction_mean",
        "prediction_uint8_min",
        "prediction_uint8_max",
        "prediction_uint8_mean",
        "all_zero",
        "mae",
        "rmse",
        "max_abs_error",
        "gt_mean",
    ]

    with open(
        output_dir
        / "batch_summary.csv",
        "w",
        newline="",
        encoding="utf-8"
    ) as f:
        writer = csv.DictWriter(
            f,
            fieldnames=fields,
            extrasaction="ignore"
        )

        writer.writeheader()
        writer.writerows(
            rows
        )

    overall = {
        "images_processed":
            len(rows),

        "all_zero_images":
            int(
                sum(
                    r[
                        "all_zero"
                    ]
                    for r in rows
                )
            ),

        "mean_prediction_uint8":
            float(
                np.mean(
                    [
                        r[
                            "prediction_uint8_mean"
                        ]
                        for r in rows
                    ]
                )
            ),

        "global_min_uint8":
            int(
                min(
                    r[
                        "prediction_uint8_min"
                    ]
                    for r in rows
                )
            ),

        "global_max_uint8":
            int(
                max(
                    r[
                        "prediction_uint8_max"
                    ]
                    for r in rows
                )
            ),
    }

    metrics_rows = [
        r
        for r in rows
        if "mae" in r
    ]

    if metrics_rows:
        overall.update({
            "mean_mae":
                float(
                    np.mean(
                        [
                            r["mae"]
                            for r
                            in metrics_rows
                        ]
                    )
                ),

            "mean_rmse":
                float(
                    np.mean(
                        [
                            r["rmse"]
                            for r
                            in metrics_rows
                        ]
                    )
                ),

            "worst_mae_file":
                max(
                    metrics_rows,
                    key=lambda r:
                        r["mae"]
                )["file"],

            "worst_mae":
                float(
                    max(
                        r["mae"]
                        for r
                        in metrics_rows
                    )
                ),
        })

    (
        output_dir
        / "batch_summary.json"
    ).write_text(
        json.dumps(
            overall,
            indent=2
        ),
        encoding="utf-8"
    )

    print()
    print("=" * 88)
    print("INT8 IMAGE TEST COMPLETE")
    print("=" * 88)

    for k, v in overall.items():
        print(
            f"{k:26s}: {v}"
        )

    print(
        "Output:",
        output_dir
    )

    print("=" * 88)


if __name__ == "__main__":
    main()
