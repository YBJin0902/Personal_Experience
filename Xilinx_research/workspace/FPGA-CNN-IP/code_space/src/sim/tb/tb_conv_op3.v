`timescale 1ns / 1ps

`include "op003_config.vh"

module tb_conv_op3;

    tb_conv_layer #
    (
        // ====================================================
        // Geometry
        // ====================================================

        .INPUT_H (
            `OP3_INPUT_H
        ),

        .INPUT_W (
            `OP3_INPUT_W
        ),

        .INPUT_C (
            `OP3_INPUT_C
        ),

        .OUTPUT_H (
            `OP3_OUTPUT_H
        ),

        .OUTPUT_W (
            `OP3_OUTPUT_W
        ),

        .OUTPUT_C (
            `OP3_OUTPUT_C
        ),

        .KERNEL_H (
            `OP3_KERNEL_H
        ),

        .KERNEL_W (
            `OP3_KERNEL_W
        ),

        // ====================================================
        // Quantization
        // ====================================================

        .INPUT_ZP (
            `OP3_INPUT_ZP
        ),

        .OUTPUT_ZP (
            `OP3_OUTPUT_ZP
        ),

        .ACT_MIN (
            `OP3_ACT_MIN
        ),

        .ACT_MAX (
            `OP3_ACT_MAX
        ),

        // ====================================================
        // Sizes
        // ====================================================

        .INPUT_SIZE (
            `OP3_INPUT_SIZE
        ),

        .OUTPUT_SIZE (
            `OP3_OUTPUT_SIZE
        ),

        .WEIGHT_SIZE (
            `OP3_WEIGHT_SIZE
        ),

        // ====================================================
        // Memory files
        // ====================================================

        .INPUT_FILE (
            "op003_input.mem"
        ),

        .WEIGHT_FILE (
            "op003_weights.mem"
        ),

        .BIAS_FILE (
            "op003_bias.mem"
        ),

        .MULT_FILE (
            "op003_multiplier.mem"
        ),

        .SHIFT_FILE (
            "op003_shift.mem"
        ),

        .GOLDEN_FILE (
            "op003_output_golden.mem"
        ),

        // ====================================================
        // Display
        // ====================================================

        .TEST_NAME (
            "OP3 RES_CONV1 3x3 Cin8 Cout8"
        )

    )
    u_test();

endmodule