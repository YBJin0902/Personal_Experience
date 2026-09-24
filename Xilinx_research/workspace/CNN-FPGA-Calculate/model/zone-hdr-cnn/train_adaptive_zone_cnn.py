#!/usr/bin/env python3
# -*- coding: utf-8 -*-

import argparse
import json
from pathlib import Path

import numpy as np
import tensorflow as tf


def build_model(grid_h=8, grid_w=24, channels=8,
                baseline_mean_weight=0.70):
    inp = tf.keras.Input(
        shape=(grid_h, grid_w, 3),
        name="zone_features"
    )

    # --------------------------------------------------------
    # Fixed baseline:
    #   0.70 * MeanY + 0.30 * MaxY + 0 * Variance
    #
    # Implemented as a fixed 1x1 Conv so it is FPGA friendly.
    # --------------------------------------------------------
    baseline = tf.keras.layers.Conv2D(
        1,
        1,
        padding="same",
        use_bias=False,
        trainable=False,
        name="baseline_backlight"
    )(inp)

    # --------------------------------------------------------
    # Learnable correction network
    # --------------------------------------------------------
    x = tf.keras.layers.Conv2D(
        channels, 3, padding="same",
        use_bias=True,
        kernel_initializer="he_normal",
        name="conv1"
    )(inp)
    x = tf.keras.layers.ReLU(name="relu1")(x)

    skip = x

    x = tf.keras.layers.Conv2D(
        channels, 3, padding="same",
        use_bias=True,
        kernel_initializer="he_normal",
        name="res_conv1"
    )(x)
    x = tf.keras.layers.ReLU(name="res_relu1")(x)

    x = tf.keras.layers.Conv2D(
        channels, 3, padding="same",
        use_bias=True,
        kernel_initializer="he_normal",
        name="res_conv2"
    )(x)

    x = tf.keras.layers.Add(name="res_add")([skip, x])
    x = tf.keras.layers.ReLU(name="res_out_relu")(x)

    x = tf.keras.layers.Conv2D(
        4, 3, padding="same",
        use_bias=True,
        kernel_initializer="he_normal",
        name="conv_reduce"
    )(x)
    x = tf.keras.layers.ReLU(name="relu_reduce")(x)

    # Zero correction is safe now because baseline is non-zero.
    correction = tf.keras.layers.Conv2D(
        1, 1, padding="same",
        use_bias=True,
        kernel_initializer="zeros",
        bias_initializer="zeros",
        name="backlight_correction"
    )(x)

    merged = tf.keras.layers.Add(
        name="baseline_plus_correction"
    )([baseline, correction])

    # Hardware-friendly saturation to 0..1.
    out = tf.keras.layers.ReLU(
        max_value=1.0,
        name="backlight_output"
    )(merged)

    model = tf.keras.Model(
        inp, out,
        name="tiny_zone_cnn_v2"
    )

    # Set fixed 1x1 baseline weights:
    # TensorFlow Conv2D kernel shape = [1, 1, in_ch, out_ch]
    w = np.zeros((1, 1, 3, 1), dtype=np.float32)
    w[0, 0, 0, 0] = baseline_mean_weight
    w[0, 0, 1, 0] = 1.0 - baseline_mean_weight
    w[0, 0, 2, 0] = 0.0

    model.get_layer(
        "baseline_backlight"
    ).set_weights([w])

    return model


def main():
    ap = argparse.ArgumentParser()

    ap.add_argument(
        "--cache",
        default="model/zone_cnn_v1/zone_dataset_cache.npz"
    )
    ap.add_argument(
        "--output",
        default="model/zone_cnn_v2"
    )
    ap.add_argument(
        "--channels",
        type=int,
        default=8
    )
    ap.add_argument(
        "--baseline-mean-weight",
        type=float,
        default=0.70
    )
    ap.add_argument(
        "--batch-size",
        type=int,
        default=32
    )
    ap.add_argument(
        "--epochs",
        type=int,
        default=150
    )
    ap.add_argument(
        "--learning-rate",
        type=float,
        default=1e-3
    )
    ap.add_argument(
        "--seed",
        type=int,
        default=42
    )

    args = ap.parse_args()

    np.random.seed(args.seed)
    tf.random.set_seed(args.seed)

    cache_path = Path(args.cache)
    output_dir = Path(args.output)
    output_dir.mkdir(parents=True, exist_ok=True)

    data = np.load(cache_path)

    x_train = data["x_train"].astype(np.float32)
    y_train = data["y_train"].astype(np.float32)
    x_val = data["x_val"].astype(np.float32)
    y_val = data["y_val"].astype(np.float32)
    x_test = data["x_test"].astype(np.float32)
    y_test = data["y_test"].astype(np.float32)

    print("=" * 72)
    print("Adaptive Zone CNN V2")
    print("=" * 72)
    print("Cache   :", cache_path)
    print("Train X :", x_train.shape)
    print("Train Y :", y_train.shape)
    print("Val X   :", x_val.shape)
    print("Test X  :", x_test.shape)
    print("=" * 72)

    model = build_model(
        grid_h=x_train.shape[1],
        grid_w=x_train.shape[2],
        channels=args.channels,
        baseline_mean_weight=args.baseline_mean_weight
    )

    model.compile(
        optimizer=tf.keras.optimizers.Adam(
            learning_rate=args.learning_rate,
            clipnorm=1.0
        ),
        loss=tf.keras.losses.MeanAbsoluteError(),
        metrics=[
            tf.keras.metrics.MeanAbsoluteError(
                name="mae"
            ),
            tf.keras.metrics.MeanSquaredError(
                name="mse"
            )
        ]
    )

    model.summary()

    # Check initial model before training.
    init_pred = model(
        x_test[:1],
        training=False
    ).numpy()

    print()
    print("Initial prediction check")
    print("-" * 72)
    print("min :", float(init_pred.min()))
    print("max :", float(init_pred.max()))
    print("mean:", float(init_pred.mean()))
    print(
        "all zero:",
        bool(np.all(init_pred == 0))
    )
    print("-" * 72)

    callbacks = [
        tf.keras.callbacks.ModelCheckpoint(
            str(
                output_dir /
                "zone_cnn_best.h5"
            ),
            monitor="val_loss",
            save_best_only=True,
            verbose=1
        ),
        tf.keras.callbacks.ReduceLROnPlateau(
            monitor="val_loss",
            factor=0.5,
            patience=8,
            min_lr=1e-6,
            verbose=1
        ),
        tf.keras.callbacks.EarlyStopping(
            monitor="val_loss",
            patience=20,
            restore_best_weights=True,
            verbose=1
        ),
        tf.keras.callbacks.CSVLogger(
            str(
                output_dir /
                "training_history.csv"
            )
        )
    ]

    model.fit(
        x_train,
        y_train,
        validation_data=(
            x_val,
            y_val
        ),
        batch_size=args.batch_size,
        epochs=args.epochs,
        shuffle=True,
        callbacks=callbacks,
        verbose=1
    )

    model.save(
        str(
            output_dir /
            "zone_cnn_final.h5"
        )
    )

    best = tf.keras.models.load_model(
        str(
            output_dir /
            "zone_cnn_best.h5"
        ),
        compile=False
    )

    pred = np.clip(
        best.predict(
            x_test,
            batch_size=args.batch_size,
            verbose=1
        ),
        0.0,
        1.0
    )

    err = pred - y_test

    summary = {
        "parameters": int(
            best.count_params()
        ),
        "test_mae": float(
            np.mean(
                np.abs(err)
            )
        ),
        "test_rmse": float(
            np.sqrt(
                np.mean(
                    err * err
                )
            )
        ),
        "test_max_abs_error": float(
            np.max(
                np.abs(err)
            )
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
        "all_zero": bool(
            np.all(pred == 0)
        )
    }

    (
        output_dir /
        "test_summary.json"
    ).write_text(
        json.dumps(
            summary,
            indent=2
        ),
        encoding="utf-8"
    )

    print()
    print("=" * 72)
    print("TEST RESULT")
    print("=" * 72)
    print(
        json.dumps(
            summary,
            indent=2
        )
    )
    print("=" * 72)


if __name__ == "__main__":
    main()