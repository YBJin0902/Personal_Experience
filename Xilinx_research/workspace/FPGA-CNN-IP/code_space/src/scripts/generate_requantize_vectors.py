#!/usr/bin/env python3
# -*- coding: utf-8 -*-

import argparse
import random
from pathlib import Path


INT32_MIN = -(1 << 31)
INT32_MAX = (1 << 31) - 1


# ============================================================
# Basic integer helpers
# ============================================================

def clamp_int32(x):
    return max(
        INT32_MIN,
        min(
            INT32_MAX,
            int(x)
        )
    )


def saturating_rounding_doubling_high_mul(a, b):
    """
    Match TFLite / gemmlowp reference implementation.

    int32 a
    int32 b

    result:
        int32
    """

    a = int(a)
    b = int(b)

    # Special saturation case:
    #
    # INT32_MIN * INT32_MIN
    #
    if (
        a == INT32_MIN
        and b == INT32_MIN
    ):
        return INT32_MAX

    ab = a * b

    if ab >= 0:
        nudge = 1 << 30
    else:
        nudge = 1 - (1 << 30)

    value = ab + nudge

    # --------------------------------------------------------
    # IMPORTANT:
    #
    # C++ signed division truncates toward zero.
    #
    # Python // would round toward -infinity for negative
    # numbers, therefore do not use:
    #
    # value // (1 << 31)
    # --------------------------------------------------------

    denominator = 1 << 31

    if value >= 0:
        result = value // denominator
    else:
        result = -(
            (-value)
            // denominator
        )

    return clamp_int32(
        result
    )


def rounding_divide_by_pot(x, exponent):
    """
    Match gemmlowp / TFLite RoundingDivideByPOT().
    """

    x = int(x)
    exponent = int(exponent)

    if exponent == 0:
        return x

    mask = (
        (1 << exponent)
        - 1
    )

    remainder = (
        x
        & mask
    )

    threshold = (
        mask >> 1
    )

    if x < 0:
        threshold += 1

    return (
        x >> exponent
    ) + (
        1
        if remainder > threshold
        else 0
    )


def multiply_by_quantized_multiplier(
    x,
    multiplier,
    shift
):
    """
    TFLite BUILTIN_REF double-rounding path.
    """

    x = int(x)
    multiplier = int(multiplier)
    shift = int(shift)

    if shift > 0:
        left_shift = shift
        right_shift = 0
    else:
        left_shift = 0
        right_shift = -shift

    # --------------------------------------------------------
    # TFLite int32 shifted input
    # --------------------------------------------------------

    shifted = (
        x
        * (1 << left_shift)
    )

    # ============================================================
    # TFLite double-rounding path expects the shifted int32 input
    # to remain within a valid int32 operating range.
    #
    # Do NOT artificially saturate here.
    # ============================================================
    
    if not (
        INT32_MIN
        <= shifted
        <= INT32_MAX
    ):
        raise OverflowError(
            f"Invalid test vector: "
            f"x={x}, shift={shift}, "
            f"shifted={shifted}"
        )

    high_mul = (
        saturating_rounding_doubling_high_mul(
            shifted,
            multiplier
        )
    )

    result = rounding_divide_by_pot(
        high_mul,
        right_shift
    )

    return clamp_int32(
        result
    )


def requantize_reference(
    accumulator,
    multiplier,
    shift,
    output_zero_point,
    activation_min,
    activation_max
):
    value = (
        multiply_by_quantized_multiplier(
            accumulator,
            multiplier,
            shift
        )
    )

    value += int(
        output_zero_point
    )

    value = max(
        int(activation_min),
        min(
            int(activation_max),
            value
        )
    )

    return int(value)


# ============================================================
# Two's complement packing
# ============================================================

def to_unsigned(value, bits):
    """
    Convert signed integer to N-bit two's complement.
    """

    mask = (
        1 << bits
    ) - 1

    return int(value) & mask


def pack_vector(
    accumulator,
    multiplier,
    shift,
    zero_point,
    activation_min,
    activation_max,
    expected
):
    """
    176-bit vector layout:

    [175:144] accumulator        32
    [143:112] multiplier         32
    [111:104] shift               8
    [103:72]  zero_point         32
    [71:40]   activation_min     32
    [39:8]    activation_max     32
    [7:0]     expected            8
    """

    value = 0

    value |= (
        to_unsigned(
            accumulator,
            32
        )
        << 144
    )

    value |= (
        to_unsigned(
            multiplier,
            32
        )
        << 112
    )

    value |= (
        to_unsigned(
            shift,
            8
        )
        << 104
    )

    value |= (
        to_unsigned(
            zero_point,
            32
        )
        << 72
    )

    value |= (
        to_unsigned(
            activation_min,
            32
        )
        << 40
    )

    value |= (
        to_unsigned(
            activation_max,
            32
        )
        << 8
    )

    value |= to_unsigned(
        expected,
        8
    )

    # 176 bits = 44 hex digits
    return f"{value:044X}"


# ============================================================
# Directed edge cases
# ============================================================

def build_directed_cases():
    cases = []

    # --------------------------------------------------------
    # Previous OP4 rounding boundary cases.
    # BUILTIN_REF values.
    # --------------------------------------------------------

    cases.append(
        (
            -14905,
            1383101681,
            -8,
            7,
            -128,
            127
        )
    )

    cases.append(
        (
            -4158,
            1123915951,
            -8,
            7,
            -128,
            127
        )
    )

    cases.append(
        (
            -12111,
            2133491414,
            -9,
            7,
            -128,
            127
        )
    )

    cases.append(
        (
            -18465,
            1577955529,
            -9,
            7,
            -128,
            127
        )
    )

    # --------------------------------------------------------
    # Zero
    # --------------------------------------------------------

    cases.append(
        (
            0,
            1073741824,
            0,
            0,
            -128,
            127
        )
    )

    # --------------------------------------------------------
    # Positive / negative
    # --------------------------------------------------------

    cases.append(
        (
            100,
            1073741824,
            0,
            0,
            -128,
            127
        )
    )

    cases.append(
        (
            -100,
            1073741824,
            0,
            0,
            -128,
            127
        )
    )

    # --------------------------------------------------------
    # Saturation
    # --------------------------------------------------------

    cases.append(
        (
            100000,
            2147483647,
            0,
            0,
            -128,
            127
        )
    )

    cases.append(
        (
            -100000,
            2147483647,
            0,
            0,
            -128,
            127
        )
    )

    # --------------------------------------------------------
    # accumulator boundaries
    # --------------------------------------------------------

    cases.append(
        (
            INT32_MAX,
            1073741824,
            -8,
            0,
            -128,
            127
        )
    )

    cases.append(
        (
            INT32_MIN,
            1073741824,
            -8,
            0,
            -128,
            127
        )
    )

    # --------------------------------------------------------
    # Very small accumulator
    # --------------------------------------------------------

    for acc in range(
        -10,
        11
    ):
        cases.append(
            (
                acc,
                1073741824,
                -1,
                0,
                -128,
                127
            )
        )

    return cases


# ============================================================
# Random case generator
# ============================================================

def random_case(rng):
    # --------------------------------------------------------
    # Accumulator
    #
    # Most real CNN accumulators are much smaller than the
    # entire int32 range, so use mixed distributions.
    # --------------------------------------------------------

    mode = rng.randrange(5)

    if mode == 0:
        accumulator = rng.randint(
            -50000,
            50000
        )

    elif mode == 1:
        accumulator = rng.randint(
            -500000,
            500000
        )

    elif mode == 2:
        accumulator = rng.randint(
            -5000000,
            5000000
        )

    elif mode == 3:
        accumulator = rng.randint(
            -100,
            100
        )

    else:
        accumulator = rng.randint(
            INT32_MIN,
            INT32_MAX
        )

    # --------------------------------------------------------
    # Q31 multiplier
    #
    # Quantized CNN multiplier is normally positive.
    # --------------------------------------------------------

    multiplier = rng.randint(
        1 << 20,
        INT32_MAX
    )

    # ============================================================
    # Shift
    #
    # Phase 3.4A:
    # Test the actual quantization domain used by the frozen CNN.
    #
    # Current model uses right-shift requantization.
    # ============================================================
    
    shift = rng.randint(
        -15,
        0
    )

    # --------------------------------------------------------
    # Output zero point
    # --------------------------------------------------------

    zero_point = rng.randint(
        -128,
        127
    )

    # --------------------------------------------------------
    # Activation range
    #
    # Either:
    #
    # full INT8
    #
    # or ReLU-like clamp.
    # --------------------------------------------------------

    activation_mode = rng.randrange(3)

    if activation_mode == 0:
        activation_min = -128
        activation_max = 127

    elif activation_mode == 1:
        activation_min = max(
            -128,
            zero_point
        )

        activation_max = 127

    else:
        activation_min = rng.randint(
            -128,
            0
        )

        activation_max = rng.randint(
            max(
                activation_min,
                0
            ),
            127
        )

    return (
        accumulator,
        multiplier,
        shift,
        zero_point,
        activation_min,
        activation_max
    )


# ============================================================
# Main
# ============================================================

def main():
    parser = argparse.ArgumentParser()

    parser.add_argument(
        "--count",
        type=int,
        default=5000
    )

    parser.add_argument(
        "--seed",
        type=int,
        default=42
    )

    parser.add_argument(
        "--output",
        default=(
            "../sim/golden/"
            "requantize_vectors.mem"
        )
    )

    args = parser.parse_args()

    rng = random.Random(
        args.seed
    )

    directed = build_directed_cases()

    cases = list(
        directed
    )

    while len(cases) < args.count:

        cases.append(
            random_case(
                rng
            )
        )

    cases = cases[
        :args.count
    ]

    output_path = Path(
        args.output
    )

    output_path.parent.mkdir(
        parents=True,
        exist_ok=True
    )

    fail_range = 0

    with output_path.open(
        "w",
        encoding="ascii"
    ) as f:

        for case in cases:

            (
                accumulator,
                multiplier,
                shift,
                zero_point,
                activation_min,
                activation_max
            ) = case

            expected = (
                requantize_reference(
                    accumulator,
                    multiplier,
                    shift,
                    zero_point,
                    activation_min,
                    activation_max
                )
            )

            if not (
                -128
                <= expected
                <= 127
            ):
                fail_range += 1

            packed = pack_vector(
                accumulator,
                multiplier,
                shift,
                zero_point,
                activation_min,
                activation_max,
                expected
            )

            f.write(
                packed
                + "\n"
            )

    print(
        "=" * 80
    )

    print(
        "REQUANTIZE GOLDEN VECTOR GENERATOR"
    )

    print(
        "=" * 80
    )

    print(
        "Seed           :",
        args.seed
    )

    print(
        "Vector count   :",
        len(cases)
    )

    print(
        "Directed cases :",
        len(directed)
    )

    print(
        "Random cases   :",
        len(cases)
        - len(directed)
    )

    print(
        "Range errors   :",
        fail_range
    )

    print(
        "Output         :",
        output_path
    )

    print(
        "=" * 80
    )


if __name__ == "__main__":
    main()