#!/usr/bin/env python3
# -*- coding: utf-8 -*-

import argparse
import math
from pathlib import Path

import numpy as np
import tensorflow as tf


# ============================================================
# Frozen model Conv configuration
#
# activation:
#
# None = full INT8 range
# RELU = clamp minimum to quantized real zero
# ============================================================

CONV_OP_CONFIG = {
    1: {
        "name": "baseline",
        "activation": None,
    },

    2: {
        "name": "conv1",
        "activation": "RELU",
    },

    3: {
        "name": "res_conv1",
        "activation": "RELU",
    },

    4: {
        "name": "res_conv2",
        "activation": None,
    },

    6: {
        "name": "conv_reduce",
        "activation": "RELU",
    },

    7: {
        "name": "correction",
        "activation": None,
    },
}


# ============================================================
# Helpers
# ============================================================

def to_unsigned(value, bits):
    return int(value) & ((1 << bits) - 1)


def write_int8_mem(path, values):

    values = np.asarray(
        values
    ).reshape(-1)

    with path.open(
        "w",
        encoding="ascii"
    ) as f:

        for value in values:

            f.write(
                f"{to_unsigned(value, 8):02X}\n"
            )


def write_int32_mem(path, values):

    values = np.asarray(
        values
    ).reshape(-1)

    with path.open(
        "w",
        encoding="ascii"
    ) as f:

        for value in values:

            f.write(
                f"{to_unsigned(value, 32):08X}\n"
            )


def write_shift_mem(path, values):

    values = np.asarray(
        values
    ).reshape(-1)

    with path.open(
        "w",
        encoding="ascii"
    ) as f:

        for value in values:

            f.write(
                f"{to_unsigned(value, 8):02X}\n"
            )


# ============================================================
# TFLite QuantizeMultiplier
#
# Same implementation used by our frozen integer reference.
# ============================================================

def quantize_multiplier(real_multiplier):

    if real_multiplier == 0.0:
        return 0, 0

    significand, shift = math.frexp(
        float(real_multiplier)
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
            f"Invalid quantized shift={shift}"
        )

    return (
        int(q_fixed),
        int(shift)
    )


# ============================================================
# Tensor helpers
# ============================================================

def find_tensor(
    tensor_details,
    tensor_index
):

    for detail in tensor_details:

        if int(detail["index"]) == int(
            tensor_index
        ):
            return detail

    raise KeyError(
        f"Tensor {tensor_index} not found"
    )


def get_tensor_quant(detail):

    scale, zp = detail["quantization"]

    if float(scale) == 0.0:

        raise RuntimeError(
            f"Scale=0: {detail['name']}"
        )

    return (
        float(scale),
        int(zp)
    )


def get_weight_quant(detail):

    q = detail[
        "quantization_parameters"
    ]

    scales = np.asarray(
        q["scales"],
        dtype=np.float64
    )

    zero_points = np.asarray(
        q["zero_points"],
        dtype=np.int64
    )

    qdim = int(
        q["quantized_dimension"]
    )

    return (
        scales,
        zero_points,
        qdim
    )


def quantize_external_input(
    x,
    input_detail
):

    scale, zp = (
        input_detail["quantization"]
    )

    dtype = input_detail["dtype"]

    q = np.round(
        np.asarray(
            x,
            dtype=np.float32
        )
        /
        float(scale)
        +
        int(zp)
    )

    info = np.iinfo(
        dtype
    )

    return np.clip(
        q,
        info.min,
        info.max
    ).astype(
        dtype
    )


# ============================================================
# Export one Conv operator
# ============================================================

def export_conv(
    interpreter,
    tensor_details,
    ops,
    op_index,
    config,
    base_output_dir
):

    op = ops[
        op_index
    ]

    if op["op_name"] != "CONV_2D":

        raise RuntimeError(
            f"OP{op_index} expected CONV_2D, "
            f"got {op['op_name']}"
        )

    op_inputs = list(
        op["inputs"]
    )

    op_outputs = list(
        op["outputs"]
    )

    activation_idx = int(
        op_inputs[0]
    )

    weight_idx = int(
        op_inputs[1]
    )

    bias_idx = int(
        op_inputs[2]
    )

    output_idx = int(
        op_outputs[0]
    )

    input_detail = find_tensor(
        tensor_details,
        activation_idx
    )

    weight_detail = find_tensor(
        tensor_details,
        weight_idx
    )

    bias_detail = find_tensor(
        tensor_details,
        bias_idx
    )

    output_detail = find_tensor(
        tensor_details,
        output_idx
    )

    # ========================================================
    # Shapes
    # ========================================================

    input_shape = [
        int(x)
        for x in input_detail["shape"]
    ]

    weight_shape = [
        int(x)
        for x in weight_detail["shape"]
    ]

    output_shape = [
        int(x)
        for x in output_detail["shape"]
    ]

    # TFLite Conv2D weight = OHWI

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

    if input_c != cin:

        raise RuntimeError(
            f"OP{op_index}: Cin mismatch"
        )

    if output_c != cout:

        raise RuntimeError(
            f"OP{op_index}: Cout mismatch"
        )

    # ========================================================
    # Tensor quantization
    # ========================================================

    input_scale, input_zp = (
        get_tensor_quant(
            input_detail
        )
    )

    output_scale, output_zp = (
        get_tensor_quant(
            output_detail
        )
    )

    (
        weight_scales,
        weight_zps,
        weight_qdim
    ) = get_weight_quant(
        weight_detail
    )

    if np.any(
        weight_zps != 0
    ):

        raise RuntimeError(
            f"OP{op_index}: "
            "weight ZP != 0 unsupported"
        )

    if weight_scales.size not in (
        1,
        cout
    ):

        raise RuntimeError(
            f"OP{op_index}: unexpected "
            f"weight scales="
            f"{weight_scales.size}"
        )

    # ========================================================
    # Per-channel qparams
    # ========================================================

    multipliers = []
    shifts = []

    for oc in range(
        cout
    ):

        if weight_scales.size == 1:

            ws = float(
                weight_scales[0]
            )

        else:

            ws = float(
                weight_scales[oc]
            )

        real_multiplier = (
            input_scale
            *
            ws
            /
            output_scale
        )

        multiplier, shift = (
            quantize_multiplier(
                real_multiplier
            )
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

    # ========================================================
    # Activation clamp
    # ========================================================

    dtype_info = np.iinfo(
        output_detail["dtype"]
    )

    if config["activation"] == "RELU":

        activation_min = max(
            int(dtype_info.min),
            int(output_zp)
        )

        activation_max = int(
            dtype_info.max
        )

    else:

        activation_min = int(
            dtype_info.min
        )

        activation_max = int(
            dtype_info.max
        )

    # ========================================================
    # Get tensors after interpreter.invoke()
    # ========================================================

    input_tensor = interpreter.get_tensor(
        activation_idx
    )

    weight_tensor = interpreter.get_tensor(
        weight_idx
    )

    bias_tensor = interpreter.get_tensor(
        bias_idx
    )

    output_tensor = interpreter.get_tensor(
        output_idx
    )

    if input_tensor.dtype != np.int8:

        raise RuntimeError(
            f"OP{op_index}: input is "
            f"{input_tensor.dtype}, expected int8"
        )

    if weight_tensor.dtype != np.int8:

        raise RuntimeError(
            f"OP{op_index}: weight is "
            f"{weight_tensor.dtype}, expected int8"
        )

    if bias_tensor.dtype != np.int32:

        raise RuntimeError(
            f"OP{op_index}: bias is "
            f"{bias_tensor.dtype}, expected int32"
        )

    if output_tensor.dtype != np.int8:

        raise RuntimeError(
            f"OP{op_index}: output is "
            f"{output_tensor.dtype}, expected int8"
        )

    # ========================================================
    # Output directory
    # ========================================================

    op_tag = f"op{op_index:03d}"

    output_dir = (
        base_output_dir
        /
        op_tag
    )

    output_dir.mkdir(
        parents=True,
        exist_ok=True
    )

    # ========================================================
    # Files
    # ========================================================

    weight_file = (
        output_dir
        /
        f"{op_tag}_weights.mem"
    )

    bias_file = (
        output_dir
        /
        f"{op_tag}_bias.mem"
    )

    multiplier_file = (
        output_dir
        /
        f"{op_tag}_multiplier.mem"
    )

    shift_file = (
        output_dir
        /
        f"{op_tag}_shift.mem"
    )

    input_file = (
        output_dir
        /
        f"{op_tag}_input.mem"
    )

    output_file = (
        output_dir
        /
        f"{op_tag}_output_golden.mem"
    )

    config_file = (
        output_dir
        /
        f"{op_tag}_config.vh"
    )

    # ========================================================
    # Write memory files
    # ========================================================

    write_int8_mem(
        weight_file,
        weight_tensor
    )

    write_int32_mem(
        bias_file,
        bias_tensor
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
        input_tensor
    )

    write_int8_mem(
        output_file,
        output_tensor
    )

    # ========================================================
    # Verilog config
    # ========================================================

    macro = f"OP{op_index}"

    with config_file.open(
        "w",
        encoding="ascii"
    ) as f:

        guard = (
            f"{op_tag.upper()}_CONFIG_VH"
        )

        f.write(
            f"`ifndef {guard}\n"
        )

        f.write(
            f"`define {guard}\n\n"
        )

        f.write(
            f"// {config['name']}\n"
        )

        f.write(
            f"// TFLite OP{op_index}\n\n"
        )

        f.write(
            f"`define {macro}_INPUT_H "
            f"{input_h}\n"
        )

        f.write(
            f"`define {macro}_INPUT_W "
            f"{input_w}\n"
        )

        f.write(
            f"`define {macro}_INPUT_C "
            f"{input_c}\n\n"
        )

        f.write(
            f"`define {macro}_OUTPUT_H "
            f"{output_h}\n"
        )

        f.write(
            f"`define {macro}_OUTPUT_W "
            f"{output_w}\n"
        )

        f.write(
            f"`define {macro}_OUTPUT_C "
            f"{output_c}\n\n"
        )

        f.write(
            f"`define {macro}_KERNEL_H "
            f"{kernel_h}\n"
        )

        f.write(
            f"`define {macro}_KERNEL_W "
            f"{kernel_w}\n\n"
        )

        f.write(
            f"`define {macro}_INPUT_ZP "
            f"{input_zp}\n"
        )

        f.write(
            f"`define {macro}_OUTPUT_ZP "
            f"{output_zp}\n\n"
        )

        f.write(
            f"`define {macro}_ACT_MIN "
            f"{activation_min}\n"
        )

        f.write(
            f"`define {macro}_ACT_MAX "
            f"{activation_max}\n\n"
        )

        f.write(
            f"`define {macro}_INPUT_SIZE "
            f"{input_tensor.size}\n"
        )

        f.write(
            f"`define {macro}_OUTPUT_SIZE "
            f"{output_tensor.size}\n"
        )

        f.write(
            f"`define {macro}_WEIGHT_SIZE "
            f"{weight_tensor.size}\n\n"
        )

        f.write(
            f"`define {macro}_INPUT_TENSOR "
            f"{activation_idx}\n"
        )

        f.write(
            f"`define {macro}_WEIGHT_TENSOR "
            f"{weight_idx}\n"
        )

        f.write(
            f"`define {macro}_BIAS_TENSOR "
            f"{bias_idx}\n"
        )

        f.write(
            f"`define {macro}_OUTPUT_TENSOR "
            f"{output_idx}\n\n"
        )

        f.write(
            "`endif\n"
        )

    # ========================================================
    # Report
    # ========================================================

    print()
    print(
        "=" * 90
    )

    print(
        f"OP{op_index} "
        f"{config['name']}"
    )

    print(
        "=" * 90
    )

    print(
        "Input       :",
        input_shape,
        input_detail["name"]
    )

    print(
        "Weight      :",
        weight_shape,
        weight_detail["name"]
    )

    print(
        "Output      :",
        output_shape,
        output_detail["name"]
    )

    print(
        "Kernel      :",
        kernel_h,
        "x",
        kernel_w
    )

    print(
        "Cin/Cout    :",
        cin,
        "/",
        cout
    )

    print(
        "Input ZP    :",
        input_zp
    )

    print(
        "Output ZP   :",
        output_zp
    )

    print(
        "Activation  :",
        config["activation"]
    )

    print(
        "Clamp       :",
        activation_min,
        activation_max
    )

    print(
        "Weights     :",
        weight_tensor.size
    )

    print(
        "Bias        :",
        bias_tensor.size
    )

    print(
        "Input elems :",
        input_tensor.size
    )

    print(
        "Output elems:",
        output_tensor.size
    )

    print(
        "Weight Qdim :",
        weight_qdim
    )

    print(
        "QParams:"
    )

    for oc in range(
        cout
    ):

        print(
            f"  OC{oc}: "
            f"M={multipliers[oc]} "
            f"S={shifts[oc]}"
        )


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
        "--output-dir",
        default=(
            "zone_cnn_v2_int8_final/"
            "fpga_model"
        )
    )

    args = parser.parse_args()

    # ========================================================
    # BUILTIN_REF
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
    # Load sample
    # ========================================================

    cache = np.load(
        args.cache
    )

    x_test = cache[
        "x_test"
    ]

    if (
        args.sample < 0
        or
        args.sample >= len(x_test)
    ):

        raise RuntimeError(
            "Invalid sample index"
        )

    x = x_test[
        args.sample:
        args.sample + 1
    ]

    q_input = quantize_external_input(
        x,
        input_detail
    )

    interpreter.set_tensor(
        input_detail["index"],
        q_input
    )

    interpreter.invoke()

    output_dir = Path(
        args.output_dir
    )

    # ========================================================
    # Export every frozen Conv operator
    # ========================================================

    for op_index, config in (
        CONV_OP_CONFIG.items()
    ):

        export_conv(
            interpreter,
            tensor_details,
            ops,
            op_index,
            config,
            output_dir
        )

    print()
    print(
        "=" * 90
    )

    print(
        "ALL CONV FPGA BUNDLES EXPORTED"
    )

    print(
        "=" * 90
    )


if __name__ == "__main__":
    main()