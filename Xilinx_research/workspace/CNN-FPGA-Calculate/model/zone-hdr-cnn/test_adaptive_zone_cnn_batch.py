#!/usr/bin/env python3
# -*- coding: utf-8 -*-

import argparse
import csv
import json
from pathlib import Path

import cv2
import numpy as np
import tensorflow as tf


def read_rgb(path: Path):
    img = cv2.imread(str(path), cv2.IMREAD_UNCHANGED)
    if img is None:
        raise RuntimeError(f"Failed to read: {path}")

    if img.ndim != 3 or img.shape[2] != 3:
        raise RuntimeError(f"Expected 3-channel image: {path}")

    img = cv2.cvtColor(img, cv2.COLOR_BGR2RGB)

    if img.dtype == np.uint16:
        div = 65535.0
    elif img.dtype == np.uint8:
        div = 255.0
    else:
        raise RuntimeError(f"Unsupported dtype {img.dtype}: {path}")

    return np.clip(img.astype(np.float32) / div, 0.0, 1.0)


def luma(rgb):
    return (
        0.299 * rgb[..., 0]
        + 0.587 * rgb[..., 1]
        + 0.114 * rgb[..., 2]
    ).astype(np.float32)


def bounds(length, zones):
    b = np.floor(
        np.arange(zones + 1, dtype=np.float64)
        * float(length)
        / float(zones)
    ).astype(np.int32)
    b[-1] = length
    return b


def zone_features(rgb, gw=24, gh=8):
    h, w = rgb.shape[:2]
    y = luma(rgb)

    xb = bounds(w, gw)
    yb = bounds(h, gh)

    feat = np.zeros((gh, gw, 3), np.float32)
    meta = []

    for zy in range(gh):
        for zx in range(gw):
            zone = y[
                yb[zy]:yb[zy + 1],
                xb[zx]:xb[zx + 1]
            ]

            mean_y = float(zone.mean())
            max_y = float(zone.max())
            var_y = float(zone.var())

            feat[zy, zx] = [
                mean_y,
                max_y,
                var_y
            ]

            meta.append({
                "zone_id": zy * gw + zx,
                "zone_x": zx,
                "zone_y": zy,
                "x_start": int(xb[zx]),
                "x_end_exclusive": int(xb[zx + 1]),
                "y_start": int(yb[zy]),
                "y_end_exclusive": int(yb[zy + 1]),
                "pixel_count": int(zone.size),
                "mean_y": mean_y,
                "max_y": max_y,
                "variance_y": var_y,
            })

    return feat, meta, xb, yb


def zone_target(rgb, gw=24, gh=8, mean_weight=0.70):
    h, w = rgb.shape[:2]
    y = luma(rgb)

    xb = bounds(w, gw)
    yb = bounds(h, gh)

    out = np.zeros((gh, gw), np.float32)

    for zy in range(gh):
        for zx in range(gw):
            zone = y[
                yb[zy]:yb[zy + 1],
                xb[zx]:xb[zx + 1]
            ]

            out[zy, zx] = np.clip(
                mean_weight * zone.mean()
                + (1.0 - mean_weight) * zone.max(),
                0.0,
                1.0
            )

    return out


def save_heatmap(path, m, scale=50):
    q = np.clip(
        m * 255.0,
        0,
        255
    ).astype(np.uint8)

    q = cv2.resize(
        q,
        (
            q.shape[1] * scale,
            q.shape[0] * scale
        ),
        interpolation=cv2.INTER_NEAREST
    )

    heat = cv2.applyColorMap(
        q,
        cv2.COLORMAP_TURBO
    )

    cv2.imwrite(str(path), heat)


def save_overlay(path, rgb, pred, xb, yb):
    img = cv2.cvtColor(
        np.clip(rgb * 255.0, 0, 255).astype(np.uint8),
        cv2.COLOR_RGB2BGR
    )

    h, w = img.shape[:2]
    ratio = min(1.0, 1600.0 / w)

    if ratio < 1.0:
        img = cv2.resize(
            img,
            (
                int(round(w * ratio)),
                int(round(h * ratio))
            ),
            interpolation=cv2.INTER_AREA
        )

    for x in xb:
        px = int(round(x * ratio))
        cv2.line(
            img,
            (px, 0),
            (px, img.shape[0] - 1),
            (0, 255, 0),
            1
        )

    for y in yb:
        py = int(round(y * ratio))
        cv2.line(
            img,
            (0, py),
            (img.shape[1] - 1, py),
            (0, 255, 0),
            1
        )

    for zy in range(pred.shape[0]):
        for zx in range(pred.shape[1]):
            cx = int(
                round(
                    (xb[zx] + xb[zx + 1])
                    * 0.5
                    * ratio
                )
            )
            cy = int(
                round(
                    (yb[zy] + yb[zy + 1])
                    * 0.5
                    * ratio
                )
            )

            v = int(round(pred[zy, zx] * 255.0))

            cv2.putText(
                img,
                str(v),
                (cx - 10, cy + 4),
                cv2.FONT_HERSHEY_SIMPLEX,
                0.32,
                (0, 0, 255),
                1,
                cv2.LINE_AA
            )

    cv2.imwrite(str(path), img)


def find_images(input_dir: Path):
    exts = {
        ".png", ".jpg", ".jpeg",
        ".bmp", ".tif", ".tiff"
    }

    return sorted([
        p for p in input_dir.iterdir()
        if p.is_file()
        and p.suffix.lower() in exts
    ])


def test_one(
    model,
    image_path,
    target_path,
    output_dir,
    gw,
    gh,
    mean_weight
):
    rgb = read_rgb(image_path)
    h, w = rgb.shape[:2]

    feat, meta, xb, yb = zone_features(
        rgb,
        gw,
        gh
    )

    pred = model(
        feat[None, ...],
        training=False
    ).numpy()[0, ..., 0]

    pred = np.clip(
        pred,
        0.0,
        1.0
    )

    pred_u8 = np.clip(
        np.round(pred * 255.0),
        0,
        255
    ).astype(np.uint8)

    gt = None
    metrics = {}

    if target_path is not None and target_path.exists():
        target_rgb = read_rgb(target_path)

        gt = zone_target(
            target_rgb,
            gw,
            gh,
            mean_weight
        )

        err = pred - gt

        metrics = {
            "mae": float(
                np.mean(
                    np.abs(err)
                )
            ),
            "rmse": float(
                np.sqrt(
                    np.mean(
                        err * err
                    )
                )
            ),
            "max_abs_error": float(
                np.max(
                    np.abs(err)
                )
            ),
            "mean_gt": float(
                gt.mean()
            )
        }

    image_out = output_dir / image_path.stem
    image_out.mkdir(
        parents=True,
        exist_ok=True
    )

    np.savetxt(
        image_out / "backlight_map_float.csv",
        pred,
        delimiter=",",
        fmt="%.8f"
    )

    np.savetxt(
        image_out / "backlight_map_uint8.csv",
        pred_u8,
        delimiter=",",
        fmt="%d"
    )

    save_heatmap(
        image_out / "backlight_heatmap.png",
        pred
    )

    save_overlay(
        image_out / "zone_overlay.png",
        rgb,
        pred,
        xb,
        yb
    )

    if gt is not None:
        save_heatmap(
            image_out / "ground_truth_heatmap.png",
            gt
        )

        save_heatmap(
            image_out / "absolute_error_heatmap.png",
            np.abs(pred - gt)
        )

    with open(
        image_out / "zone_output.csv",
        "w",
        newline="",
        encoding="utf-8"
    ) as f:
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
            "prediction_uint8"
        ]

        if gt is not None:
            fields += [
                "ground_truth",
                "abs_error"
            ]

        writer = csv.DictWriter(
            f,
            fieldnames=fields
        )
        writer.writeheader()

        for row in meta:
            zy = row["zone_y"]
            zx = row["zone_x"]

            out = dict(row)

            out["prediction_float"] = float(
                pred[zy, zx]
            )

            out["prediction_uint8"] = int(
                pred_u8[zy, zx]
            )

            if gt is not None:
                out["ground_truth"] = float(
                    gt[zy, zx]
                )

                out["abs_error"] = float(
                    abs(
                        pred[zy, zx]
                        - gt[zy, zx]
                    )
                )

            writer.writerow(out)

    summary = {
        "file": image_path.name,
        "width": int(w),
        "height": int(h),
        "aspect_ratio": float(
            w / float(h)
        ),
        "prediction_min": float(
            pred.min()
        ),
        "prediction_max": float(
            pred.max()
        ),
        "prediction_mean": float(
            pred.mean()
        ),
        "prediction_uint8_min": int(
            pred_u8.min()
        ),
        "prediction_uint8_max": int(
            pred_u8.max()
        ),
        "all_zero": bool(
            np.all(pred_u8 == 0)
        ),
        **metrics
    }

    (
        image_out /
        "test_summary.json"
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
        default="model/zone_cnn_v2/zone_cnn_best.h5"
    )

    ap.add_argument(
        "--input-dir",
        default="alg_Ground_Truth/dataset/sim_hdr_v4/input"
    )

    ap.add_argument(
        "--target-dir",
        default="alg_Ground_Truth/dataset/sim_hdr_v4/target"
    )

    ap.add_argument(
        "--output",
        default="result/zone_cnn_v2_batch"
    )

    ap.add_argument(
        "--limit",
        type=int,
        default=20,
        help="0 = all images"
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

    args = ap.parse_args()

    input_dir = Path(args.input_dir)
    target_dir = Path(args.target_dir)
    output_dir = Path(args.output)

    output_dir.mkdir(
        parents=True,
        exist_ok=True
    )

    images = find_images(
        input_dir
    )

    images = images[args.start:]

    if args.limit > 0:
        images = images[:args.limit]

    if not images:
        raise RuntimeError(
            "No images selected."
        )

    model = tf.keras.models.load_model(
        args.model,
        compile=False
    )

    print("=" * 80)
    print("Adaptive Zone CNN Batch Test")
    print("=" * 80)
    print("Model      :", args.model)
    print("Input dir  :", input_dir)
    print("Target dir :", target_dir)
    print("Images     :", len(images))
    print("Model input:", model.input_shape)
    print("Model out  :", model.output_shape)
    print("=" * 80)

    rows = []

    for index, image_path in enumerate(
        images,
        start=1
    ):
        target_path = None

        if not args.no_target:
            candidate = (
                target_dir /
                image_path.name
            )

            if candidate.exists():
                target_path = candidate

        print(
            f"[{index:4d}/{len(images):4d}] "
            f"{image_path.name}",
            end=""
        )

        try:
            summary = test_one(
                model,
                image_path,
                target_path,
                output_dir,
                args.grid_width,
                args.grid_height,
                args.gt_mean_weight
            )

            rows.append(summary)

            print(
                "  "
                f"range={summary['prediction_uint8_min']}"
                f"~{summary['prediction_uint8_max']}"
                f" mean={summary['prediction_mean']:.4f}"
                f" all_zero={summary['all_zero']}",
                end=""
            )

            if "mae" in summary:
                print(
                    f" MAE={summary['mae']:.6f}"
                    f" RMSE={summary['rmse']:.6f}"
                )
            else:
                print()

        except Exception as exc:
            print(
                f" ERROR: {exc}"
            )

    if not rows:
        raise RuntimeError(
            "All images failed."
        )

    # --------------------------------------------------------
    # Summary CSV
    # --------------------------------------------------------

    fields = [
        "file",
        "width",
        "height",
        "aspect_ratio",
        "prediction_min",
        "prediction_max",
        "prediction_mean",
        "prediction_uint8_min",
        "prediction_uint8_max",
        "all_zero",
        "mae",
        "rmse",
        "max_abs_error",
        "mean_gt"
    ]

    with open(
        output_dir /
        "batch_summary.csv",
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
        writer.writerows(rows)

    valid_metrics = [
        r for r in rows
        if "mae" in r
    ]

    overall = {
        "images_processed": len(rows),
        "all_zero_images": int(
            sum(
                1
                for r in rows
                if r["all_zero"]
            )
        ),
        "prediction_mean_all_images": float(
            np.mean([
                r["prediction_mean"]
                for r in rows
            ])
        )
    }

    if valid_metrics:
        overall.update({
            "mean_mae": float(
                np.mean([
                    r["mae"]
                    for r in valid_metrics
                ])
            ),
            "mean_rmse": float(
                np.mean([
                    r["rmse"]
                    for r in valid_metrics
                ])
            ),
            "mean_max_abs_error": float(
                np.mean([
                    r["max_abs_error"]
                    for r in valid_metrics
                ])
            ),
            "worst_mae_file": max(
                valid_metrics,
                key=lambda r: r["mae"]
            )["file"],
            "worst_mae": float(
                max(
                    r["mae"]
                    for r in valid_metrics
                )
            )
        })

    (
        output_dir /
        "batch_summary.json"
    ).write_text(
        json.dumps(
            overall,
            indent=2
        ),
        encoding="utf-8"
    )

    print()
    print("=" * 80)
    print("Batch test completed")
    print("=" * 80)

    for k, v in overall.items():
        print(
            f"{k:28s}: {v}"
        )

    print(
        "Summary CSV :",
        output_dir /
        "batch_summary.csv"
    )

    print(
        "Summary JSON:",
        output_dir /
        "batch_summary.json"
    )


if __name__ == "__main__":
    main()
