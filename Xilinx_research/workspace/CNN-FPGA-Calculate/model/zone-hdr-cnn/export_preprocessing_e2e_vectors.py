#!/usr/bin/env python3
# -*- coding: utf-8 -*-

from pathlib import Path

import numpy as np


W = 47
H = 15

GRID_W = 24
GRID_H = 8


def round_div_half_up(num, den):

    return (
        num + den // 2
    ) // den


def rgb_to_y(r, g, b):

    return (
        77 * r
        +
        150 * g
        +
        29 * b
        +
        128
    ) >> 8


def main():

    out_dir = Path(
        "zone_cnn_v2_int8_final/"
        "fpga_model/"
        "preprocess_e2e_vectors/"
        "47x15"
    )

    out_dir.mkdir(
        parents=True,
        exist_ok=True
    )


    # ========================================================================
    # Build deterministic RGB pattern
    #
    # Use different equations for R/G/B so RGB->Y is really exercised.
    # ========================================================================

    image = np.zeros(
        (
            H,
            W,
            3
        ),
        dtype=np.uint8
    )

    for y in range(H):

        for x in range(W):

            r = (
                13 * x
                +
                7 * y
                +
                3
            ) & 0xFF

            g = (
                5 * x
                +
                17 * y
                +
                11
            ) & 0xFF

            b = (
                19 * x
                +
                3 * y
                +
                23
            ) & 0xFF

            image[
                y,
                x
            ] = [
                r,
                g,
                b
            ]


    # ========================================================================
    # Write RGB888 raster
    #//
    #// Format:
    #//
    #// RRGGBB
    #// ========================================================================

    with open(
        out_dir /
        "rgb888.mem",
        "w",
        encoding="utf-8"
    ) as f:

        for y in range(H):

            for x in range(W):

                r, g, b = [
                    int(v)
                    for v in image[y, x]
                ]

                word = (
                    (r << 16)
                    |
                    (g << 8)
                    |
                    b
                )

                f.write(
                    f"{word:06x}\n"
                )


    # ========================================================================
    # RGB -> Y
    # ========================================================================

    y_image = np.zeros(
        (
            H,
            W
        ),
        dtype=np.uint8
    )

    for y in range(H):

        for x in range(W):

            r, g, b = [
                int(v)
                for v in image[y, x]
            ]

            y_image[y, x] = (
                rgb_to_y(
                    r,
                    g,
                    b
                )
            )


    # ========================================================================
    # Generate FPGA feature Golden
    # ========================================================================

    features = []

    for zy in range(GRID_H):

        y0 = (
            zy * H
        ) // GRID_H

        y1 = (
            (zy + 1) * H
        ) // GRID_H

        for zx in range(GRID_W):

            x0 = (
                zx * W
            ) // GRID_W

            x1 = (
                (zx + 1) * W
            ) // GRID_W

            zone = (
                y_image[
                    y0:y1,
                    x0:x1
                ]
                .astype(
                    np.uint64
                )
                .reshape(-1)
            )

            n = int(
                zone.size
            )

            s1 = int(
                np.sum(
                    zone,
                    dtype=np.uint64
                )
            )

            s2 = int(
                np.sum(
                    zone * zone,
                    dtype=np.uint64
                )
            )

            max_y = int(
                np.max(
                    zone
                )
            )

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

            features.extend(
                [
                    mean_u8 - 128,
                    max_y - 128,
                    var_u8 - 128,
                ]
            )


    assert len(features) == 576


    # ========================================================================
    # Write feature Golden
    # ========================================================================

    with open(
        out_dir /
        "fpga_feature_int8.mem",
        "w",
        encoding="utf-8"
    ) as f:

        for value in features:

            f.write(
                f"{value & 0xFF:02x}\n"
            )


    print(
        "=" * 72
    )

    print(
        "PREPROCESSING E2E RTL VECTORS"
    )

    print(
        "=" * 72
    )

    print(
        "Resolution :",
        f"{W} x {H}"
    )

    print(
        "Pixels     :",
        W * H
    )

    print(
        "Features   :",
        len(features)
    )

    print(
        "RGB MEM    :",
        out_dir /
        "rgb888.mem"
    )

    print(
        "Golden MEM :",
        out_dir /
        "fpga_feature_int8.mem"
    )

    print(
        "=" * 72
    )


if __name__ == "__main__":
    main()