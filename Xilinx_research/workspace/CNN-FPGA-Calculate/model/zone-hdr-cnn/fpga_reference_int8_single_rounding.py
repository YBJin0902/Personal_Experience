#!/usr/bin/env python3
# -*- coding: utf-8 -*-

"""
Bit-accurate integer reference for the frozen Adaptive Zone CNN V2 INT8 TFLite (single-rounding V2).

Goal:
    Custom integer Python output == TensorFlow Lite integer tensor
    for every supported operator / element.

Supported operators for the frozen graph:
    QUANTIZE
    CONV_2D
    ADD
    MINIMUM
    RELU

The script:
1. Loads one x_test sample from zone_dataset_cache.npz.
2. Quantizes it to the TFLite uint8 input.
3. Runs TFLite with experimental_preserve_all_tensors=True.
4. Replays the graph using only integer arithmetic.
5. Compares every operator output against TFLite.
6. Exports Golden tensors for FPGA verification.

TensorFlow / TFLite is only used to:
    - parse the model,
    - obtain weights / quantization metadata,
    - produce the reference tensors.

The custom execution path itself does NOT call tf.keras Conv2D.
"""

import argparse
import csv
import json
import math
from pathlib import Path

import numpy as np
import tensorflow as tf


# ============================================================
# Integer helpers
# ============================================================

INT32_MIN = -(1 << 31)
INT32_MAX = (1 << 31) - 1


def clamp_int32(x):
    return max(INT32_MIN, min(INT32_MAX, int(x)))


def trunc_div(a, b):
    """
    Integer division rounded toward zero, matching C/C++ signed division.
    b must be positive.
    """
    assert b > 0
    if a >= 0:
        return a // b
    return -((-a) // b)


def saturating_rounding_doubling_high_mul(a, b):
    """
    gemmlowp / TFLite:
    SaturatingRoundingDoublingHighMul<int32_t>
    """
    a = int(a)
    b = int(b)

    if a == INT32_MIN and b == INT32_MIN:
        return INT32_MAX

    ab = a * b

    nudge = (
        (1 << 30)
        if ab >= 0
        else (1 - (1 << 30))
    )

    return clamp_int32(
        trunc_div(ab + nudge, 1 << 31)
    )


def rounding_divide_by_pot(x, exponent):
    """
    gemmlowp RoundingDivideByPOT.
    exponent >= 0.
    """
    x = int(x)
    exponent = int(exponent)

    if exponent == 0:
        return x

    mask = (1 << exponent) - 1
    remainder = x & mask
    threshold = (mask >> 1)

    if x < 0:
        threshold += 1

    return (
        (x >> exponent)
        + (1 if remainder > threshold else 0)
    )


def quantize_multiplier(real_multiplier):
    """
    TFLite-style Q31 multiplier representation:

        real_multiplier ~= q_fixed * 2^shift / 2^31
    """
    if real_multiplier == 0.0:
        return 0, 0

    q, shift = math.frexp(
        float(real_multiplier)
    )

    q_fixed = int(
        round(q * (1 << 31))
    )

    if q_fixed == (1 << 31):
        q_fixed //= 2
        shift += 1

    # TFLite flushes extremely small multipliers.
    if shift < -31:
        shift = 0
        q_fixed = 0

    q_fixed = max(
        INT32_MIN,
        min(INT32_MAX, q_fixed)
    )

    return int(q_fixed), int(shift)


def multiply_by_quantized_multiplier(x, multiplier, shift):
    """
    TensorFlow Lite SINGLE-ROUNDING MultiplyByQuantizedMultiplier.

    Equivalent to the TFLite single-rounding path:

        total_shift = 31 - shift
        round = 1 << (total_shift - 1)
        result = (x * multiplier + round) >> total_shift

    Notes:
    - x is int32 accumulator.
    - multiplier is non-negative Q31 int32.
    - shift is typically in [-31, 30].
    - Python >> on negative integers is arithmetic right shift,
      matching signed right shift behavior used by the target code path.
    - Intermediate multiplication is kept in Python integer precision,
      corresponding to TFLite's int64 temporary.
    """
    x = int(x)
    multiplier = int(multiplier)
    shift = int(shift)

    if multiplier < 0:
        raise RuntimeError(
            f"Expected non-negative quantized multiplier, got {multiplier}"
        )

    if shift < -31 or shift > 30:
        raise RuntimeError(
            f"Unsupported TFLite quantized shift: {shift}"
        )

    total_shift = 31 - shift

    if total_shift <= 0:
        raise RuntimeError(
            f"Invalid total_shift={total_shift}"
        )

    rounding = 1 << (total_shift - 1)

    result = (
        x * multiplier
        + rounding
    ) >> total_shift

    return clamp_int32(result)


def dtype_range(dtype):
    info = np.iinfo(dtype)
    return int(info.min), int(info.max)


# ============================================================
# Quantization metadata
# ============================================================

def tensor_qparams(t):
    qp = t["quantization_parameters"]

    scales = [
        float(x)
        for x in qp["scales"].tolist()
    ]

    zeros = [
        int(x)
        for x in qp["zero_points"].tolist()
    ]

    return {
        "scales": scales,
        "zero_points": zeros,
        "quantized_dimension": int(
            qp["quantized_dimension"]
        ),
    }


def single_scale(t):
    q = tensor_qparams(t)

    if len(q["scales"]) != 1:
        raise RuntimeError(
            f"Tensor {t['name']} expected one scale, "
            f"got {len(q['scales'])}"
        )

    return q["scales"][0]


def single_zero(t):
    q = tensor_qparams(t)

    if len(q["zero_points"]) != 1:
        raise RuntimeError(
            f"Tensor {t['name']} expected one zero-point, "
            f"got {len(q['zero_points'])}"
        )

    return q["zero_points"][0]


# ============================================================
# Generic quantize / requantize
# ============================================================

def quantize_float_to_tensor(x_float, detail):
    scale = single_scale(detail)
    zero = single_zero(detail)

    q = np.round(
        np.asarray(x_float, np.float32)
        / scale
        + zero
    )

    lo, hi = dtype_range(
        detail["dtype"]
    )

    return np.clip(
        q,
        lo,
        hi
    ).astype(
        detail["dtype"]
    )


def requantize_integer_tensor(x, in_t, out_t):
    """
    Generic integer-domain requantization:
       real = (qin - zin) * Sin
       qout = real / Sout + zout
    implemented with TFLite Q31 multiplier.
    """
    in_scale = single_scale(in_t)
    in_zero = single_zero(in_t)

    out_scale = single_scale(out_t)
    out_zero = single_zero(out_t)

    real_multiplier = (
        in_scale / out_scale
    )

    multiplier, shift = (
        quantize_multiplier(
            real_multiplier
        )
    )

    lo, hi = dtype_range(
        out_t["dtype"]
    )

    flat_in = np.asarray(x).reshape(-1)
    flat_out = np.empty(
        flat_in.shape,
        dtype=out_t["dtype"]
    )

    for i, q in enumerate(flat_in):
        centered = int(q) - in_zero

        v = multiply_by_quantized_multiplier(
            centered,
            multiplier,
            shift
        )

        v += out_zero
        v = max(lo, min(hi, v))

        flat_out[i] = v

    return flat_out.reshape(
        np.asarray(x).shape
    )


# ============================================================
# Fused activation handling
# ============================================================

def infer_fused_relu(op_index, output_tensor_name):
    """
    For the frozen model, TFLite fused ReLU is visible in tensor names.
    The known fused operators are OP2, OP3 and OP6, plus ADD OP5.

    Use both op index and tensor name so accidental model changes are
    easier to detect.
    """
    known_relu_ops = {2, 3, 5, 6}

    name_has_relu = (
        "relu" in output_tensor_name.lower()
    )

    if op_index in known_relu_ops:
        return True

    return name_has_relu


def activation_bounds(output_t, fused_relu):
    lo, hi = dtype_range(
        output_t["dtype"]
    )

    if not fused_relu:
        return lo, hi

    scale = single_scale(output_t)
    zero = single_zero(output_t)

    # ReLU real lower bound = 0.0.
    q_zero = int(
        round(0.0 / scale + zero)
    )

    return (
        max(lo, q_zero),
        hi
    )


# ============================================================
# Quantized CONV_2D
# ============================================================

def conv2d_same_int(
    input_data,
    weight,
    bias,
    input_t,
    weight_t,
    output_t,
    fused_relu
):
    """
    NHWC input, OHWI TFLite weights.
    Batch size fixed to 1 for this model.
    Stride 1, SAME padding.
    """
    x = np.asarray(input_data)

    if x.ndim != 4 or x.shape[0] != 1:
        raise RuntimeError(
            f"Expected NHWC batch=1, got {x.shape}"
        )

    w = np.asarray(
        weight,
        dtype=np.int8
    )

    if w.ndim != 4:
        raise RuntimeError(
            f"Expected OHWI weight, got {w.shape}"
        )

    _, in_h, in_w, in_c = x.shape
    out_c, kh, kw, weight_in_c = w.shape

    if weight_in_c != in_c:
        raise RuntimeError(
            f"Cin mismatch: input {in_c}, weight {weight_in_c}"
        )

    out_shape = [
        int(v)
        for v in output_t["shape"]
    ]

    _, out_h, out_w, expected_out_c = out_shape

    if expected_out_c != out_c:
        raise RuntimeError(
            f"Cout mismatch: tensor {expected_out_c}, weight {out_c}"
        )

    # Frozen model uses stride=1 SAME.
    stride_h = 1
    stride_w = 1

    pad_total_h = max(
        (out_h - 1) * stride_h
        + kh
        - in_h,
        0
    )

    pad_total_w = max(
        (out_w - 1) * stride_w
        + kw
        - in_w,
        0
    )

    pad_top = pad_total_h // 2
    pad_left = pad_total_w // 2

    input_zero = single_zero(
        input_t
    )

    output_zero = single_zero(
        output_t
    )

    input_scale = single_scale(
        input_t
    )

    output_scale = single_scale(
        output_t
    )

    wq = tensor_qparams(
        weight_t
    )

    w_scales = wq["scales"]
    w_zeros = wq["zero_points"]

    if len(w_scales) == 1:
        w_scales = (
            w_scales * out_c
        )

    if len(w_zeros) == 1:
        w_zeros = (
            w_zeros * out_c
        )

    if len(w_scales) != out_c:
        raise RuntimeError(
            f"Weight scale count {len(w_scales)} "
            f"!= Cout {out_c}"
        )

    if len(w_zeros) != out_c:
        raise RuntimeError(
            f"Weight zero count {len(w_zeros)} "
            f"!= Cout {out_c}"
        )

    multipliers = []
    shifts = []

    for oc in range(out_c):
        real_multiplier = (
            input_scale
            * w_scales[oc]
            / output_scale
        )

        m, s = quantize_multiplier(
            real_multiplier
        )

        multipliers.append(m)
        shifts.append(s)

    act_min, act_max = activation_bounds(
        output_t,
        fused_relu
    )

    out = np.empty(
        (1, out_h, out_w, out_c),
        dtype=output_t["dtype"]
    )

    for oy in range(out_h):
        for ox in range(out_w):
            for oc in range(out_c):
                acc = (
                    int(bias[oc])
                    if bias is not None
                    else 0
                )

                wzp = int(
                    w_zeros[oc]
                )

                for ky in range(kh):
                    iy = (
                        oy * stride_h
                        + ky
                        - pad_top
                    )

                    if iy < 0 or iy >= in_h:
                        continue

                    for kx in range(kw):
                        ix = (
                            ox * stride_w
                            + kx
                            - pad_left
                        )

                        if ix < 0 or ix >= in_w:
                            continue

                        for ic in range(in_c):
                            xv = (
                                int(
                                    x[0, iy, ix, ic]
                                )
                                - input_zero
                            )

                            wv = (
                                int(
                                    w[oc, ky, kx, ic]
                                )
                                - wzp
                            )

                            acc += xv * wv

                acc = clamp_int32(acc)

                scaled = (
                    multiply_by_quantized_multiplier(
                        acc,
                        multipliers[oc],
                        shifts[oc]
                    )
                )

                scaled += output_zero

                scaled = max(
                    act_min,
                    min(act_max, scaled)
                )

                out[
                    0, oy, ox, oc
                ] = scaled

    return out


# ============================================================
# Quantized ADD
# ============================================================

def quantized_add_int(
    a,
    b,
    a_t,
    b_t,
    out_t,
    fused_relu
):
    """
    TFLite reference quantized ADD algorithm.
    Uses the standard left_shift = 20 formulation.
    """
    a = np.asarray(a)
    b = np.asarray(b)

    if a.shape != b.shape:
        raise RuntimeError(
            f"ADD shape mismatch: {a.shape} vs {b.shape}"
        )

    a_scale = single_scale(a_t)
    b_scale = single_scale(b_t)
    out_scale = single_scale(out_t)

    a_zero = single_zero(a_t)
    b_zero = single_zero(b_t)
    out_zero = single_zero(out_t)

    left_shift = 20

    twice_max_input_scale = (
        2.0
        * max(a_scale, b_scale)
    )

    real_a_multiplier = (
        a_scale
        / twice_max_input_scale
    )

    real_b_multiplier = (
        b_scale
        / twice_max_input_scale
    )

    real_out_multiplier = (
        twice_max_input_scale
        / (
            (1 << left_shift)
            * out_scale
        )
    )

    a_mult, a_shift = (
        quantize_multiplier(
            real_a_multiplier
        )
    )

    b_mult, b_shift = (
        quantize_multiplier(
            real_b_multiplier
        )
    )

    out_mult, out_shift = (
        quantize_multiplier(
            real_out_multiplier
        )
    )

    act_min, act_max = (
        activation_bounds(
            out_t,
            fused_relu
        )
    )

    flat_a = a.reshape(-1)
    flat_b = b.reshape(-1)

    flat_out = np.empty(
        flat_a.shape,
        dtype=out_t["dtype"]
    )

    for i in range(flat_a.size):
        av = (
            int(flat_a[i])
            - a_zero
        )

        bv = (
            int(flat_b[i])
            - b_zero
        )

        av = av * (
            1 << left_shift
        )

        bv = bv * (
            1 << left_shift
        )

        av = multiply_by_quantized_multiplier(
            clamp_int32(av),
            a_mult,
            a_shift
        )

        bv = multiply_by_quantized_multiplier(
            clamp_int32(bv),
            b_mult,
            b_shift
        )

        raw_sum = clamp_int32(
            av + bv
        )

        raw_out = (
            multiply_by_quantized_multiplier(
                raw_sum,
                out_mult,
                out_shift
            )
        )

        raw_out += out_zero

        raw_out = max(
            act_min,
            min(act_max, raw_out)
        )

        flat_out[i] = raw_out

    return flat_out.reshape(
        a.shape
    )


# ============================================================
# Elementwise MINIMUM / RELU
# ============================================================

def minimum_int(a, b):
    return np.minimum(a, b)


def relu_int(x, tensor_detail):
    zero = single_zero(
        tensor_detail
    )

    lo, hi = dtype_range(
        tensor_detail["dtype"]
    )

    q_zero = max(
        lo,
        min(hi, zero)
    )

    return np.maximum(
        x,
        q_zero
    ).astype(
        tensor_detail["dtype"]
    )


# ============================================================
# Comparison / Golden export
# ============================================================

def compare_arrays(name, custom, reference):
    custom = np.asarray(custom)
    reference = np.asarray(reference)

    if custom.shape != reference.shape:
        return {
            "name": name,
            "shape_match": False,
            "custom_shape": list(
                custom.shape
            ),
            "reference_shape": list(
                reference.shape
            ),
            "mismatch_count": -1,
            "max_abs_diff": -1,
        }

    diff = (
        custom.astype(np.int64)
        - reference.astype(np.int64)
    )

    mismatch = int(
        np.count_nonzero(diff)
    )

    max_abs = int(
        np.max(
            np.abs(diff)
        )
    ) if diff.size else 0

    mean_abs = float(
        np.mean(
            np.abs(diff)
        )
    ) if diff.size else 0.0

    return {
        "name": name,
        "shape_match": True,
        "shape": list(
            custom.shape
        ),
        "mismatch_count": mismatch,
        "element_count": int(
            custom.size
        ),
        "max_abs_diff": max_abs,
        "mean_abs_diff": mean_abs,
        "exact_match": bool(
            mismatch == 0
        ),
    }


def write_mem(path, arr):
    arr = np.asarray(arr)
    flat = arr.reshape(-1)

    if arr.dtype == np.uint8:
        width = 2
        mask = 0xFF
    elif arr.dtype == np.int8:
        width = 2
        mask = 0xFF
    elif arr.dtype == np.int32:
        width = 8
        mask = 0xFFFFFFFF
    else:
        # Golden operator tensors should be integer.
        # Fall back to 32-bit representation.
        width = 8
        mask = 0xFFFFFFFF

    with open(
        path,
        "w",
        encoding="utf-8"
    ) as f:
        for value in flat:
            u = int(value) & mask
            f.write(
                f"{u:0{width}X}\n"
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
        "--sample-index",
        type=int,
        default=0
    )

    ap.add_argument(
        "--output",
        default=(
            "zone_cnn_v2_int8_final/"
            "fpga_model/golden_single_rounding"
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

    # --------------------------------------------------------
    # Interpreter preserving intermediate tensors
    # --------------------------------------------------------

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

    ops = interpreter._get_ops_details()

    inputs = (
        interpreter.get_input_details()
    )

    outputs = (
        interpreter.get_output_details()
    )

    model_input_t = inputs[0]
    model_output_t = outputs[0]

    # --------------------------------------------------------
    # Load one FP32 zone feature sample
    # --------------------------------------------------------

    data = np.load(
        args.cache
    )

    x_test = (
        data["x_test"]
        .astype(np.float32)
    )

    if (
        args.sample_index < 0
        or args.sample_index >= len(x_test)
    ):
        raise RuntimeError(
            f"sample-index {args.sample_index} "
            f"outside 0..{len(x_test)-1}"
        )

    x_float = x_test[
        args.sample_index:
        args.sample_index + 1
    ]

    model_input = (
        quantize_float_to_tensor(
            x_float,
            model_input_t
        )
    )

    interpreter.set_tensor(
        model_input_t["index"],
        model_input
    )

    interpreter.invoke()

    # --------------------------------------------------------
    # TFLite reference tensors
    # --------------------------------------------------------

    tflite_tensors = {}

    for t in tensor_details:
        idx = int(t["index"])

        try:
            tflite_tensors[idx] = (
                interpreter.get_tensor(idx)
            )
        except Exception:
            # Some temporary tensors may not be readable.
            pass

    # --------------------------------------------------------
    # Custom integer graph
    # --------------------------------------------------------

    custom_tensors = {
        int(model_input_t["index"]):
            model_input.copy()
    }

    comparisons = []

    print("=" * 100)
    print("Adaptive Zone CNN V2 - Bit Accurate INT8 Reference")
    print("=" * 100)
    print("Model       :", args.model)
    print("Cache       :", args.cache)
    print("Sample      :", args.sample_index)
    print("Input shape :", model_input.shape)
    print("Input dtype :", model_input.dtype)
    print("=" * 100)

    for op_index, op in enumerate(ops):
        op_name = op["op_name"]

        if op_name == "DELEGATE":
            # Not a real frozen-model operator.
            continue

        input_indices = [
            int(v)
            for v in op["inputs"]
            if int(v) >= 0
        ]

        output_indices = [
            int(v)
            for v in op["outputs"]
            if int(v) >= 0
        ]

        if len(output_indices) != 1:
            raise RuntimeError(
                f"OP{op_index} {op_name}: "
                f"expected one output, got {output_indices}"
            )

        out_idx = output_indices[0]
        out_t = tensor_by_idx[
            out_idx
        ]

        # ----------------------------------------------------
        # Fetch an input tensor.
        # Runtime-produced tensors come from custom_tensors.
        # Constant model tensors come directly from interpreter.
        # ----------------------------------------------------

        def get_input_tensor(idx):
            if idx in custom_tensors:
                return custom_tensors[idx]

            # Constant tensor: weights, bias, scalar constant...
            return interpreter.get_tensor(idx)

        # ----------------------------------------------------
        # Execute
        # ----------------------------------------------------

        if op_name == "QUANTIZE":
            in_idx = input_indices[0]
            in_t = tensor_by_idx[
                in_idx
            ]

            x = get_input_tensor(
                in_idx
            )

            result = (
                requantize_integer_tensor(
                    x,
                    in_t,
                    out_t
                )
            )

        elif op_name == "CONV_2D":
            if len(input_indices) < 2:
                raise RuntimeError(
                    f"OP{op_index}: malformed CONV_2D"
                )

            act_idx = input_indices[0]
            weight_idx = input_indices[1]

            bias_idx = (
                input_indices[2]
                if len(input_indices) >= 3
                else None
            )

            act_t = tensor_by_idx[
                act_idx
            ]

            weight_t = tensor_by_idx[
                weight_idx
            ]

            x = get_input_tensor(
                act_idx
            )

            weight = interpreter.get_tensor(
                weight_idx
            )

            bias = (
                interpreter.get_tensor(
                    bias_idx
                )
                if bias_idx is not None
                else None
            )

            fused_relu = infer_fused_relu(
                op_index,
                out_t["name"]
            )

            result = conv2d_same_int(
                x,
                weight,
                bias,
                act_t,
                weight_t,
                out_t,
                fused_relu
            )

        elif op_name == "ADD":
            if len(input_indices) != 2:
                raise RuntimeError(
                    f"OP{op_index}: ADD expected 2 inputs"
                )

            a_idx, b_idx = (
                input_indices
            )

            a_t = tensor_by_idx[
                a_idx
            ]

            b_t = tensor_by_idx[
                b_idx
            ]

            a = get_input_tensor(
                a_idx
            )

            b = get_input_tensor(
                b_idx
            )

            fused_relu = infer_fused_relu(
                op_index,
                out_t["name"]
            )

            result = quantized_add_int(
                a,
                b,
                a_t,
                b_t,
                out_t,
                fused_relu
            )

        elif op_name == "MINIMUM":
            if len(input_indices) != 2:
                raise RuntimeError(
                    f"OP{op_index}: MINIMUM expected 2 inputs"
                )

            a = get_input_tensor(
                input_indices[0]
            )

            b = get_input_tensor(
                input_indices[1]
            )

            result = minimum_int(
                a,
                b
            ).astype(
                out_t["dtype"]
            )

        elif op_name == "RELU":
            in_idx = input_indices[0]

            x = get_input_tensor(
                in_idx
            )

            result = relu_int(
                x,
                out_t
            )

        else:
            raise NotImplementedError(
                f"Unsupported real model operator "
                f"OP{op_index}: {op_name}"
            )

        custom_tensors[out_idx] = result

        # ----------------------------------------------------
        # Compare against preserved TFLite tensor
        # ----------------------------------------------------

        if out_idx not in tflite_tensors:
            print(
                f"OP{op_index:02d} "
                f"{op_name:<12} "
                f"tensor={out_idx:<3} "
                f"REFERENCE UNAVAILABLE"
            )
            continue

        reference = tflite_tensors[
            out_idx
        ]

        cmp = compare_arrays(
            f"OP{op_index}_{op_name}",
            result,
            reference
        )

        cmp.update({
            "op_index": op_index,
            "op_name": op_name,
            "tensor_index": out_idx,
            "tensor_name": out_t["name"],
            "dtype": str(
                out_t["dtype"]
            ),
        })

        comparisons.append(
            cmp
        )

        print(
            f"OP{op_index:02d} "
            f"{op_name:<12} "
            f"tensor={out_idx:<3} "
            f"shape={str(tuple(result.shape)):<18} "
            f"mismatch={cmp['mismatch_count']:<6} "
            f"max_diff={cmp['max_abs_diff']:<3} "
            f"{'PASS' if cmp['exact_match'] else 'FAIL'}"
        )

        # ----------------------------------------------------
        # Export TFLite Golden + custom output
        # ----------------------------------------------------

        prefix = (
            f"op{op_index:02d}_"
            f"{op_name.lower()}_"
            f"tensor{out_idx}"
        )

        np.save(
            output_dir /
            f"{prefix}_tflite.npy",
            reference
        )

        np.save(
            output_dir /
            f"{prefix}_custom.npy",
            result
        )

        write_mem(
            output_dir /
            f"{prefix}_tflite.mem",
            reference
        )

        write_mem(
            output_dir /
            f"{prefix}_custom.mem",
            result
        )

    # --------------------------------------------------------
    # Final output comparison
    # --------------------------------------------------------

    final_idx = int(
        model_output_t["index"]
    )

    custom_final = (
        custom_tensors[
            final_idx
        ]
    )

    tflite_final = (
        interpreter.get_tensor(
            final_idx
        )
    )

    final_cmp = compare_arrays(
        "FINAL_OUTPUT",
        custom_final,
        tflite_final
    )

    print()
    print("=" * 100)
    print("FINAL OUTPUT")
    print("=" * 100)
    print(
        "Mismatch count :",
        final_cmp[
            "mismatch_count"
        ]
    )
    print(
        "Max abs diff   :",
        final_cmp[
            "max_abs_diff"
        ]
    )
    print(
        "Exact match    :",
        final_cmp[
            "exact_match"
        ]
    )

    # --------------------------------------------------------
    # Summary
    # --------------------------------------------------------

    total_mismatch = sum(
        max(
            0,
            int(c["mismatch_count"])
        )
        for c in comparisons
    )

    failed_ops = [
        int(c["op_index"])
        for c in comparisons
        if not c["exact_match"]
    ]

    summary = {
        "sample_index":
            args.sample_index,
        "compared_operator_count":
            len(comparisons),
        "total_mismatch_count":
            int(total_mismatch),
        "failed_ops":
            failed_ops,
        "all_operator_tensors_exact":
            bool(
                len(failed_ops) == 0
            ),
        "final_output":
            final_cmp,
    }

    (
        output_dir /
        "bitaccurate_summary.json"
    ).write_text(
        json.dumps(
            summary,
            indent=2
        ),
        encoding="utf-8"
    )

    if comparisons:
        fields = [
            "op_index",
            "op_name",
            "tensor_index",
            "tensor_name",
            "dtype",
            "shape_match",
            "mismatch_count",
            "element_count",
            "max_abs_diff",
            "mean_abs_diff",
            "exact_match",
        ]

        with open(
            output_dir /
            "layer_comparison.csv",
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
            writer.writerows(
                comparisons
            )

    np.save(
        output_dir /
        "model_input_uint8.npy",
        model_input
    )

    write_mem(
        output_dir /
        "model_input_uint8.mem",
        model_input
    )

    np.save(
        output_dir /
        "final_output_uint8.npy",
        tflite_final
    )

    write_mem(
        output_dir /
        "final_output_uint8.mem",
        tflite_final
    )

    print()
    print("Golden output directory:")
    print(output_dir)
    print("=" * 100)

    if (
        final_cmp["exact_match"]
        and not failed_ops
    ):
        print(
            "BIT-ACCURATE RESULT: PASS"
        )
    else:
        print(
            "BIT-ACCURATE RESULT: NOT YET EXACT"
        )
        print(
            "Upload layer_comparison.csv and "
            "bitaccurate_summary.json so the first "
            "diverging operator can be corrected."
        )


if __name__ == "__main__":
    main()
