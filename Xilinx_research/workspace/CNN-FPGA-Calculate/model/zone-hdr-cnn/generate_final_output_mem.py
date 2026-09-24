#!/usr/bin/env python3
# -*- coding: utf-8 -*-

import argparse
from pathlib import Path

import numpy as np
import tensorflow as tf


GRID_H = 8
GRID_W = 24
INPUT_C = 3

OUTPUT_C = 1

INPUT_SIZE = GRID_H * GRID_W * INPUT_C
OUTPUT_SIZE = GRID_H * GRID_W * OUTPUT_C


# ============================================================================
# Read INT8 .mem
#
# File format:
#
#   80
#   ff
#   7f
#   ...
#
# Each line is one 8-bit two's-complement value.
# ============================================================================

def read_int8_mem(path):

    path = Path(path)

    if not path.exists():
        raise FileNotFoundError(
            f"Input MEM not found: {path}"
        )

    values = []

    with open(
        path,
        "r",
        encoding="utf-8"
    ) as f:

        for line_num, line in enumerate(
            f,
            start=1
        ):

            line = line.strip()

            # Ignore empty lines
            if not line:
                continue

            # Optional comment support
            if line.startswith("#"):
                continue

            try:
                value = int(
                    line,
                    16
                )

            except ValueError as exc:

                raise ValueError(
                    f"Invalid hex at "
                    f"{path}:{line_num}: "
                    f"{line}"
                ) from exc

            if value < 0 or value > 0xFF:

                raise ValueError(
                    f"8-bit value out of range "
                    f"at line {line_num}: "
                    f"0x{value:x}"
                )

            # Convert unsigned byte representation
            # into signed INT8 numeric value.
            #
            # 0x00 ->    0
            # 0x7F ->  127
            # 0x80 -> -128
            # 0xFF ->   -1

            if value >= 0x80:
                value -= 0x100

            values.append(
                value
            )

    result = np.asarray(
        values,
        dtype=np.int8
    )

    return result


# ============================================================================
# Write UINT8 MEM
#
# One byte per line:
#
#   00
#   7f
#   ff
#
# ============================================================================

def write_uint8_mem(
    path,
    values
):

    path = Path(path)

    path.parent.mkdir(
        parents=True,
        exist_ok=True
    )

    values = np.asarray(
        values
    ).reshape(-1)

    if values.size != OUTPUT_SIZE:

        raise RuntimeError(
            f"Expected {OUTPUT_SIZE} output values, "
            f"got {values.size}"
        )

    with open(
        path,
        "w",
        encoding="utf-8"
    ) as f:

        for value in values:

            value = int(
                value
            )

            if value < 0 or value > 255:

                raise ValueError(
                    f"Output value outside UINT8: "
                    f"{value}"
                )

            f.write(
                f"{value:02x}\n"
            )


# ============================================================================
# TFLite interpreter
#
# Use BUILTIN_REF deliberately.
#
# This matches the frozen numerical Golden used during the FPGA CNN
# bit-exact verification.
# ============================================================================

def create_reference_interpreter(
    model_path
):

    model_path = Path(
        model_path
    )

    if not model_path.exists():

        raise FileNotFoundError(
            f"TFLite model not found: "
            f"{model_path}"
        )

    # TensorFlow versions expose the resolver enum here.
    try:

        resolver = (
            tf.lite.experimental
            .OpResolverType
            .BUILTIN_REF
        )

        interpreter = tf.lite.Interpreter(
            model_path=str(
                model_path
            ),
            experimental_op_resolver_type=resolver
        )

        print(
            "Interpreter  : TFLite BUILTIN_REF"
        )

    except Exception as exc:

        print()
        print(
            "[ERROR] Cannot create BUILTIN_REF interpreter."
        )

        print(
            "TensorFlow version:",
            tf.__version__
        )

        raise RuntimeError(
            "BUILTIN_REF is required for the "
            "frozen FPGA numerical Golden."
        ) from exc

    interpreter.allocate_tensors()

    return interpreter


# ============================================================================
# Main
# ============================================================================

def main():

    parser = argparse.ArgumentParser(
        description=(
            "Generate 192-byte final CNN output MEM "
            "from FPGA preprocessing INT8 features."
        )
    )

    parser.add_argument(
        "--model",
        default=(
            "zone_cnn_v2_int8_final/"
            "zone_cnn_v2_int8.tflite"
        ),
        help="Frozen INT8 TFLite model"
    )

    parser.add_argument(
        "--input",
        default=(
            "zone_cnn_v2_int8_final/"
            "fpga_model/"
            "preprocess_e2e_vectors/"
            "47x15/"
            "fpga_feature_int8.mem"
        ),
        help="576-value FPGA preprocessing INT8 MEM"
    )

    parser.add_argument(
        "--output",
        default=(
            "zone_cnn_v2_int8_final/"
            "fpga_model/"
            "preprocess_cnn_e2e_vectors/"
            "47x15/"
            "final_output_u8.mem"
        ),
        help="Output 192-value UINT8 MEM"
    )

    parser.add_argument(
        "--dump-npy",
        action="store_true",
        help="Also save input/output NPY files"
    )

    args = parser.parse_args()


    # ========================================================================
    # Header
    # ========================================================================

    print(
        "=" * 90
    )

    print(
        "GENERATE FINAL CNN OUTPUT MEM"
    )

    print(
        "=" * 90
    )

    print(
        "TensorFlow   :",
        tf.__version__
    )

    print(
        "Model        :",
        args.model
    )

    print(
        "Input MEM    :",
        args.input
    )

    print(
        "Output MEM   :",
        args.output
    )

    print(
        "=" * 90
    )


    # ========================================================================
    # Read FPGA INT8 features
    # ========================================================================

    feature_i8 = read_int8_mem(
        args.input
    )

    print()
    print(
        "FPGA feature input"
    )

    print(
        "-" * 90
    )

    print(
        "Values       :",
        feature_i8.size
    )

    print(
        "Expected     :",
        INPUT_SIZE
    )

    print(
        "INT8 range   :",
        int(feature_i8.min()),
        "~",
        int(feature_i8.max())
    )


    if feature_i8.size != INPUT_SIZE:

        raise RuntimeError(
            f"Input MEM must contain exactly "
            f"{INPUT_SIZE} values "
            f"(8*24*3), "
            f"but contains {feature_i8.size}."
        )


    # ========================================================================
    # Reshape NHWC
    #
    # MEM order:
    #
    # zone0 Mean
    # zone0 Max
    # zone0 Variance
    #
    # zone1 Mean
    # zone1 Max
    # zone1 Variance
    #
    # ...
    #
    # This is exactly NHWC:
    #
    # [1, 8, 24, 3]
    # ========================================================================

    feature_i8 = feature_i8.reshape(
        1,
        GRID_H,
        GRID_W,
        INPUT_C
    )


    # ========================================================================
    # Convert internal OP1 INT8 domain back to TFLite external UINT8 domain.
    #
    # Frozen OP0:
    #
    # UINT8 scale = 1/255, zero_point = 0
    #
    # INT8  scale = 1/255, zero_point = -128
    #
    # Therefore:
    #
    # UINT8 = INT8 + 128
    #
    # Bit-equivalent:
    #
    # UINT8 = INT8 ^ 0x80
    #
    # ========================================================================

    feature_u8 = (
        feature_i8.astype(
            np.int16
        )
        +
        128
    )

    feature_u8 = np.clip(
        feature_u8,
        0,
        255
    ).astype(
        np.uint8
    )


    print(
        "UINT8 range  :",
        int(feature_u8.min()),
        "~",
        int(feature_u8.max())
    )

    print(
        "Input shape  :",
        feature_u8.shape
    )


    # ========================================================================
    # Create TFLite reference interpreter
    # ========================================================================

    interpreter = (
        create_reference_interpreter(
            args.model
        )
    )

    input_details = (
        interpreter.get_input_details()
    )

    output_details = (
        interpreter.get_output_details()
    )


    if len(input_details) != 1:

        raise RuntimeError(
            f"Expected one model input, "
            f"got {len(input_details)}"
        )


    if len(output_details) != 1:

        raise RuntimeError(
            f"Expected one model output, "
            f"got {len(output_details)}"
        )


    inp = input_details[0]
    out = output_details[0]


    print()
    print(
        "TFLite input"
    )

    print(
        "-" * 90
    )

    print(
        "Name         :",
        inp["name"]
    )

    print(
        "Shape        :",
        inp["shape"]
    )

    print(
        "Dtype        :",
        inp["dtype"]
    )

    print(
        "Quantization :",
        inp["quantization"]
    )


    print()
    print(
        "TFLite output"
    )

    print(
        "-" * 90
    )

    print(
        "Name         :",
        out["name"]
    )

    print(
        "Shape        :",
        out["shape"]
    )

    print(
        "Dtype        :",
        out["dtype"]
    )

    print(
        "Quantization :",
        out["quantization"]
    )


    # ========================================================================
    # Strict interface checks
    # ========================================================================

    expected_input_shape = np.asarray(
        [
            1,
            GRID_H,
            GRID_W,
            INPUT_C
        ],
        dtype=np.int32
    )

    if not np.array_equal(
        inp["shape"],
        expected_input_shape
    ):

        raise RuntimeError(
            f"Unexpected model input shape: "
            f"{inp['shape']}, "
            f"expected {expected_input_shape}"
        )


    if inp["dtype"] != np.uint8:

        raise RuntimeError(
            f"Expected TFLite input dtype uint8, "
            f"got {inp['dtype']}"
        )


    expected_output_shape = np.asarray(
        [
            1,
            GRID_H,
            GRID_W,
            OUTPUT_C
        ],
        dtype=np.int32
    )

    if not np.array_equal(
        out["shape"],
        expected_output_shape
    ):

        raise RuntimeError(
            f"Unexpected model output shape: "
            f"{out['shape']}, "
            f"expected {expected_output_shape}"
        )


    if out["dtype"] != np.uint8:

        raise RuntimeError(
            f"Expected TFLite output dtype uint8, "
            f"got {out['dtype']}"
        )


    # ========================================================================
    # Run inference
    # ========================================================================

    interpreter.set_tensor(
        inp["index"],
        feature_u8
    )

    interpreter.invoke()

    output_u8 = interpreter.get_tensor(
        out["index"]
    )


    print()
    print(
        "Inference result"
    )

    print(
        "-" * 90
    )

    print(
        "Output shape :",
        output_u8.shape
    )

    print(
        "Output dtype :",
        output_u8.dtype
    )

    print(
        "Output range :",
        int(output_u8.min()),
        "~",
        int(output_u8.max())
    )

    print(
        "Output count :",
        output_u8.size
    )


    if output_u8.size != OUTPUT_SIZE:

        raise RuntimeError(
            f"Expected {OUTPUT_SIZE} outputs, "
            f"got {output_u8.size}"
        )


    # ========================================================================
    # Flatten NHWC
    #
    # [1,8,24,1]
    #
    # ->
    #
    # zone 0
    # zone 1
    # ...
    # zone 191
    # ========================================================================

    output_flat = output_u8.reshape(
        -1
    )


    # ========================================================================
    # Write final_output_u8.mem
    # ========================================================================

    write_uint8_mem(
        args.output,
        output_flat
    )


    # ========================================================================
    # Optional NPY
    # ========================================================================

    if args.dump_npy:

        output_path = Path(
            args.output
        )

        np.save(
            output_path.with_name(
                "cnn_input_uint8.npy"
            ),
            feature_u8
        )

        np.save(
            output_path.with_name(
                "cnn_input_int8.npy"
            ),
            feature_i8
        )

        np.save(
            output_path.with_name(
                "final_output_u8.npy"
            ),
            output_u8
        )


    # ========================================================================
    # Print first outputs
    # ========================================================================

    print()
    print(
        "First 24 backlight outputs"
    )

    print(
        "-" * 90
    )

    for i in range(
        min(
            24,
            OUTPUT_SIZE
        )
    ):

        print(
            f"zone {i:3d}: "
            f"{int(output_flat[i]):3d} "
            f"(0x{int(output_flat[i]):02X})"
        )


    # ========================================================================
    # Verify generated file
    # ========================================================================

    output_file = Path(
        args.output
    )

    with open(
        output_file,
        "r",
        encoding="utf-8"
    ) as f:

        lines = [
            line.strip()
            for line in f
            if line.strip()
        ]


    print()
    print(
        "=" * 90
    )

    print(
        "FINAL OUTPUT MEM RESULT"
    )

    print(
        "=" * 90
    )

    print(
        "Input features :",
        INPUT_SIZE
    )

    print(
        "Output zones   :",
        OUTPUT_SIZE
    )

    print(
        "MEM lines      :",
        len(lines)
    )

    print(
        "Output path    :",
        output_file
    )


    if len(lines) != OUTPUT_SIZE:

        raise RuntimeError(
            f"Generated MEM has "
            f"{len(lines)} lines, "
            f"expected {OUTPUT_SIZE}"
        )


    print()
    print(
        "RESULT: final_output_u8.mem GENERATED SUCCESSFULLY"
    )

    print(
        "=" * 90
    )


if __name__ == "__main__":
    main()