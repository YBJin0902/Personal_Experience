#!/usr/bin/env python3
# -*- coding: utf-8 -*-

import argparse
import csv
import json
import subprocess
import sys
from pathlib import Path

import numpy as np


def main():
    ap = argparse.ArgumentParser()

    ap.add_argument(
        "--reference-script",
        default="fpga_reference_int8_builtin_ref.py"
    )

    ap.add_argument(
        "--model",
        default=(
            "zone_cnn_v2_int8_final/"
            "zone_cnn_v2_int8.tflite"
        )
    )

    ap.add_argument(
        "--cache",
        default=(
            "model/zone_cnn_v1/"
            "zone_dataset_cache.npz"
        )
    )

    ap.add_argument(
        "--output",
        default=(
            "zone_cnn_v2_int8_final/"
            "fpga_model/"
            "golden_builtin_ref_batch"
        )
    )

    ap.add_argument(
        "--limit",
        type=int,
        default=0,
        help="0 = all x_test samples"
    )

    ap.add_argument(
        "--start",
        type=int,
        default=0
    )

    ap.add_argument(
        "--keep-all-golden",
        action="store_true",
        help=(
            "Keep every per-layer .npy/.mem file. "
            "Default keeps only selected golden samples "
            "and summaries to reduce file count."
        )
    )

    ap.add_argument(
        "--golden-samples",
        default="0,1,2,10,25,50,75,99",
        help=(
            "Comma-separated test indices whose complete "
            "Golden tensors should be kept."
        )
    )

    args = ap.parse_args()

    output_root = Path(
        args.output
    )

    output_root.mkdir(
        parents=True,
        exist_ok=True
    )

    cache = np.load(
        args.cache
    )

    x_test = cache["x_test"]

    total_available = len(
        x_test
    )

    start = max(
        0,
        args.start
    )

    end = total_available

    if args.limit > 0:
        end = min(
            total_available,
            start + args.limit
        )

    indices = list(
        range(
            start,
            end
        )
    )

    requested_golden = set()

    for item in (
        args.golden_samples
        .split(",")
    ):
        item = item.strip()

        if item:
            requested_golden.add(
                int(item)
            )

    reference_script = Path(
        args.reference_script
    )

    if not reference_script.exists():
        raise RuntimeError(
            f"Reference script not found: "
            f"{reference_script}"
        )

    print("=" * 96)
    print("Adaptive Zone CNN V2 - Batch Bit-Accurate Validation")
    print("=" * 96)
    print("Reference script :", reference_script)
    print("Model            :", args.model)
    print("Cache            :", args.cache)
    print("x_test samples   :", total_available)
    print("Selected samples :", len(indices))
    print("Output           :", output_root)
    print("=" * 96)

    rows = []

    failed_samples = []

    for n, sample_index in enumerate(
        indices,
        start=1
    ):
        sample_dir = (
            output_root
            / f"sample_{sample_index:03d}"
        )

        sample_dir.mkdir(
            parents=True,
            exist_ok=True
        )

        cmd = [
            sys.executable,
            str(reference_script),
            "--model",
            args.model,
            "--cache",
            args.cache,
            "--sample-index",
            str(sample_index),
            "--output",
            str(sample_dir),
        ]

        proc = subprocess.run(
            cmd,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True
        )

        summary_path = (
            sample_dir
            / "bitaccurate_summary.json"
        )

        if (
            proc.returncode != 0
            or not summary_path.exists()
        ):
            row = {
                "sample_index":
                    sample_index,
                "status":
                    "ERROR",
                "total_mismatch_count":
                    -1,
                "failed_ops":
                    "",
                "final_mismatch_count":
                    -1,
                "final_max_abs_diff":
                    -1,
                "all_operator_tensors_exact":
                    False,
                "final_exact_match":
                    False,
            }

            rows.append(
                row
            )

            failed_samples.append(
                sample_index
            )

            (
                sample_dir
                / "console.log"
            ).write_text(
                proc.stdout,
                encoding="utf-8"
            )

            print(
                f"[{n:3d}/{len(indices):3d}] "
                f"sample={sample_index:3d} "
                f"ERROR"
            )

            continue

        summary = json.loads(
            summary_path.read_text(
                encoding="utf-8"
            )
        )

        final = summary[
            "final_output"
        ]

        all_exact = bool(
            summary[
                "all_operator_tensors_exact"
            ]
        )

        final_exact = bool(
            final[
                "exact_match"
            ]
        )

        status = (
            "PASS"
            if (
                all_exact
                and final_exact
            )
            else "FAIL"
        )

        row = {
            "sample_index":
                sample_index,

            "status":
                status,

            "total_mismatch_count":
                int(
                    summary[
                        "total_mismatch_count"
                    ]
                ),

            "failed_ops":
                ";".join(
                    str(v)
                    for v in summary[
                        "failed_ops"
                    ]
                ),

            "final_mismatch_count":
                int(
                    final[
                        "mismatch_count"
                    ]
                ),

            "final_max_abs_diff":
                int(
                    final[
                        "max_abs_diff"
                    ]
                ),

            "all_operator_tensors_exact":
                all_exact,

            "final_exact_match":
                final_exact,
        }

        rows.append(
            row
        )

        if status != "PASS":
            failed_samples.append(
                sample_index
            )

            (
                sample_dir
                / "console.log"
            ).write_text(
                proc.stdout,
                encoding="utf-8"
            )

        # Reduce disk usage:
        # keep complete tensor dump only for explicitly
        # selected golden samples or failed samples.
        keep_full = (
            args.keep_all_golden
            or sample_index
            in requested_golden
            or status != "PASS"
        )

        if not keep_full:
            for p in sample_dir.iterdir():
                if p.name in {
                    "bitaccurate_summary.json",
                    "layer_comparison.csv"
                }:
                    continue

                if p.is_file():
                    p.unlink()

        print(
            f"[{n:3d}/{len(indices):3d}] "
            f"sample={sample_index:3d} "
            f"{status:<4} "
            f"layer_mismatch="
            f"{row['total_mismatch_count']:<5} "
            f"final_mismatch="
            f"{row['final_mismatch_count']:<4}"
        )

    # --------------------------------------------------------
    # Batch CSV
    # --------------------------------------------------------

    csv_path = (
        output_root
        / "batch_bitaccurate_summary.csv"
    )

    fields = [
        "sample_index",
        "status",
        "total_mismatch_count",
        "failed_ops",
        "final_mismatch_count",
        "final_max_abs_diff",
        "all_operator_tensors_exact",
        "final_exact_match",
    ]

    with open(
        csv_path,
        "w",
        newline="",
        encoding="utf-8"
    ) as f:
        writer = csv.DictWriter(
            f,
            fieldnames=fields
        )

        writer.writeheader()
        writer.writerows(
            rows
        )

    passed = sum(
        1
        for r in rows
        if r["status"] == "PASS"
    )

    summary = {
        "samples_available":
            total_available,

        "samples_tested":
            len(rows),

        "samples_passed":
            passed,

        "samples_failed":
            len(rows) - passed,

        "failed_sample_indices":
            failed_samples,

        "all_samples_exact":
            bool(
                len(rows) > 0
                and passed == len(rows)
            ),

        "golden_samples_kept":
            sorted(
                i
                for i in requested_golden
                if i in indices
            ),
    }

    json_path = (
        output_root
        / "batch_bitaccurate_summary.json"
    )

    json_path.write_text(
        json.dumps(
            summary,
            indent=2
        ),
        encoding="utf-8"
    )

    print()
    print("=" * 96)
    print("BATCH RESULT")
    print("=" * 96)
    print(
        f"Samples tested : "
        f"{summary['samples_tested']}"
    )

    print(
        f"Samples passed : "
        f"{summary['samples_passed']}"
    )

    print(
        f"Samples failed : "
        f"{summary['samples_failed']}"
    )

    print(
        f"All exact      : "
        f"{summary['all_samples_exact']}"
    )

    if failed_samples:
        print(
            "Failed indices :",
            failed_samples
        )

    print()
    print(
        "Summary CSV  :",
        csv_path
    )

    print(
        "Summary JSON :",
        json_path
    )

    print("=" * 96)


if __name__ == "__main__":
    main()
