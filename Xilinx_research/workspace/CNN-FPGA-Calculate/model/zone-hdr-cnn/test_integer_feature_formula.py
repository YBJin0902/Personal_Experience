import numpy as np


def round_div_positive(num, den):
    """
    Positive integer round-to-nearest,
    half-up candidate.

    num >= 0
    den > 0
    """
    return (num + den // 2) // den


def round_div_ties_to_even(num, den):
    """
    Exact positive integer round-to-nearest, ties-to-even.

    num >= 0
    den > 0
    """

    quotient = num // den
    remainder = num % den

    twice_remainder = remainder * 2

    if twice_remainder < den:
        return quotient

    if twice_remainder > den:
        return quotient + 1

    # Exact tie: x.5
    #
    # Return the even integer.
    if quotient & 1:
        return quotient + 1
    else:
        return quotient

def fpga_zone_feature_half_up(y_values):

    y = np.asarray(
        y_values,
        dtype=np.uint64
    )

    n = int(y.size)

    if n == 0:
        return 0, 0, 0

    s1 = int(
        np.sum(
            y,
            dtype=np.uint64
        )
    )

    s2 = int(
        np.sum(
            y * y,
            dtype=np.uint64
        )
    )

    max_y = int(
        np.max(y)
    )

    mean_u8 = round_div_positive(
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

    var_u8 = round_div_positive(
        var_num,
        var_den
    )

    return (
        int(np.clip(mean_u8, 0, 255)),
        int(np.clip(max_y, 0, 255)),
        int(np.clip(var_u8, 0, 255)),
    )


def fpga_zone_feature_even(y_values):

    y = np.asarray(
        y_values,
        dtype=np.uint64
    )

    n = int(y.size)

    if n == 0:
        return 0, 0, 0

    s1 = int(
        np.sum(
            y,
            dtype=np.uint64
        )
    )

    s2 = int(
        np.sum(
            y * y,
            dtype=np.uint64
        )
    )

    max_y = int(
        np.max(y)
    )

    mean_u8 = round_div_ties_to_even(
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

    var_u8 = round_div_ties_to_even(
        var_num,
        var_den
    )

    return (
        int(np.clip(mean_u8, 0, 255)),
        int(np.clip(max_y, 0, 255)),
        int(np.clip(var_u8, 0, 255)),
    )


def reference_float64(y_values):

    y = np.asarray(
        y_values,
        dtype=np.float64
    )

    if y.size == 0:
        return 0, 0, 0

    yn = y / 255.0

    feature = np.asarray(
        [
            np.mean(yn),
            np.max(yn),
            np.var(yn),
        ],
        dtype=np.float64
    )

    q = np.rint(
        np.clip(
            feature,
            0.0,
            1.0
        )
        *
        255.0
    )

    q = np.clip(
        q,
        0,
        255
    ).astype(np.int64)

    return tuple(
        int(v)
        for v in q
    )

def reference_float32(y_values):

    y = np.asarray(
        y_values,
        dtype=np.float32
    )

    if y.size == 0:
        return 0, 0, 0

    yn = (
        y
        /
        np.float32(255.0)
    ).astype(np.float32)

    mean_v = np.mean(
        yn,
        dtype=np.float32
    )

    max_v = np.max(
        yn
    )

    var_v = np.var(
        yn,
        dtype=np.float32
    )

    feature = np.asarray(
        [
            mean_v,
            max_v,
            var_v,
        ],
        dtype=np.float32
    )

    scaled = (
        feature
        *
        np.float32(255.0)
    ).astype(np.float32)

    q = np.rint(
        scaled
    )

    q = np.clip(
        q,
        0,
        255
    ).astype(np.int64)

    return tuple(
        int(v)
        for v in q
    )


def fpga_zone_feature(y_values):

    y = np.asarray(
        y_values,
        dtype=np.uint64
    )

    n = int(y.size)

    if n == 0:
        return 0, 0, 0

    # ============================================================
    # Accumulator-compatible statistics
    # ============================================================

    s1 = int(
        np.sum(
            y,
            dtype=np.uint64
        )
    )

    s2 = int(
        np.sum(
            y * y,
            dtype=np.uint64
        )
    )

    max_y = int(
        np.max(y)
    )

    # ============================================================
    # Mean
    # ============================================================

    mean_u8 = round_div_positive(
        s1,
        n
    )

    # ============================================================
    # Max
    # ============================================================

    max_u8 = max_y

    # ============================================================
    # Population Variance
    #
    # var =
    #
    # N*S2 - S1^2
    # ----------------
    #       N^2
    #
    # CNN feature quantization divides this by 255.
    # ============================================================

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

    var_u8 = round_div_positive(
        var_num,
        var_den
    )

    # ============================================================
    # Clamp
    # ============================================================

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


def reference_float(y_values):

    y = np.asarray(
        y_values,
        dtype=np.float64
    )

    if y.size == 0:
        return 0, 0, 0

    # Exactly emulate normalized [0,1] features.

    yn = y / 255.0

    feature = np.asarray(
        [
            np.mean(yn),
            np.max(yn),
            np.var(yn),
        ],
        dtype=np.float64
    )

    # Quantization confirmed from actual model:
    #
    # UINT8 = round(feature * 255)

    q = np.rint(
        np.clip(
            feature,
            0.0,
            1.0
        )
        *
        255.0
    ).astype(np.int64)

    q = np.clip(
        q,
        0,
        255
    )

    return tuple(
        int(v)
        for v in q
    )


def test_case(name, values):

    integer_result = fpga_zone_feature(
        values
    )

    float_result = reference_float(
        values
    )

    ok = (
        integer_result
        ==
        float_result
    )

    print(
        f"{name:25s} "
        f"integer={integer_result} "
        f"float={float_result} "
        f"{'PASS' if ok else 'FAIL'}"
    )

    return ok


def main():

    print("=" * 90)
    print("INTEGER FEATURE FORMULA TEST")
    print("=" * 90)

    pass_count = 0
    fail_count = 0

    tests = [
        (
            "single zero",
            [0]
        ),
        (
            "single max",
            [255]
        ),
        (
            "constant 50",
            [50, 50, 50, 50]
        ),
        (
            "10 20 30",
            [10, 20, 30]
        ),
        (
            "0 255",
            [0, 255]
        ),
        (
            "gradient small",
            list(range(16))
        ),
        (
            "mixed",
            [3, 18, 72, 101, 200, 255]
        ),
    ]

    for name, values in tests:

        if test_case(
            name,
            values
        ):
            pass_count += 1
        else:
            fail_count += 1

    # ============================================================
    # Random mass test
    # ============================================================

    rng = np.random.default_rng(
        12345
    )

    random_total = 100000

    fail_half_vs_f32 = 0
    fail_even_vs_f32 = 0

    fail_half_vs_f64 = 0
    fail_even_vs_f64 = 0

    first_half_f32 = None
    first_even_f32 = None

    for test_idx in range(
        random_total
    ):

        count = int(
            rng.integers(
                1,
                4096
            )
        )

        values = rng.integers(
            0,
            256,
            size=count,
            dtype=np.uint16
        )

        half_result = (
            fpga_zone_feature_half_up(
                values
            )
        )

        even_result = (
            fpga_zone_feature_even(
                values
            )
        )

        float32_result = (
            reference_float32(
                values
            )
        )

        float64_result = (
            reference_float64(
                values
            )
        )

        if (
            half_result
            !=
            float32_result
        ):

            fail_half_vs_f32 += 1

            if first_half_f32 is None:

                first_half_f32 = (
                    test_idx,
                    count,
                    half_result,
                    float32_result,
                    values[:20].copy()
                )

        if (
            even_result
            !=
            float32_result
        ):

            fail_even_vs_f32 += 1

            if first_even_f32 is None:

                first_even_f32 = (
                    test_idx,
                    count,
                    even_result,
                    float32_result,
                    values[:20].copy()
                )

        if (
            half_result
            !=
            float64_result
        ):
            fail_half_vs_f64 += 1

        if (
            even_result
            !=
            float64_result
        ):
            fail_even_vs_f64 += 1


    print("")
    print("=" * 90)
    print("ROUNDING POLICY COMPARISON")
    print("=" * 90)

    print(
        "half-up vs float32 :",
        random_total - fail_half_vs_f32,
        "/",
        random_total,
        "fail =",
        fail_half_vs_f32
    )

    print(
        "ties-even vs float32:",
        random_total - fail_even_vs_f32,
        "/",
        random_total,
        "fail =",
        fail_even_vs_f32
    )

    print(
        "half-up vs float64 :",
        random_total - fail_half_vs_f64,
        "/",
        random_total,
        "fail =",
        fail_half_vs_f64
    )

    print(
        "ties-even vs float64:",
        random_total - fail_even_vs_f64,
        "/",
        random_total,
        "fail =",
        fail_even_vs_f64
    )

    if first_fail is not None:

        (
            idx,
            count,
            integer_result,
            float_result,
            first_values,
        ) = first_fail

        print("")
        print(
            "First failure:"
        )

        print(
            "  test    :",
            idx
        )

        print(
            "  count   :",
            count
        )

        print(
            "  integer :",
            integer_result
        )

        print(
            "  float   :",
            float_result
        )

        print(
            "  values  :",
            first_values
        )

    print("")
    print("=" * 90)

    if random_fail == 0:

        print(
            "RESULT: INTEGER FEATURE FORMULA MATCHES "
            "FLOAT NORMALIZED FEATURE QUANTIZATION"
        )

    else:

        print(
            "RESULT: ROUNDING POLICY REQUIRES FURTHER ANALYSIS"
        )

    print("=" * 90)


if __name__ == "__main__":
    main()