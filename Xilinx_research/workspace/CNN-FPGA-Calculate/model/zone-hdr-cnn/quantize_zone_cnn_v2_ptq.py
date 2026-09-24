#!/usr/bin/env python3
# -*- coding: utf-8 -*-

import argparse
import csv
import json
from pathlib import Path

import numpy as np
import tensorflow as tf


def representative_dataset(x_train, samples):
    count = min(samples, len(x_train))

    for i in range(count):
        yield [x_train[i:i+1].astype(np.float32)]


def quantize_model(model, x_train, samples):
    converter = tf.lite.TFLiteConverter.from_keras_model(model)

    converter.optimizations = [
        tf.lite.Optimize.DEFAULT
    ]

    converter.representative_dataset = (
        lambda: representative_dataset(
            x_train,
            samples
        )
    )

    converter.target_spec.supported_ops = [
        tf.lite.OpsSet.TFLITE_BUILTINS_INT8
    ]

    # Keep external interface easy for FPGA/software:
    # uint8 input / uint8 output
    converter.inference_input_type = tf.uint8
    converter.inference_output_type = tf.uint8

    return converter.convert()


def quantize_input(x, detail):
    scale, zero = detail["quantization"]

    if scale == 0:
        raise RuntimeError(
            "Input tensor scale is zero."
        )

    q = np.round(
        x / scale + zero
    )

    return np.clip(
        q,
        0,
        255
    ).astype(np.uint8)


def dequantize_output(q, detail):
    scale, zero = detail["quantization"]

    if scale == 0:
        raise RuntimeError(
            "Output tensor scale is zero."
        )

    return (
        q.astype(np.float32) - zero
    ) * scale


def evaluate_fp32(model, x_test, y_test, batch):
    pred = model.predict(
        x_test,
        batch_size=batch,
        verbose=1
    )

    pred = np.clip(
        pred,
        0.0,
        1.0
    )

    err = pred - y_test

    return pred, {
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
        )
    }


def evaluate_tflite(
    tflite_path,
    x_test,
    y_test
):
    interpreter = tf.lite.Interpreter(
        model_path=str(tflite_path)
    )

    interpreter.allocate_tensors()

    input_detail = (
        interpreter.get_input_details()[0]
    )

    output_detail = (
        interpreter.get_output_details()[0]
    )

    predictions = []

    for i in range(len(x_test)):
        q_input = quantize_input(
            x_test[i:i+1],
            input_detail
        )

        interpreter.set_tensor(
            input_detail["index"],
            q_input
        )

        interpreter.invoke()

        q_output = interpreter.get_tensor(
            output_detail["index"]
        )

        output = dequantize_output(
            q_output,
            output_detail
        )

        predictions.append(
            output[0]
        )

    pred = np.asarray(
        predictions,
        dtype=np.float32
    )

    pred = np.clip(
        pred,
        0.0,
        1.0
    )

    err = pred - y_test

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
        )
    }

    return (
        pred,
        metrics,
        interpreter,
        input_detail,
        output_detail
    )


def export_tensor_quantization(
    interpreter,
    csv_path,
    json_path
):
    rows = []

    for tensor in (
        interpreter.get_tensor_details()
    ):
        qp = (
            tensor[
                "quantization_parameters"
            ]
        )

        scales = (
            qp["scales"].tolist()
            if qp["scales"].size
            else []
        )

        zero_points = (
            qp["zero_points"].tolist()
            if qp["zero_points"].size
            else []
        )

        row = {
            "index": int(
                tensor["index"]
            ),
            "name": tensor["name"],
            "shape": list(
                map(
                    int,
                    tensor["shape"]
                )
            ),
            "dtype": str(
                tensor["dtype"]
            ),
            "scale_count": len(scales),
            "scales": scales,
            "zero_points": zero_points,
            "quantized_dimension": int(
                qp["quantized_dimension"]
            )
        }

        rows.append(row)

    json_path.write_text(
        json.dumps(
            rows,
            indent=2
        ),
        encoding="utf-8"
    )

    with open(
        csv_path,
        "w",
        newline="",
        encoding="utf-8"
    ) as f:
        writer = csv.writer(f)

        writer.writerow([
            "index",
            "name",
            "shape",
            "dtype",
            "scale_count",
            "scales",
            "zero_points",
            "quantized_dimension"
        ])

        for row in rows:
            writer.writerow([
                row["index"],
                row["name"],
                "x".join(
                    map(
                        str,
                        row["shape"]
                    )
                ),
                row["dtype"],
                row["scale_count"],
                ";".join(
                    map(
                        str,
                        row["scales"]
                    )
                ),
                ";".join(
                    map(
                        str,
                        row["zero_points"]
                    )
                ),
                row[
                    "quantized_dimension"
                ]
            ])


def save_per_image_metrics(
    path,
    fp32_pred,
    int8_pred,
    y_test
):
    with open(
        path,
        "w",
        newline="",
        encoding="utf-8"
    ) as f:
        writer = csv.writer(f)

        writer.writerow([
            "index",
            "fp32_mae",
            "fp32_rmse",
            "fp32_max_abs_error",
            "int8_mae",
            "int8_rmse",
            "int8_max_abs_error",
            "int8_vs_fp32_mae",
            "int8_vs_fp32_rmse",
            "int8_vs_fp32_max_abs_error"
        ])

        for i in range(
            len(y_test)
        ):
            e_fp = (
                fp32_pred[i]
                - y_test[i]
            )

            e_q = (
                int8_pred[i]
                - y_test[i]
            )

            e_diff = (
                int8_pred[i]
                - fp32_pred[i]
            )

            writer.writerow([
                i,
                float(
                    np.mean(
                        np.abs(e_fp)
                    )
                ),
                float(
                    np.sqrt(
                        np.mean(
                            e_fp * e_fp
                        )
                    )
                ),
                float(
                    np.max(
                        np.abs(e_fp)
                    )
                ),
                float(
                    np.mean(
                        np.abs(e_q)
                    )
                ),
                float(
                    np.sqrt(
                        np.mean(
                            e_q * e_q
                        )
                    )
                ),
                float(
                    np.max(
                        np.abs(e_q)
                    )
                ),
                float(
                    np.mean(
                        np.abs(e_diff)
                    )
                ),
                float(
                    np.sqrt(
                        np.mean(
                            e_diff * e_diff
                        )
                    )
                ),
                float(
                    np.max(
                        np.abs(e_diff)
                    )
                )
            ])


def main():
    ap = argparse.ArgumentParser()

    ap.add_argument(
        "--model",
        default=(
            "model/zone_cnn_v2/"
            "zone_cnn_best.h5"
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
            "model/"
            "zone_cnn_v2_int8_ptq"
        )
    )

    ap.add_argument(
        "--calibration-samples",
        type=int,
        default=400
    )

    ap.add_argument(
        "--batch-size",
        type=int,
        default=32
    )

    args = ap.parse_args()

    output_dir = Path(
        args.output
    )

    output_dir.mkdir(
        parents=True,
        exist_ok=True
    )

    # --------------------------------------------------------
    # Load cache
    # --------------------------------------------------------

    data = np.load(
        args.cache
    )

    x_train = (
        data["x_train"]
        .astype(np.float32)
    )

    x_test = (
        data["x_test"]
        .astype(np.float32)
    )

    y_test = (
        data["y_test"]
        .astype(np.float32)
    )

    # --------------------------------------------------------
    # FP32 model
    # --------------------------------------------------------

    model = (
        tf.keras.models.load_model(
            args.model,
            compile=False
        )
    )

    print("=" * 80)
    print("Zone CNN V2 INT8 PTQ")
    print("=" * 80)
    print("Model       :", args.model)
    print("Model input :", model.input_shape)
    print("Model output:", model.output_shape)
    print("Parameters  :", model.count_params())
    print("Train cache :", x_train.shape)
    print("Test cache  :", x_test.shape)
    print("=" * 80)

    fp32_pred, fp32_metrics = (
        evaluate_fp32(
            model,
            x_test,
            y_test,
            args.batch_size
        )
    )

    # --------------------------------------------------------
    # Quantization
    # --------------------------------------------------------

    print()
    print("Converting to Full INT8...")

    tflite_data = quantize_model(
        model,
        x_train,
        args.calibration_samples
    )

    tflite_path = (
        output_dir /
        "zone_cnn_v2_int8.tflite"
    )

    tflite_path.write_bytes(
        tflite_data
    )

    # --------------------------------------------------------
    # INT8 evaluation
    # --------------------------------------------------------

    (
        int8_pred,
        int8_metrics,
        interpreter,
        input_detail,
        output_detail
    ) = evaluate_tflite(
        tflite_path,
        x_test,
        y_test
    )

    # --------------------------------------------------------
    # INT8 vs FP32
    # --------------------------------------------------------

    diff = (
        int8_pred
        - fp32_pred
    )

    int8_vs_fp32 = {
        "mae": float(
            np.mean(
                np.abs(diff)
            )
        ),
        "rmse": float(
            np.sqrt(
                np.mean(
                    diff * diff
                )
            )
        ),
        "max_abs_error": float(
            np.max(
                np.abs(diff)
            )
        )
    }

    # --------------------------------------------------------
    # Quantization metadata
    # --------------------------------------------------------

    export_tensor_quantization(
        interpreter,
        output_dir /
        "tensor_quantization.csv",
        output_dir /
        "tensor_quantization.json"
    )

    save_per_image_metrics(
        output_dir /
        "ptq_metrics.csv",
        fp32_pred,
        int8_pred,
        y_test
    )

    # --------------------------------------------------------
    # Save output tensors
    # --------------------------------------------------------

    np.save(
        output_dir /
        "fp32_test_output.npy",
        fp32_pred
    )

    np.save(
        output_dir /
        "int8_test_output.npy",
        int8_pred
    )

    # --------------------------------------------------------
    # Summary
    # --------------------------------------------------------

    summary = {
        "model": args.model,
        "cache": args.cache,
        "calibration_samples": int(
            min(
                args.calibration_samples,
                len(x_train)
            )
        ),
        "model_input_shape": list(
            model.input_shape[1:]
        ),
        "model_output_shape": list(
            model.output_shape[1:]
        ),
        "parameters": int(
            model.count_params()
        ),
        "tflite_size_bytes": int(
            tflite_path.stat().st_size
        ),
        "input_quantization": {
            "dtype": str(
                input_detail["dtype"]
            ),
            "scale": float(
                input_detail[
                    "quantization"
                ][0]
            ),
            "zero_point": int(
                input_detail[
                    "quantization"
                ][1]
            )
        },
        "output_quantization": {
            "dtype": str(
                output_detail["dtype"]
            ),
            "scale": float(
                output_detail[
                    "quantization"
                ][0]
            ),
            "zero_point": int(
                output_detail[
                    "quantization"
                ][1]
            )
        },
        "fp32_vs_gt": fp32_metrics,
        "int8_vs_gt": int8_metrics,
        "int8_vs_fp32": int8_vs_fp32,
        "mae_increase_percent": float(
            (
                int8_metrics["mae"]
                / fp32_metrics["mae"]
                - 1.0
            )
            * 100.0
        ),
        "rmse_increase_percent": float(
            (
                int8_metrics["rmse"]
                / fp32_metrics["rmse"]
                - 1.0
            )
            * 100.0
        )
    }

    (
        output_dir /
        "ptq_summary.json"
    ).write_text(
        json.dumps(
            summary,
            indent=2
        ),
        encoding="utf-8"
    )

    print()
    print("=" * 80)
    print("RESULT")
    print("=" * 80)

    print("FP32 vs GT")
    print(
        json.dumps(
            fp32_metrics,
            indent=2
        )
    )

    print()
    print("INT8 vs GT")
    print(
        json.dumps(
            int8_metrics,
            indent=2
        )
    )

    print()
    print("INT8 vs FP32")
    print(
        json.dumps(
            int8_vs_fp32,
            indent=2
        )
    )

    print()
    print(
        "MAE increase  : "
        f"{summary['mae_increase_percent']:.4f}%"
    )

    print(
        "RMSE increase : "
        f"{summary['rmse_increase_percent']:.4f}%"
    )

    print()
    print(
        "Input quant   :",
        summary[
            "input_quantization"
        ]
    )

    print(
        "Output quant  :",
        summary[
            "output_quantization"
        ]
    )

    print()
    print(
        "TFLite:",
        tflite_path
    )

    print(
        "Summary:",
        output_dir /
        "ptq_summary.json"
    )

    print("=" * 80)


if __name__ == "__main__":
    main()
