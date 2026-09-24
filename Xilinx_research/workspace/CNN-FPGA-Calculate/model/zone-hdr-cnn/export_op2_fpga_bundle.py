#!/usr/bin/env python3
# -*- coding: utf-8 -*-

"""
Export OP2 (Conv1) from the frozen INT8 TFLite model for FPGA RTL simulation.

Frozen OP2 architecture:

    Input  : [1, 8, 24, 3]
    Conv2D : 3x3
    Cin    : 3
    Cout   : 8
    Stride : 1
    Padding: SAME
    Fused  : ReLU
    Output : [1, 8, 24, 8]

Generated FPGA files:

    op002_weights.mem
    op002_bias.mem
    op002_multiplier.mem
    op002_shift.mem
    op002_input.mem
    op002_output_golden.mem
    op002_config.vh
"""

import argparse
import math
from pathlib import Path

import numpy as np
import tensorflow as tf


# ============================================================
# Utilities
# ============================================================

def to_unsigned(value, bits):
    return int(value) & ((1 << bits) - 1)


def write_int8_mem(path, values):
    values = np.asarray(values).reshape(-1)

    with path.open("w", encoding="ascii") as f:
        for value in values:
            f.write(
                f"{to_unsigned(int(value), 8):02X}\n"
            )


def write_int32_mem(path, values):
    values = np.asarray(values).reshape(-1)

    with path.open("w", encoding="ascii") as f:
        for value in values:
            f.write(
                f"{to_unsigned(int(value), 32):08X}\n"
            )


def write_shift_mem(path, values):
    values = np.asarray(values).reshape(-1)

    with path.open("w", encoding="ascii") as f:
        for value in values:
            f.write(
                f"{to_unsigned(int(value), 8):02X}\n"
            )


# ============================================================
# TFLite multiplier conversion
#
# Same quantize_multiplier convention already used by our
# BUILTIN_REF integer reference.
# ============================================================

def quantize_multiplier(real_multiplier):
    if real_multiplier == 0.0:
        return 0, 0

    significand, shift = math.frexp(
        float(real_multiplier)
    )

    q_fixed = int(
        math.floor(
            significand * (1 << 31) + 0.5
        )
    )

    if q_fixed == (1 << 31):
        q_fixed //= 2
        shift += 1

    if shift < -31:
        return 0, 0

    if shift > 30:
        raise RuntimeError(
            f"Invalid multiplier shift: {shift}"
        )

    return int(q_fixed), int(shift)


# ============================================================
# Tensor helpers
# ============================================================

def find_tensor_detail(details, tensor_index):
    for detail in details:
        if int(detail["index"]) == int(tensor_index):
            return detail

    raise KeyError(
        f"Tensor {tensor_index} not found"
    )


def get_per_tensor_quant(detail):
    scale, zero_point = detail["quantization"]

    if float(scale) == 0.0:
        raise RuntimeError(
            f"Tensor has scale=0: {detail['name']}"
        )

    return float(scale), int(zero_point)


def get_weight_scales(detail):
    q = detail["quantization_parameters"]

    scales = np.asarray(
        q["scales"],
        dtype=np.float64
    )

    zero_points = np.asarray(
        q["zero_points"],
        dtype=np.int64
    )

    quantized_dimension = int(
        q["quantized_dimension"]
    )

    if scales.size == 0:
        raise RuntimeError(
            "Weight tensor has no quantization scales"
        )

    return (
        scales,
        zero_points,
        quantized_dimension
    )


# ============================================================
# Quantize TFLite external model input
# ============================================================

def quantize_external_input(x, input_detail):
    scale, zero_point = (
        input_detail["quantization"]
    )

    scale = float(scale)
    zero_point = int(zero_point)

    dtype = input_detail["dtype"]

    if scale == 0.0:
        raise RuntimeError(
            "External input tensor scale is zero"
        )

    q = np.round(
        np.asarray(x, dtype=np.float32)
        / scale
        + zero_point
    )

    info = np.iinfo(dtype)

    q = np.clip(
        q,
        info.min,
        info.max
    )

    return q.astype(dtype)


# ============================================================
# Main
# ============================================================

def main():

    parser = argparse.ArgumentParser()

    parser.add_argument(
        "--model",
        default=(
            "zone_cnn_v2_int8_final/"
            "zone_cnn_v2_int8.tflite"
        )
    )

    parser.add_argument(
        "--cache",
        default=(
            "model/zone_cnn_v1/"
            "zone_dataset_cache.npz"
        )
    )

    parser.add_argument(
        "--sample",
        type=int,
        default=0
    )

    parser.add_argument(
        "--op-index",
        type=int,
        default=2
    )

    parser.add_argument(
        "--output-dir",
        default=(
            "zone_cnn_v2_int8_final/"
            "fpga_model/op002"
        )
    )

    args = parser.parse_args()

    output_dir = Path(
        args.output_dir
    )

    output_dir.mkdir(
        parents=True,
        exist_ok=True
    )

    # ========================================================
    # Load BUILTIN_REF interpreter
    #
    # preserve_all_tensors=True is essential because we need
    # OP2 internal input/output tensors.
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
    # Locate OP2
    # ========================================================

    op_index = args.op_index

    if op_index >= len(ops):
        raise RuntimeError(
            f"OP index {op_index} out of range. "
            f"Model only has {len(ops)} operators."
        )

    op = ops[op_index]

    print(
        "=" * 100
    )

    print(
        f"EXPORTING OP{op_index}"
    )

    print(
        "=" * 100
    )

    print(
        "Operator name :",
        op["op_name"]
    )

    if op["op_name"] != "CONV_2D":
        raise RuntimeError(
            f"OP{op_index} is {op['op_name']}, "
            "expected CONV_2D"
        )

    op_inputs = list(
        op["inputs"]
    )

    op_outputs = list(
        op["outputs"]
    )

    if len(op_inputs) < 3:
        raise RuntimeError(
            "CONV_2D should contain activation, "
            "weight and bias inputs"
        )

    activation_tensor_index = int(
        op_inputs[0]
    )

    weight_tensor_index = int(
        op_inputs[1]
    )

    bias_tensor_index = int(
        op_inputs[2]
    )

    output_tensor_index = int(
        op_outputs[0]
    )

    activation_detail = find_tensor_detail(
        tensor_details,
        activation_tensor_index
    )

    weight_detail = find_tensor_detail(
        tensor_details,
        weight_tensor_index
    )

    bias_detail = find_tensor_detail(
        tensor_details,
        bias_tensor_index
    )

    output_detail = find_tensor_detail(
        tensor_details,
        output_tensor_index
    )

    # ========================================================
    # Quantization information
    # ========================================================

    input_scale, input_zero_point = (
        get_per_tensor_quant(
            activation_detail
        )
    )

    output_scale, output_zero_point = (
        get_per_tensor_quant(
            output_detail
        )
    )

    (
        weight_scales,
        weight_zero_points,
        weight_quantized_dimension
    ) = get_weight_scales(
        weight_detail
    )

    # ========================================================
    # Shape
    # ========================================================

    input_shape = list(
        map(
            int,
            activation_detail["shape"]
        )
    )

    weight_shape = list(
        map(
            int,
            weight_detail["shape"]
        )
    )

    output_shape = list(
        map(
            int,
            output_detail["shape"]
        )
    )

    print()
    print(
        "Activation tensor :",
        activation_tensor_index,
        activation_detail["name"]
    )

    print(
        "Weight tensor     :",
        weight_tensor_index,
        weight_detail["name"]
    )

    print(
        "Bias tensor       :",
        bias_tensor_index,
        bias_detail["name"]
    )

    print(
        "Output tensor     :",
        output_tensor_index,
        output_detail["name"]
    )

    print()

    print(
        "Input shape       :",
        input_shape
    )

    print(
        "Weight shape      :",
        weight_shape
    )

    print(
        "Output shape      :",
        output_shape
    )

    # ========================================================
    # Verify frozen OP2 layout
    #
    # TFLite Conv2D weight layout:
    #
    # [O, H, W, I]
    #
    # which is exactly the FPGA OHWI layout we froze earlier.
    # ========================================================

    if len(weight_shape) != 4:
        raise RuntimeError(
            "Expected 4-D Conv2D weight"
        )

    cout = weight_shape[0]
    kernel_h = weight_shape[1]
    kernel_w = weight_shape[2]
    cin = weight_shape[3]

    input_h = input_shape[1]
    input_w = input_shape[2]
    input_c = input_shape[3]

    output_h = output_shape[1]
    output_w = output_shape[2]
    output_c = output_shape[3]

    if cin != input_c:
        raise RuntimeError(
            f"Weight Cin={cin} != "
            f"activation C={input_c}"
        )

    if cout != output_c:
        raise RuntimeError(
            f"Weight Cout={cout} != "
            f"output C={output_c}"
        )

    # ========================================================
    # Weight quantization sanity
    # ========================================================

    if weight_scales.size not in (1, cout):
        raise RuntimeError(
            f"Unexpected number of weight scales: "
            f"{weight_scales.size}"
        )

    if weight_zero_points.size not in (
        1,
        cout
    ):
        raise RuntimeError(
            "Unexpected weight zero point count"
        )

    if np.any(weight_zero_points != 0):
        raise RuntimeError(
            "This FPGA Conv engine currently expects "
            "symmetric INT8 Conv weights with zero point 0."
        )

    print()
    print(
        "Input scale       :",
        input_scale
    )

    print(
        "Input zero point  :",
        input_zero_point
    )

    print(
        "Output scale      :",
        output_scale
    )

    print(
        "Output zero point :",
        output_zero_point
    )

    print(
        "Weight qdim       :",
        weight_quantized_dimension
    )

    print(
        "Weight scales     :",
        weight_scales
    )

    print(
        "Weight zero pts   :",
        weight_zero_points
    )

    # ========================================================
    # Generate per-output-channel requantization parameters
    #
    # real_multiplier[oc]
    #
    #   = input_scale
    #     * weight_scale[oc]
    #     / output_scale
    #
    # accumulator is:
    #
    #   bias +
    #   Σ (
    #       (input_q - input_zp)
    #       * weight_q
    #     )
    #
    # Weight zero-point = 0.
    # ========================================================

    multipliers = []
    shifts = []
    real_multipliers = []

    for oc in range(cout):

        if weight_scales.size == 1:
            weight_scale = float(
                weight_scales[0]
            )
        else:
            weight_scale = float(
                weight_scales[oc]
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

        real_multipliers.append(
            real_multiplier
        )

        multipliers.append(
            multiplier
        )

        shifts.append(
            shift
        )

    multipliers = np.asarray(
        multipliers,
        dtype=np.int64
    )

    shifts = np.asarray(
        shifts,
        dtype=np.int64
    )

    print()
    print(
        "Per-channel requantization:"
    )

    for oc in range(cout):
        print(
            f"  OC{oc:02d}: "
            f"real={real_multipliers[oc]:.12e} "
            f"mult={multipliers[oc]} "
            f"shift={shifts[oc]}"
        )

    # ========================================================
    # Activation clamp
    #
    # Frozen OP2 is Conv3x3 + fused ReLU.
    #
    # Quantized representation of real zero:
    #
    # q(0) = output_zero_point
    #
    # Therefore ReLU minimum:
    #
    # max(dtype_min, output_zero_point)
    # ========================================================

    output_dtype = output_detail["dtype"]

    output_info = np.iinfo(
        output_dtype
    )

    activation_min = max(
        int(output_info.min),
        int(output_zero_point)
    )

    activation_max = int(
        output_info.max
    )

    print()
    print(
        "Activation min     :",
        activation_min
    )

    print(
        "Activation max     :",
        activation_max
    )

    # ========================================================
    # Load x_test and run sample through BUILTIN_REF
    # ========================================================

    cache = np.load(
        args.cache
    )

    if "x_test" not in cache:
        raise RuntimeError(
            f"{args.cache} does not contain x_test"
        )

    x_test = cache["x_test"]

    sample_index = args.sample

    if (
        sample_index < 0
        or sample_index >= len(x_test)
    ):
        raise RuntimeError(
            f"Invalid sample index {sample_index}"
        )

    x = x_test[
        sample_index:
        sample_index + 1
    ]

    external_q = quantize_external_input(
        x,
        input_detail
    )

    interpreter.set_tensor(
        input_detail["index"],
        external_q
    )

    interpreter.invoke()

    # ========================================================
    # Retrieve actual internal OP2 tensors.
    #
    # IMPORTANT:
    # Do not recreate OP2 input from floating point here.
    #
    # We directly read the tensor feeding OP2 from BUILTIN_REF.
    # ========================================================

    op2_input = interpreter.get_tensor(
        activation_tensor_index
    )

    op2_output = interpreter.get_tensor(
        output_tensor_index
    )

    weights = interpreter.get_tensor(
        weight_tensor_index
    )

    biases = interpreter.get_tensor(
        bias_tensor_index
    )

    print()
    print(
        "Runtime OP2 input shape  :",
        op2_input.shape
    )

    print(
        "Runtime OP2 output shape :",
        op2_output.shape
    )

    print(
        "Runtime weight shape     :",
        weights.shape
    )

    print(
        "Runtime bias shape       :",
        biases.shape
    )

    print(
        "Input dtype              :",
        op2_input.dtype
    )

    print(
        "Weight dtype             :",
        weights.dtype
    )

    print(
        "Bias dtype               :",
        biases.dtype
    )

    print(
        "Output dtype             :",
        op2_output.dtype
    )

    # ========================================================
    # Sanity checks
    # ========================================================

    if weights.dtype != np.int8:
        raise RuntimeError(
            f"Expected INT8 weights, got "
            f"{weights.dtype}"
        )

    if biases.dtype != np.int32:
        raise RuntimeError(
            f"Expected INT32 bias, got "
            f"{biases.dtype}"
        )

    if op2_input.dtype != np.int8:
        raise RuntimeError(
            f"Expected OP2 input INT8, got "
            f"{op2_input.dtype}"
        )

    if op2_output.dtype != np.int8:
        raise RuntimeError(
            f"Expected OP2 output INT8, got "
            f"{op2_output.dtype}"
        )

    expected_input_size = (
        input_h
        * input_w
        * input_c
    )

    expected_output_size = (
        output_h
        * output_w
        * output_c
    )

    expected_weight_size = (
        cout
        * kernel_h
        * kernel_w
        * cin
    )

    if op2_input.size != expected_input_size:
        raise RuntimeError(
            "Unexpected OP2 input element count"
        )

    if op2_output.size != expected_output_size:
        raise RuntimeError(
            "Unexpected OP2 output element count"
        )

    if weights.size != expected_weight_size:
        raise RuntimeError(
            "Unexpected OP2 weight count"
        )

    if biases.size != cout:
        raise RuntimeError(
            "Unexpected OP2 bias count"
        )

    # ========================================================
    # Export memories
    #
    # NumPy C-order flattening preserves:
    #
    # Input:
    #   NHWC
    #
    # Weight:
    #   OHWI
    #
    # Output:
    #   NHWC
    # ========================================================

    weights_file = (
        output_dir
        / "op002_weights.mem"
    )

    bias_file = (
        output_dir
        / "op002_bias.mem"
    )

    multiplier_file = (
        output_dir
        / "op002_multiplier.mem"
    )

    shift_file = (
        output_dir
        / "op002_shift.mem"
    )

    input_file = (
        output_dir
        / "op002_input.mem"
    )

    output_file = (
        output_dir
        / "op002_output_golden.mem"
    )

    config_file = (
        output_dir
        / "op002_config.vh"
    )

    write_int8_mem(
        weights_file,
        weights
    )

    write_int32_mem(
        bias_file,
        biases
    )

    write_int32_mem(
        multiplier_file,
        multipliers
    )

    write_shift_mem(
        shift_file,
        shifts
    )

    write_int8_mem(
        input_file,
        op2_input
    )

    write_int8_mem(
        output_file,
        op2_output
    )

    # ========================================================
    # Export Verilog configuration
    # ========================================================

    with config_file.open(
        "w",
        encoding="ascii"
    ) as f:

        f.write(
            "`ifndef OP002_CONFIG_VH\n"
        )

        f.write(
            "`define OP002_CONFIG_VH\n\n"
        )

        f.write(
            "// Auto-generated by "
            "export_op2_fpga_bundle.py\n\n"
        )

        f.write(
            f"`define OP2_INPUT_H "
            f"{input_h}\n"
        )

        f.write(
            f"`define OP2_INPUT_W "
            f"{input_w}\n"
        )

        f.write(
            f"`define OP2_INPUT_C "
            f"{input_c}\n\n"
        )

        f.write(
            f"`define OP2_OUTPUT_H "
            f"{output_h}\n"
        )

        f.write(
            f"`define OP2_OUTPUT_W "
            f"{output_w}\n"
        )

        f.write(
            f"`define OP2_OUTPUT_C "
            f"{output_c}\n\n"
        )

        f.write(
            f"`define OP2_KERNEL_H "
            f"{kernel_h}\n"
        )

        f.write(
            f"`define OP2_KERNEL_W "
            f"{kernel_w}\n\n"
        )

        f.write(
            "`define OP2_STRIDE_H 1\n"
        )

        f.write(
            "`define OP2_STRIDE_W 1\n\n"
        )

        f.write(
            f"`define OP2_INPUT_ZP "
            f"{input_zero_point}\n"
        )

        f.write(
            f"`define OP2_OUTPUT_ZP "
            f"{output_zero_point}\n\n"
        )

        f.write(
            f"`define OP2_ACT_MIN "
            f"{activation_min}\n"
        )

        f.write(
            f"`define OP2_ACT_MAX "
            f"{activation_max}\n\n"
        )

        f.write(
            f"`define OP2_INPUT_SIZE "
            f"{expected_input_size}\n"
        )

        f.write(
            f"`define OP2_OUTPUT_SIZE "
            f"{expected_output_size}\n"
        )

        f.write(
            f"`define OP2_WEIGHT_SIZE "
            f"{expected_weight_size}\n\n"
        )

        f.write(
            f"`define OP2_INPUT_TENSOR_INDEX "
            f"{activation_tensor_index}\n"
        )

        f.write(
            f"`define OP2_WEIGHT_TENSOR_INDEX "
            f"{weight_tensor_index}\n"
        )

        f.write(
            f"`define OP2_BIAS_TENSOR_INDEX "
            f"{bias_tensor_index}\n"
        )

        f.write(
            f"`define OP2_OUTPUT_TENSOR_INDEX "
            f"{output_tensor_index}\n\n"
        )

        f.write(
            "`endif\n"
        )

    # ========================================================
    # Report
    # ========================================================

    print()
    print(
        "=" * 100
    )

    print(
        "FPGA OP2 EXPORT COMPLETE"
    )

    print(
        "=" * 100
    )

    print(
        "Weight count     :",
        weights.size
    )

    print(
        "Bias count       :",
        biases.size
    )

    print(
        "Multiplier count :",
        len(multipliers)
    )

    print(
        "Shift count      :",
        len(shifts)
    )

    print(
        "Input count      :",
        op2_input.size
    )

    print(
        "Output count     :",
        op2_output.size
    )

    print()

    print(
        "Output directory :",
        output_dir
    )

    print()

    for p in (
        weights_file,
        bias_file,
        multiplier_file,
        shift_file,
        input_file,
        output_file,
        config_file
    ):
        print(
            "  ",
            p
        )

    print(
        "=" * 100
    )


if __name__ == "__main__":
    main()