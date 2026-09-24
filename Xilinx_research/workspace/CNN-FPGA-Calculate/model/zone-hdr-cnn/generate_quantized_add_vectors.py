#!/usr/bin/env python3
# -*- coding: utf-8 -*-

import argparse
import math
from pathlib import Path

import numpy as np
import tensorflow as tf


INT32_MIN = -(1 << 31)
INT32_MAX = (1 << 31) - 1


# ============================================================
# TFLite integer helpers
# ============================================================

def trunc_div_toward_zero(a, b):
    a = int(a)
    b = int(b)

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

    if ab >= 0:
        nudge = 1 << 30
    else:
        nudge = 1 - (1 << 30)

    return trunc_div_toward_zero(
        ab + nudge,
        1 << 31
    )


def rounding_divide_by_pot(x, exponent):
    x = int(x)
    exponent = int(exponent)

    if exponent == 0:
        return x

    mask = (1 << exponent) - 1

    remainder = x & mask

    threshold = mask >> 1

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
    x = int(x)
    multiplier = int(multiplier)
    shift = int(shift)

    if shift > 0:
        left_shift = shift
        right_shift = 0
    else:
        left_shift = 0
        right_shift = -shift

    shifted = (
        x
        * (1 << left_shift)
    )

    if not (
        INT32_MIN
        <= shifted
        <= INT32_MAX
    ):
        raise OverflowError(
            f"int32 shift overflow: "
            f"x={x} shift={shift} "
            f"shifted={shifted}"
        )

    high = (
        saturating_rounding_doubling_high_mul(
            shifted,
            multiplier
        )
    )

    return rounding_divide_by_pot(
        high,
        right_shift
    )


# ============================================================
# Quantize multiplier
#
# Matches the algorithm already used by our frozen
# BUILTIN_REF Python reference.
# ============================================================

def quantize_multiplier(real_multiplier):
    if real_multiplier == 0.0:
        return 0, 0

    significand, shift = math.frexp(
        real_multiplier
    )

    q_fixed = int(
        math.floor(
            significand
            * (1 << 31)
            + 0.5
        )
    )

    if q_fixed == (1 << 31):
        q_fixed //= 2
        shift += 1

    if shift < -31:
        return 0, 0

    if shift > 30:
        raise RuntimeError(
            f"Quantized multiplier shift too large: "
            f"{shift}"
        )

    return (
        int(q_fixed),
        int(shift)
    )


# ============================================================
# TFLite ADD quantization parameters
# ============================================================

def build_add_params(
    scale_a,
    zp_a,
    scale_b,
    zp_b,
    scale_out,
    zp_out
):
    left_shift = 20

    twice_max_input_scale = (
        2.0
        * max(
            scale_a,
            scale_b
        )
    )

    real_a_multiplier = (
        scale_a
        / twice_max_input_scale
    )

    real_b_multiplier = (
        scale_b
        / twice_max_input_scale
    )

    real_output_multiplier = (
        twice_max_input_scale
        /
        (
            (1 << left_shift)
            * scale_out
        )
    )

    a_multiplier, a_shift = (
        quantize_multiplier(
            real_a_multiplier
        )
    )

    b_multiplier, b_shift = (
        quantize_multiplier(
            real_b_multiplier
        )
    )

    out_multiplier, out_shift = (
        quantize_multiplier(
            real_output_multiplier
        )
    )

    return {
        "left_shift":
            left_shift,

        "a_zero_point":
            int(zp_a),

        "b_zero_point":
            int(zp_b),

        "output_zero_point":
            int(zp_out),

        "a_multiplier":
            a_multiplier,

        "a_shift":
            a_shift,

        "b_multiplier":
            b_multiplier,

        "b_shift":
            b_shift,

        "output_multiplier":
            out_multiplier,

        "output_shift":
            out_shift,
    }


# ============================================================
# ADD integer reference
# ============================================================

def quantized_add_reference(
    input_a,
    input_b,
    p,
    activation_min,
    activation_max
):
    a_centered = (
        int(input_a)
        - p["a_zero_point"]
    )

    b_centered = (
        int(input_b)
        - p["b_zero_point"]
    )

    a_shifted = (
        a_centered
        * (1 << p["left_shift"])
    )

    b_shifted = (
        b_centered
        * (1 << p["left_shift"])
    )

    a_scaled = (
        multiply_by_quantized_multiplier(
            a_shifted,
            p["a_multiplier"],
            p["a_shift"]
        )
    )

    b_scaled = (
        multiply_by_quantized_multiplier(
            b_shifted,
            p["b_multiplier"],
            p["b_shift"]
        )
    )

    raw_sum = (
        a_scaled
        + b_scaled
    )

    raw_output = (
        multiply_by_quantized_multiplier(
            raw_sum,
            p["output_multiplier"],
            p["output_shift"]
        )
    )

    output = (
        raw_output
        + p["output_zero_point"]
    )

    output = max(
        activation_min,
        min(
            activation_max,
            output
        )
    )

    return int(output)


# ============================================================
# Packing
# ============================================================

def to_unsigned(v, bits):
    return int(v) & (
        (1 << bits) - 1
    )


def pack_vector(
    input_a,
    input_b,
    p,
    activation_min,
    activation_max,
    expected
):
    """
    240-bit vector

    [239:232] input_a
    [231:224] input_b

    [223:192] a_zero_point
    [191:160] b_zero_point

    [159:128] a_multiplier
    [127:120] a_shift

    [119:88]  b_multiplier
    [87:80]   b_shift

    [79:48]   output_multiplier
    [47:40]   output_shift

    [39:32]   output_zero_point (signed 8-bit)

    [31:24]   activation_min
    [23:16]   activation_max

    [15:8]    expected
    [7:0]     op_id
    """

    value = 0

    value |= (
        to_unsigned(input_a, 8)
        << 232
    )

    value |= (
        to_unsigned(input_b, 8)
        << 224
    )

    value |= (
        to_unsigned(
            p["a_zero_point"],
            32
        )
        << 192
    )

    value |= (
        to_unsigned(
            p["b_zero_point"],
            32
        )
        << 160
    )

    value |= (
        to_unsigned(
            p["a_multiplier"],
            32
        )
        << 128
    )

    value |= (
        to_unsigned(
            p["a_shift"],
            8
        )
        << 120
    )

    value |= (
        to_unsigned(
            p["b_multiplier"],
            32
        )
        << 88
    )

    value |= (
        to_unsigned(
            p["b_shift"],
            8
        )
        << 80
    )

    value |= (
        to_unsigned(
            p["output_multiplier"],
            32
        )
        << 48
    )

    value |= (
        to_unsigned(
            p["output_shift"],
            8
        )
        << 40
    )

    value |= (
        to_unsigned(
            p["output_zero_point"],
            8
        )
        << 32
    )

    value |= (
        to_unsigned(
            activation_min,
            8
        )
        << 24
    )

    value |= (
        to_unsigned(
            activation_max,
            8
        )
        << 16
    )

    value |= (
        to_unsigned(
            expected,
            8
        )
        << 8
    )

    return value


# ============================================================
# Tensor helper
# ============================================================

def tensor_qparams(detail):
    scale, zp = detail["quantization"]

    if scale == 0:
        raise RuntimeError(
            f"Tensor has invalid scale=0: "
            f"{detail['name']}"
        )

    return (
        float(scale),
        int(zp)
    )


def find_tensor_detail(
    details,
    tensor_index
):
    for d in details:
        if int(d["index"]) == int(tensor_index):
            return d

    raise KeyError(
        f"Tensor index {tensor_index} "
        f"not found"
    )


# ============================================================
# Main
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
        "--samples",
        type=int,
        default=20
    )

    ap.add_argument(
        "--output",
        default=(
            "src/sim/golden/"
            "quantized_add_real_vectors.mem"
        )
    )

    args = ap.parse_args()

    # ========================================================
    # BUILTIN_REF Interpreter
    # ========================================================

    interpreter = tf.lite.Interpreter(
        model_path=args.model,

        experimental_op_resolver_type=(
            tf.lite.experimental
            .OpResolverType
            .BUILTIN_REF
        ),

        experimental_preserve_all_tensors=True
    )

    interpreter.allocate_tensors()

    input_detail = (
        interpreter.get_input_details()[0]
    )

    tensor_details = (
        interpreter.get_tensor_details()
    )

    ops = (
        interpreter._get_ops_details()
    )

    # ========================================================
    # Locate ADD operators
    #
    # Frozen model:
    #
    # OP5 = residual ADD + ReLU
    # OP8 = baseline + correction
    # ========================================================

    target_ops = [
        5,
        8
    ]

    cache = np.load(
        args.cache
    )

    x_test = cache[
        "x_test"
    ]

    sample_count = min(
        args.samples,
        len(x_test)
    )

    packed_vectors = []

    print(
        "=" * 96
    )

    print(
        "REAL MODEL QUANTIZED ADD VECTOR GENERATOR"
    )

    print(
        "=" * 96
    )

    # ========================================================
    # Prepare OP parameters
    # ========================================================

    op_configs = {}

    for op_idx in target_ops:

        op = ops[
            op_idx
        ]

        if op["op_name"] != "ADD":
            raise RuntimeError(
                f"OP{op_idx} is "
                f"{op['op_name']}, "
                f"expected ADD"
            )

        input_indices = list(
            op["inputs"]
        )

        output_indices = list(
            op["outputs"]
        )

        if len(input_indices) != 2:
            raise RuntimeError(
                f"OP{op_idx} expected "
                f"2 inputs"
            )

        in_a_detail = (
            find_tensor_detail(
                tensor_details,
                input_indices[0]
            )
        )

        in_b_detail = (
            find_tensor_detail(
                tensor_details,
                input_indices[1]
            )
        )

        out_detail = (
            find_tensor_detail(
                tensor_details,
                output_indices[0]
            )
        )

        scale_a, zp_a = (
            tensor_qparams(
                in_a_detail
            )
        )

        scale_b, zp_b = (
            tensor_qparams(
                in_b_detail
            )
        )

        scale_out, zp_out = (
            tensor_qparams(
                out_detail
            )
        )

        params = build_add_params(
            scale_a,
            zp_a,
            scale_b,
            zp_b,
            scale_out,
            zp_out
        )

        # ----------------------------------------------------
        # Activation
        #
        # OP5 = ADD fused ReLU
        # OP8 = no fused activation
        #
        # Tensor dtype here is int8 internal domain.
        # ----------------------------------------------------

        if op_idx == 5:
            activation_min = max(
                -128,
                zp_out
            )

            activation_max = 127

        else:
            activation_min = -128
            activation_max = 127

        op_configs[
            op_idx
        ] = {
            "input_a_index":
                int(input_indices[0]),

            "input_b_index":
                int(input_indices[1]),

            "output_index":
                int(output_indices[0]),

            "params":
                params,

            "activation_min":
                activation_min,

            "activation_max":
                activation_max,

            "a_name":
                in_a_detail["name"],

            "b_name":
                in_b_detail["name"],

            "out_name":
                out_detail["name"],
        }

        print()
        print(
            f"OP{op_idx} ADD"
        )

        print(
            "  A tensor :",
            input_indices[0],
            in_a_detail["name"]
        )

        print(
            "  B tensor :",
            input_indices[1],
            in_b_detail["name"]
        )

        print(
            "  OUT      :",
            output_indices[0],
            out_detail["name"]
        )

        print(
            "  A q      :",
            scale_a,
            zp_a
        )

        print(
            "  B q      :",
            scale_b,
            zp_b
        )

        print(
            "  OUT q    :",
            scale_out,
            zp_out
        )

        print(
            "  A mult   :",
            params["a_multiplier"],
            params["a_shift"]
        )

        print(
            "  B mult   :",
            params["b_multiplier"],
            params["b_shift"]
        )

        print(
            "  OUT mult :",
            params["output_multiplier"],
            params["output_shift"]
        )

        print(
            "  clamp    :",
            activation_min,
            activation_max
        )

    # ========================================================
    # Generate vectors from actual intermediate tensors
    # ========================================================

    mismatch_reference = 0

    for sample_index in range(
        sample_count
    ):

        x = x_test[
            sample_index:
            sample_index + 1
        ]

        # --------------------------------------------
        # Quantize model input
        # --------------------------------------------

        in_scale, in_zp = (
            input_detail["quantization"]
        )

        q = np.round(
            x / in_scale
            + in_zp
        )

        q = np.clip(
            q,
            0,
            255
        ).astype(
            input_detail["dtype"]
        )

        interpreter.set_tensor(
            input_detail["index"],
            q
        )

        interpreter.invoke()

        for op_idx in target_ops:

            cfg = op_configs[
                op_idx
            ]

            a_tensor = (
                interpreter.get_tensor(
                    cfg["input_a_index"]
                )
            ).reshape(-1)

            b_tensor = (
                interpreter.get_tensor(
                    cfg["input_b_index"]
                )
            ).reshape(-1)

            out_tensor = (
                interpreter.get_tensor(
                    cfg["output_index"]
                )
            ).reshape(-1)

            if not (
                len(a_tensor)
                ==
                len(b_tensor)
                ==
                len(out_tensor)
            ):
                raise RuntimeError(
                    f"OP{op_idx} "
                    f"shape mismatch"
                )

            for i in range(
                len(out_tensor)
            ):

                a = int(
                    a_tensor[i]
                )

                b = int(
                    b_tensor[i]
                )

                tflite_expected = int(
                    out_tensor[i]
                )

                custom_expected = (
                    quantized_add_reference(
                        a,
                        b,
                        cfg["params"],
                        cfg["activation_min"],
                        cfg["activation_max"]
                    )
                )

                # --------------------------------------------
                # MUST match BUILTIN_REF before generating RTL
                # vectors.
                # --------------------------------------------

                if (
                    custom_expected
                    != tflite_expected
                ):
                    mismatch_reference += 1

                    if mismatch_reference <= 10:
                        print(
                            "[REFERENCE FAIL]",
                            f"sample={sample_index}",
                            f"OP={op_idx}",
                            f"element={i}",
                            f"A={a}",
                            f"B={b}",
                            f"TFLite={tflite_expected}",
                            f"Custom={custom_expected}"
                        )

                    continue

                packed = pack_vector(
                    a,
                    b,
                    cfg["params"],
                    cfg["activation_min"],
                    cfg["activation_max"],
                    tflite_expected
                )

                # Store OP ID in low byte.
                packed |= (
                    op_idx
                    & 0xFF
                )

                packed_vectors.append(
                    packed
                )

    if mismatch_reference != 0:
        raise RuntimeError(
            "Python ADD reconstruction does "
            "not exactly match BUILTIN_REF. "
            f"Mismatch count="
            f"{mismatch_reference}"
        )

    # ========================================================
    # Write .mem
    # ========================================================

    output_path = Path(
        args.output
    )

    output_path.parent.mkdir(
        parents=True,
        exist_ok=True
    )

    with output_path.open(
        "w",
        encoding="ascii"
    ) as f:

        for value in packed_vectors:

            # 240 bits = 60 hex digits
            f.write(
                f"{value:060X}\n"
            )

    print()
    print(
        "=" * 96
    )

    print(
        "GENERATION COMPLETE"
    )

    print(
        "=" * 96
    )

    print(
        "Samples used       :",
        sample_count
    )

    print(
        "Vectors generated  :",
        len(packed_vectors)
    )

    print(
        "Reference mismatch :",
        mismatch_reference
    )

    print(
        "Output             :",
        output_path
    )

    print(
        "=" * 96
    )


if __name__ == "__main__":
    main()