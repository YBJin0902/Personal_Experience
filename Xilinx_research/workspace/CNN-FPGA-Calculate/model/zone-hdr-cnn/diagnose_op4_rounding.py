#!/usr/bin/env python3
# -*- coding: utf-8 -*-

"""
Deep diagnostic for the FIRST diverging operator:
    OP4 = res_conv2 CONV_2D

This script:
1. Runs TFLite with all intermediate tensors preserved.
2. Recomputes OP0~OP4 using integer arithmetic.
3. Finds every OP4 mismatch.
4. Recomputes the raw INT32 accumulator for those positions.
5. Dumps quantization / multiplier / shift details.
6. Evaluates several rounding variants around the mismatch.

Goal:
    Identify exactly why OP4 differs by +/-1 LSB.
"""

import argparse
import csv
import json
import math
from pathlib import Path

import numpy as np
import tensorflow as tf


INT32_MIN = -(1 << 31)
INT32_MAX = (1 << 31) - 1


# ============================================================
# Integer math helpers
# ============================================================

def clamp_int32(x):
    return max(
        INT32_MIN,
        min(INT32_MAX, int(x))
    )


def trunc_div(a, b):
    assert b > 0

    if a >= 0:
        return a // b

    return -((-a) // b)


def saturating_rounding_doubling_high_mul(a, b):
    a = int(a)
    b = int(b)

    if (
        a == INT32_MIN
        and b == INT32_MIN
    ):
        return INT32_MAX

    ab = a * b

    nudge = (
        (1 << 30)
        if ab >= 0
        else (1 - (1 << 30))
    )

    return clamp_int32(
        trunc_div(
            ab + nudge,
            1 << 31
        )
    )


def rounding_divide_by_pot_gemmlowp(x, exponent):
    x = int(x)
    exponent = int(exponent)

    if exponent == 0:
        return x

    mask = (
        1 << exponent
    ) - 1

    remainder = (
        x & mask
    )

    threshold = (
        mask >> 1
    )

    if x < 0:
        threshold += 1

    return (
        (x >> exponent)
        + (
            1
            if remainder > threshold
            else 0
        )
    )


def rounding_divide_by_pot_half_up(x, exponent):
    """
    Alternative diagnostic rounding:
    arithmetic right shift with +half before division.
    """
    x = int(x)
    exponent = int(exponent)

    if exponent == 0:
        return x

    half = 1 << (
        exponent - 1
    )

    if x >= 0:
        return (
            x + half
        ) >> exponent

    return -(
        (
            (-x) + half
        ) >> exponent
    )


def rounding_divide_by_pot_trunc(x, exponent):
    """
    Diagnostic truncation toward zero.
    """
    if exponent == 0:
        return int(x)

    return trunc_div(
        int(x),
        1 << int(exponent)
    )


def quantize_multiplier(real_multiplier):
    if real_multiplier == 0.0:
        return 0, 0

    q, shift = math.frexp(
        float(real_multiplier)
    )

    q_fixed = int(
        round(
            q * (1 << 31)
        )
    )

    if q_fixed == (
        1 << 31
    ):
        q_fixed //= 2
        shift += 1

    if shift < -31:
        return 0, 0

    q_fixed = max(
        INT32_MIN,
        min(
            INT32_MAX,
            q_fixed
        )
    )

    return (
        int(q_fixed),
        int(shift)
    )


def multiply_quantized(
    x,
    multiplier,
    shift,
    divide_mode="gemmlowp"
):
    left_shift = max(
        int(shift),
        0
    )

    right_shift = max(
        -int(shift),
        0
    )

    shifted = clamp_int32(
        int(x)
        * (
            1 << left_shift
        )
    )

    high = (
        saturating_rounding_doubling_high_mul(
            shifted,
            int(multiplier)
        )
    )

    if divide_mode == "gemmlowp":
        result = (
            rounding_divide_by_pot_gemmlowp(
                high,
                right_shift
            )
        )
    elif divide_mode == "half_up":
        result = (
            rounding_divide_by_pot_half_up(
                high,
                right_shift
            )
        )
    elif divide_mode == "trunc":
        result = (
            rounding_divide_by_pot_trunc(
                high,
                right_shift
            )
        )
    else:
        raise ValueError(
            divide_mode
        )

    return result, shifted, high


# ============================================================
# Tensor metadata
# ============================================================

def qparams(t):
    qp = t[
        "quantization_parameters"
    ]

    return {
        "scales": [
            float(v)
            for v in qp[
                "scales"
            ].tolist()
        ],
        "zero_points": [
            int(v)
            for v in qp[
                "zero_points"
            ].tolist()
        ],
        "quantized_dimension":
            int(
                qp[
                    "quantized_dimension"
                ]
            ),
    }


def single_scale(t):
    q = qparams(t)

    if len(
        q["scales"]
    ) != 1:
        raise RuntimeError(
            f"Expected single scale: "
            f"{t['name']}"
        )

    return q[
        "scales"
    ][0]


def single_zero(t):
    q = qparams(t)

    if len(
        q["zero_points"]
    ) != 1:
        raise RuntimeError(
            f"Expected single zero: "
            f"{t['name']}"
        )

    return q[
        "zero_points"
    ][0]


def dtype_range(dtype):
    info = np.iinfo(
        dtype
    )

    return (
        int(info.min),
        int(info.max)
    )


def quantize_float(x, t):
    scale = single_scale(t)
    zero = single_zero(t)

    q = np.round(
        x / scale
        + zero
    )

    lo, hi = dtype_range(
        t["dtype"]
    )

    return np.clip(
        q,
        lo,
        hi
    ).astype(
        t["dtype"]
    )


# ============================================================
# Requantize
# ============================================================

def requantize_tensor(x, in_t, out_t):
    in_scale = single_scale(
        in_t
    )

    in_zero = single_zero(
        in_t
    )

    out_scale = single_scale(
        out_t
    )

    out_zero = single_zero(
        out_t
    )

    real_multiplier = (
        in_scale
        / out_scale
    )

    mult, shift = (
        quantize_multiplier(
            real_multiplier
        )
    )

    lo, hi = dtype_range(
        out_t["dtype"]
    )

    flat_in = np.asarray(
        x
    ).reshape(-1)

    flat_out = np.empty(
        flat_in.shape,
        dtype=out_t[
            "dtype"
        ]
    )

    for i, value in enumerate(
        flat_in
    ):
        centered = (
            int(value)
            - in_zero
        )

        scaled, _, _ = (
            multiply_quantized(
                centered,
                mult,
                shift,
                "gemmlowp"
            )
        )

        scaled += (
            out_zero
        )

        scaled = max(
            lo,
            min(
                hi,
                scaled
            )
        )

        flat_out[i] = (
            scaled
        )

    return flat_out.reshape(
        np.asarray(x).shape
    )


# ============================================================
# Conv
# ============================================================

def fused_relu_for_op(op_index):
    return (
        op_index
        in {2, 3, 5, 6}
    )


def activation_bounds(out_t, fused_relu):
    lo, hi = dtype_range(
        out_t["dtype"]
    )

    if not fused_relu:
        return lo, hi

    zero = single_zero(
        out_t
    )

    return (
        max(
            lo,
            zero
        ),
        hi
    )


def calculate_accumulator(
    x,
    weight,
    bias,
    input_t,
    weight_t,
    oy,
    ox,
    oc
):
    """
    Raw INT32 convolution accumulator for one output position.
    NHWC input, OHWI weights, stride=1 SAME.
    """
    _, in_h, in_w, in_c = (
        x.shape
    )

    out_c, kh, kw, weight_in_c = (
        weight.shape
    )

    assert weight_in_c == in_c

    pad_top = (
        kh - 1
    ) // 2

    pad_left = (
        kw - 1
    ) // 2

    input_zero = single_zero(
        input_t
    )

    wq = qparams(
        weight_t
    )

    weight_zeros = (
        wq[
            "zero_points"
        ]
    )

    if len(
        weight_zeros
    ) == 1:
        weight_zeros = (
            weight_zeros
            * out_c
        )

    wzp = int(
        weight_zeros[oc]
    )

    acc = (
        int(
            bias[oc]
        )
        if bias is not None
        else 0
    )

    mac_sum = 0

    for ky in range(kh):
        iy = (
            oy
            + ky
            - pad_top
        )

        if (
            iy < 0
            or iy >= in_h
        ):
            continue

        for kx in range(kw):
            ix = (
                ox
                + kx
                - pad_left
            )

            if (
                ix < 0
                or ix >= in_w
            ):
                continue

            for ic in range(in_c):
                xv = (
                    int(
                        x[
                            0,
                            iy,
                            ix,
                            ic
                        ]
                    )
                    - input_zero
                )

                wv = (
                    int(
                        weight[
                            oc,
                            ky,
                            kx,
                            ic
                        ]
                    )
                    - wzp
                )

                product = (
                    xv * wv
                )

                mac_sum += (
                    product
                )

                acc += (
                    product
                )

    return (
        clamp_int32(acc),
        int(mac_sum),
        (
            int(
                bias[oc]
            )
            if bias is not None
            else 0
        )
    )


def conv2d_int(
    x,
    weight,
    bias,
    input_t,
    weight_t,
    output_t,
    fused_relu
):
    _, h, w, _ = (
        output_t["shape"]
    )

    cout = (
        weight.shape[0]
    )

    input_scale = single_scale(
        input_t
    )

    output_scale = single_scale(
        output_t
    )

    output_zero = single_zero(
        output_t
    )

    wq = qparams(
        weight_t
    )

    weight_scales = (
        wq["scales"]
    )

    if len(
        weight_scales
    ) == 1:
        weight_scales = (
            weight_scales
            * cout
        )

    act_min, act_max = (
        activation_bounds(
            output_t,
            fused_relu
        )
    )

    out = np.empty(
        (
            1,
            int(h),
            int(w),
            int(cout)
        ),
        dtype=output_t[
            "dtype"
        ]
    )

    for oy in range(
        int(h)
    ):
        for ox in range(
            int(w)
        ):
            for oc in range(
                int(cout)
            ):
                acc, _, _ = (
                    calculate_accumulator(
                        x,
                        weight,
                        bias,
                        input_t,
                        weight_t,
                        oy,
                        ox,
                        oc
                    )
                )

                real_mult = (
                    input_scale
                    * weight_scales[oc]
                    / output_scale
                )

                mult, shift = (
                    quantize_multiplier(
                        real_mult
                    )
                )

                scaled, _, _ = (
                    multiply_quantized(
                        acc,
                        mult,
                        shift,
                        "gemmlowp"
                    )
                )

                scaled += (
                    output_zero
                )

                scaled = max(
                    act_min,
                    min(
                        act_max,
                        scaled
                    )
                )

                out[
                    0,
                    oy,
                    ox,
                    oc
                ] = scaled

    return out


# ============================================================
# Main diagnostic
# ============================================================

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
        "--cache",
        default=(
            "model/zone_cnn_v1/"
            "zone_dataset_cache.npz"
        )
    )

    ap.add_argument(
        "--sample-index",
        type=int,
        default=0
    )

    ap.add_argument(
        "--output",
        default=(
            "zone_cnn_v2_int8_final/"
            "fpga_model/diagnostic_op4"
        )
    )

    args = ap.parse_args()

    output_dir = Path(
        args.output
    )

    output_dir.mkdir(
        parents=True,
        exist_ok=True
    )

    interpreter = tf.lite.Interpreter(
        model_path=args.model,
        experimental_preserve_all_tensors=True
    )

    interpreter.allocate_tensors()

    tensor_details = (
        interpreter.get_tensor_details()
    )

    tensor_by_idx = {
        int(t["index"]): t
        for t in tensor_details
    }

    ops = (
        interpreter._get_ops_details()
    )

    input_t = (
        interpreter.get_input_details()[0]
    )

    # --------------------------------------------------------
    # Input
    # --------------------------------------------------------

    data = np.load(
        args.cache
    )

    x_test = (
        data["x_test"]
        .astype(
            np.float32
        )
    )

    x_float = (
        x_test[
            args.sample_index:
            args.sample_index + 1
        ]
    )

    x_uint8 = (
        quantize_float(
            x_float,
            input_t
        )
    )

    interpreter.set_tensor(
        input_t["index"],
        x_uint8
    )

    interpreter.invoke()

    # --------------------------------------------------------
    # Custom execution OP0~OP4
    # --------------------------------------------------------

    custom = {
        int(
            input_t["index"]
        ): x_uint8
    }

    for op_index in range(5):
        op = ops[
            op_index
        ]

        name = op[
            "op_name"
        ]

        ins = [
            int(v)
            for v in op[
                "inputs"
            ]
            if int(v) >= 0
        ]

        outs = [
            int(v)
            for v in op[
                "outputs"
            ]
            if int(v) >= 0
        ]

        out_idx = (
            outs[0]
        )

        out_t = (
            tensor_by_idx[
                out_idx
            ]
        )

        def get_tensor(idx):
            if idx in custom:
                return custom[idx]

            return (
                interpreter.get_tensor(
                    idx
                )
            )

        if name == "QUANTIZE":
            in_idx = (
                ins[0]
            )

            result = (
                requantize_tensor(
                    get_tensor(
                        in_idx
                    ),
                    tensor_by_idx[
                        in_idx
                    ],
                    out_t
                )
            )

        elif name == "CONV_2D":
            act_idx = (
                ins[0]
            )

            weight_idx = (
                ins[1]
            )

            bias_idx = (
                ins[2]
            )

            result = conv2d_int(
                get_tensor(
                    act_idx
                ),
                interpreter.get_tensor(
                    weight_idx
                ),
                interpreter.get_tensor(
                    bias_idx
                ),
                tensor_by_idx[
                    act_idx
                ],
                tensor_by_idx[
                    weight_idx
                ],
                out_t,
                fused_relu_for_op(
                    op_index
                )
            )

        else:
            raise RuntimeError(
                f"Unexpected OP{op_index}: {name}"
            )

        custom[
            out_idx
        ] = result

    # --------------------------------------------------------
    # OP4
    # --------------------------------------------------------

    op_index = 4
    op = ops[
        op_index
    ]

    ins = [
        int(v)
        for v in op["inputs"]
        if int(v) >= 0
    ]

    outs = [
        int(v)
        for v in op["outputs"]
        if int(v) >= 0
    ]

    act_idx = ins[0]
    weight_idx = ins[1]
    bias_idx = ins[2]
    out_idx = outs[0]

    act_t = tensor_by_idx[
        act_idx
    ]

    weight_t = tensor_by_idx[
        weight_idx
    ]

    out_t = tensor_by_idx[
        out_idx
    ]

    x = custom[
        act_idx
    ]

    weight = (
        interpreter.get_tensor(
            weight_idx
        )
    )

    bias = (
        interpreter.get_tensor(
            bias_idx
        )
    )

    custom_out = (
        custom[
            out_idx
        ]
    )

    tflite_out = (
        interpreter.get_tensor(
            out_idx
        )
    )

    diff = (
        custom_out.astype(
            np.int32
        )
        - tflite_out.astype(
            np.int32
        )
    )

    mismatch_coords = (
        np.argwhere(
            diff != 0
        )
    )

    print("=" * 112)
    print("OP4 RES_CONV2 DEEP DIAGNOSTIC")
    print("=" * 112)
    print("Sample             :", args.sample_index)
    print("OP4 input tensor   :", act_idx, act_t["name"])
    print("OP4 weight tensor  :", weight_idx, weight_t["name"])
    print("OP4 bias tensor    :", bias_idx)
    print("OP4 output tensor  :", out_idx, out_t["name"])
    print("Input shape        :", x.shape)
    print("Weight shape       :", weight.shape)
    print("Output shape       :", custom_out.shape)
    print("Mismatch count     :", len(mismatch_coords))
    print("Max abs difference :", int(np.max(np.abs(diff))))
    print("=" * 112)

    input_scale = (
        single_scale(
            act_t
        )
    )

    input_zero = (
        single_zero(
            act_t
        )
    )

    output_scale = (
        single_scale(
            out_t
        )
    )

    output_zero = (
        single_zero(
            out_t
        )
    )

    wq = qparams(
        weight_t
    )

    weight_scales = (
        wq["scales"]
    )

    weight_zeros = (
        wq[
            "zero_points"
        ]
    )

    cout = (
        weight.shape[0]
    )

    if len(
        weight_scales
    ) == 1:
        weight_scales *= (
            cout
        )

    if len(
        weight_zeros
    ) == 1:
        weight_zeros *= (
            cout
        )

    rows = []

    for number, coord in enumerate(
        mismatch_coords,
        start=1
    ):
        batch, oy, ox, oc = [
            int(v)
            for v in coord
        ]

        acc, mac_sum, bias_value = (
            calculate_accumulator(
                x,
                weight,
                bias,
                act_t,
                weight_t,
                oy,
                ox,
                oc
            )
        )

        weight_scale = float(
            weight_scales[
                oc
            ]
        )

        weight_zero = int(
            weight_zeros[
                oc
            ]
        )

        real_multiplier = (
            input_scale
            * weight_scale
            / output_scale
        )

        multiplier, shift = (
            quantize_multiplier(
                real_multiplier
            )
        )

        gemm_value, shifted, high_mul = (
            multiply_quantized(
                acc,
                multiplier,
                shift,
                "gemmlowp"
            )
        )

        half_value, _, _ = (
            multiply_quantized(
                acc,
                multiplier,
                shift,
                "half_up"
            )
        )

        trunc_value, _, _ = (
            multiply_quantized(
                acc,
                multiplier,
                shift,
                "trunc"
            )
        )

        gemm_q = (
            gemm_value
            + output_zero
        )

        half_q = (
            half_value
            + output_zero
        )

        trunc_q = (
            trunc_value
            + output_zero
        )

        lo, hi = (
            dtype_range(
                out_t["dtype"]
            )
        )

        gemm_q = max(
            lo,
            min(
                hi,
                gemm_q
            )
        )

        half_q = max(
            lo,
            min(
                hi,
                half_q
            )
        )

        trunc_q = max(
            lo,
            min(
                hi,
                trunc_q
            )
        )

        tf_value = int(
            tflite_out[
                batch,
                oy,
                ox,
                oc
            ]
        )

        custom_value = int(
            custom_out[
                batch,
                oy,
                ox,
                oc
            ]
        )

        row = {
            "number": number,
            "batch": batch,
            "y": oy,
            "x": ox,
            "channel": oc,

            "tflite_value":
                tf_value,

            "custom_value":
                custom_value,

            "difference":
                custom_value
                - tf_value,

            "mac_sum":
                mac_sum,

            "bias":
                bias_value,

            "accumulator":
                acc,

            "input_scale":
                input_scale,

            "input_zero_point":
                input_zero,

            "weight_scale":
                weight_scale,

            "weight_zero_point":
                weight_zero,

            "output_scale":
                output_scale,

            "output_zero_point":
                output_zero,

            "real_multiplier":
                real_multiplier,

            "q31_multiplier":
                multiplier,

            "shift":
                shift,

            "pre_highmul_shifted":
                shifted,

            "high_mul_result":
                high_mul,

            "gemmlowp_result_before_zp":
                gemm_value,

            "gemmlowp_q":
                gemm_q,

            "half_up_q":
                half_q,

            "trunc_q":
                trunc_q,

            "gemmlowp_matches":
                (
                    gemm_q
                    == tf_value
                ),

            "half_up_matches":
                (
                    half_q
                    == tf_value
                ),

            "trunc_matches":
                (
                    trunc_q
                    == tf_value
                ),
        }

        rows.append(
            row
        )

        print()
        print(
            f"[{number}] "
            f"(y={oy}, x={ox}, ch={oc})"
        )

        print(
            "  TFLite / Custom :",
            tf_value,
            "/",
            custom_value
        )

        print(
            "  ACC / Bias / MAC:",
            acc,
            "/",
            bias_value,
            "/",
            mac_sum
        )

        print(
            "  real multiplier :",
            f"{real_multiplier:.18g}"
        )

        print(
            "  Q31 / shift     :",
            multiplier,
            "/",
            shift
        )

        print(
            "  shifted/highmul :",
            shifted,
            "/",
            high_mul
        )

        print(
            "  variants        :",
            f"gemmlowp={gemm_q},",
            f"half_up={half_q},",
            f"trunc={trunc_q}"
        )

    # --------------------------------------------------------
    # Save CSV + JSON
    # --------------------------------------------------------

    csv_path = (
        output_dir /
        "op4_mismatch_diagnostic.csv"
    )

    if rows:
        with open(
            csv_path,
            "w",
            newline="",
            encoding="utf-8"
        ) as f:
            writer = csv.DictWriter(
                f,
                fieldnames=list(
                    rows[0].keys()
                )
            )

            writer.writeheader()
            writer.writerows(
                rows
            )

    summary = {
        "sample_index":
            args.sample_index,

        "op_index":
            4,

        "op_name":
            "CONV_2D",

        "tensor_index":
            int(out_idx),

        "mismatch_count":
            int(
                len(
                    mismatch_coords
                )
            ),

        "max_abs_diff":
            int(
                np.max(
                    np.abs(diff)
                )
            ),

        "mismatch_coordinates":
            [
                {
                    "batch": int(c[0]),
                    "y": int(c[1]),
                    "x": int(c[2]),
                    "channel": int(c[3]),
                }
                for c in mismatch_coords
            ],

        "rounding_variant_match_counts": {
            "gemmlowp": int(
                sum(
                    r[
                        "gemmlowp_matches"
                    ]
                    for r in rows
                )
            ),
            "half_up": int(
                sum(
                    r[
                        "half_up_matches"
                    ]
                    for r in rows
                )
            ),
            "trunc": int(
                sum(
                    r[
                        "trunc_matches"
                    ]
                    for r in rows
                )
            ),
        }
    }

    (
        output_dir /
        "op4_diagnostic_summary.json"
    ).write_text(
        json.dumps(
            summary,
            indent=2
        ),
        encoding="utf-8"
    )

    print()
    print("=" * 112)
    print("ROUNDING VARIANT SUMMARY")
    print("=" * 112)

    for key, value in (
        summary[
            "rounding_variant_match_counts"
        ].items()
    ):
        print(
            f"{key:12s}: "
            f"{value}/{len(rows)}"
        )

    print()
    print(
        "CSV :",
        csv_path
    )

    print(
        "JSON:",
        output_dir /
        "op4_diagnostic_summary.json"
    )

    print("=" * 112)


if __name__ == "__main__":
    main()
