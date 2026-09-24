import argparse
from pathlib import Path

import numpy as np


def read_int8_mem(path):
    values = []

    with open(path, "r", encoding="utf-8") as f:
        for line in f:
            line = line.strip()

            if not line:
                continue

            v = int(line, 16)

            if v >= 128:
                v -= 256

            values.append(v)

    return np.asarray(
        values,
        dtype=np.int8
    )


def print_stats(name, x):
    x = np.asarray(x)

    print(
        f"{name:20s} "
        f"shape={str(x.shape):16s} "
        f"min={np.min(x):12.8f} "
        f"max={np.max(x):12.8f} "
        f"mean={np.mean(x):12.8f}"
    )


def main():

    parser = argparse.ArgumentParser()

    parser.add_argument(
        "--cache",
        default="model/zone_cnn_v1/zone_dataset_cache.npz"
    )

    parser.add_argument(
        "--op1-input",
        default=(
            "zone_cnn_v2_int8_final/"
            "fpga_model/op001/"
            "op001_input.mem"
        )
    )

    parser.add_argument(
        "--sample",
        type=int,
        default=0
    )

    args = parser.parse_args()

    # ========================================================================
    # Load dataset cache
    # ========================================================================

    cache_path = Path(args.cache)

    print("=" * 90)
    print("FPGA FEATURE QUANTIZATION INSPECTION")
    print("=" * 90)

    print("Cache:", cache_path)

    data = np.load(
        cache_path,
        allow_pickle=True
    )

    print("\nAvailable keys:")

    for key in data.files:
        arr = data[key]

        print(
            f"  {key:20s} "
            f"shape={arr.shape} "
            f"dtype={arr.dtype}"
        )

    # ========================================================================
    # Find X test array
    # ========================================================================

    candidate_keys = [
        "x_test",
        "X_test",
        "test_x",
        "x_val",
        "X_val",
        "features_test",
    ]

    x_key = None

    for key in candidate_keys:
        if key in data.files:
            x_key = key
            break

    if x_key is None:
        # Try finding any [N,8,24,3] tensor.

        for key in data.files:

            arr = data[key]

            if (
                arr.ndim == 4
                and arr.shape[1:] == (8, 24, 3)
            ):
                x_key = key
                break

    if x_key is None:
        raise RuntimeError(
            "Cannot find [N,8,24,3] feature tensor in cache."
        )

    print("\nUsing feature key:", x_key)

    x_all = np.asarray(
        data[x_key]
    )

    sample = args.sample

    x = np.asarray(
        x_all[sample],
        dtype=np.float64
    )

    print("\n" + "=" * 90)
    print("FLOAT FEATURE STATISTICS")
    print("=" * 90)

    print_stats(
        "all",
        x
    )

    print_stats(
        "channel 0 mean",
        x[:, :, 0]
    )

    print_stats(
        "channel 1 max",
        x[:, :, 1]
    )

    print_stats(
        "channel 2 variance",
        x[:, :, 2]
    )

    # ========================================================================
    # Load actual OP1 INT8 input
    # ========================================================================

    rtl_int8 = read_int8_mem(
        args.op1_input
    )

    if rtl_int8.size != 8 * 24 * 3:
        raise RuntimeError(
            f"Expected 576 OP1 input values, got {rtl_int8.size}"
        )

    rtl_int8 = rtl_int8.reshape(
        8,
        24,
        3
    )

    # ========================================================================
    # Candidate:
    #
    # float [0,1]
    #      ↓
    # UINT8 = round(x*255)
    #      ↓
    # INT8 = UINT8 - 128
    #
    # np.rint uses ties-to-even.
    #
    # Also test floor(x*255+0.5), because hardware policy may differ.
    # ========================================================================

    clipped = np.clip(
        x,
        0.0,
        1.0
    )

    q_even_u8 = np.clip(
        np.rint(
            clipped * 255.0
        ),
        0,
        255
    ).astype(np.int32)

    q_even_i8 = (
        q_even_u8
        -
        128
    ).astype(np.int32)

    q_half_up_u8 = np.clip(
        np.floor(
            clipped * 255.0
            +
            0.5
        ),
        0,
        255
    ).astype(np.int32)

    q_half_up_i8 = (
        q_half_up_u8
        -
        128
    ).astype(np.int32)

    rtl_i32 = rtl_int8.astype(
        np.int32
    )

    # ========================================================================
    # Compare
    # ========================================================================

    diff_even = (
        q_even_i8
        !=
        rtl_i32
    )

    diff_half_up = (
        q_half_up_i8
        !=
        rtl_i32
    )

    print("\n" + "=" * 90)
    print("QUANTIZATION COMPARISON")
    print("=" * 90)

    print(
        "round-to-even mismatches :",
        int(np.count_nonzero(diff_even)),
        "/ 576"
    )

    print(
        "round-half-up mismatches :",
        int(np.count_nonzero(diff_half_up)),
        "/ 576"
    )

    # ========================================================================
    # Per-channel
    # ========================================================================

    print("\nPer-channel mismatch:")

    for c, name in enumerate(
        [
            "Mean",
            "Max",
            "Variance",
        ]
    ):

        a = np.count_nonzero(
            diff_even[:, :, c]
        )

        b = np.count_nonzero(
            diff_half_up[:, :, c]
        )

        print(
            f"{name:10s} "
            f"even={a:4d}/192 "
            f"half_up={b:4d}/192"
        )

    # ========================================================================
    # Print first values
    # ========================================================================

    print("\n" + "=" * 90)
    print("FIRST 20 NHWC VALUES")
    print("=" * 90)

    flat_x = x.reshape(-1)

    flat_even = q_even_i8.reshape(-1)

    flat_half = q_half_up_i8.reshape(-1)

    flat_rtl = rtl_i32.reshape(-1)

    for i in range(
        min(
            20,
            flat_x.size
        )
    ):
        print(
            f"{i:3d}: "
            f"float={flat_x[i]:.10f} "
            f"even={flat_even[i]:4d} "
            f"half={flat_half[i]:4d} "
            f"rtl={flat_rtl[i]:4d}"
        )

    # ========================================================================
    # Find first mismatch
    # ========================================================================

    if np.any(diff_even):

        indices = np.argwhere(
            diff_even
        )

        print("\nFirst round-to-even mismatches:")

        for idx in indices[:20]:

            yy, xx, cc = idx

            print(
                f"[{yy},{xx},{cc}] "
                f"float={x[yy,xx,cc]:.12f} "
                f"candidate={q_even_i8[yy,xx,cc]} "
                f"actual={rtl_i32[yy,xx,cc]}"
            )

    # ========================================================================
    # Special feature analysis
    # ========================================================================

    print("\n" + "=" * 90)
    print("FEATURE INTERPRETATION")
    print("=" * 90)

    for c, name in enumerate(
        [
            "Mean",
            "Max",
            "Variance",
        ]
    ):

        channel = x[:, :, c]

        scaled = (
            channel
            *
            255.0
        )

        print(
            f"\n{name}"
        )

        print(
            "  float range      :",
            float(np.min(channel)),
            "~",
            float(np.max(channel))
        )

        print(
            "  feature * 255    :",
            float(np.min(scaled)),
            "~",
            float(np.max(scaled))
        )

        print(
            "  quantized INT8   :",
            int(np.min(rtl_i32[:, :, c])),
            "~",
            int(np.max(rtl_i32[:, :, c]))
        )

    print("\n" + "=" * 90)

    if (
        np.count_nonzero(diff_even)
        ==
        0
    ):
        print(
            "RESULT: float -> round(x*255) -> -128 "
            "matches OP1 input EXACTLY"
        )

    elif (
        np.count_nonzero(diff_half_up)
        ==
        0
    ):
        print(
            "RESULT: float -> floor(x*255+0.5) -> -128 "
            "matches OP1 input EXACTLY"
        )

    else:
        print(
            "RESULT: Neither simple candidate is exact."
        )

        print(
            "Need to inspect original feature generation / "
            "TFLite OP0 quantization in more detail."
        )

    print("=" * 90)


if __name__ == "__main__":
    main()