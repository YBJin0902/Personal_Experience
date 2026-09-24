`timescale 1ns / 1ps

`include "op004_config.vh"

module tb_conv_op4;

    tb_conv_layer #
    (
        .INPUT_H (
            `OP4_INPUT_H
        ),

        .INPUT_W (
            `OP4_INPUT_W
        ),

        .INPUT_C (
            `OP4_INPUT_C
        ),

        .OUTPUT_H (
            `OP4_OUTPUT_H
        ),

        .OUTPUT_W (
            `OP4_OUTPUT_W
        ),

        .OUTPUT_C (
            `OP4_OUTPUT_C
        ),

        .KERNEL_H (
            `OP4_KERNEL_H
        ),

        .KERNEL_W (
            `OP4_KERNEL_W
        ),

        .INPUT_ZP (
            `OP4_INPUT_ZP
        ),

        .OUTPUT_ZP (
            `OP4_OUTPUT_ZP
        ),

        .ACT_MIN (
            `OP4_ACT_MIN
        ),

        .ACT_MAX (
            `OP4_ACT_MAX
        ),

        .INPUT_SIZE (
            `OP4_INPUT_SIZE
        ),

        .OUTPUT_SIZE (
            `OP4_OUTPUT_SIZE
        ),

        .WEIGHT_SIZE (
            `OP4_WEIGHT_SIZE
        ),

        .INPUT_FILE (
            "op004_input.mem"
        ),

        .WEIGHT_FILE (
            "op004_weights.mem"
        ),

        .BIAS_FILE (
            "op004_bias.mem"
        ),

        .MULT_FILE (
            "op004_multiplier.mem"
        ),

        .SHIFT_FILE (
            "op004_shift.mem"
        ),

        .GOLDEN_FILE (
            "op004_output_golden.mem"
        ),

        .TEST_NAME (
            "OP4 RES_CONV2 3x3 Cin8 Cout8"
        )

    )
    u_test();

endmodule