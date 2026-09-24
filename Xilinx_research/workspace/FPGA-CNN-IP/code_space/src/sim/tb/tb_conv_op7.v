`timescale 1ns / 1ps

`include "op007_config.vh"

module tb_conv_op7;

    tb_conv_layer #
    (
        .INPUT_H (
            `OP7_INPUT_H
        ),

        .INPUT_W (
            `OP7_INPUT_W
        ),

        .INPUT_C (
            `OP7_INPUT_C
        ),

        .OUTPUT_H (
            `OP7_OUTPUT_H
        ),

        .OUTPUT_W (
            `OP7_OUTPUT_W
        ),

        .OUTPUT_C (
            `OP7_OUTPUT_C
        ),

        .KERNEL_H (
            `OP7_KERNEL_H
        ),

        .KERNEL_W (
            `OP7_KERNEL_W
        ),

        .INPUT_ZP (
            `OP7_INPUT_ZP
        ),

        .OUTPUT_ZP (
            `OP7_OUTPUT_ZP
        ),

        .ACT_MIN (
            `OP7_ACT_MIN
        ),

        .ACT_MAX (
            `OP7_ACT_MAX
        ),

        .INPUT_SIZE (
            `OP7_INPUT_SIZE
        ),

        .OUTPUT_SIZE (
            `OP7_OUTPUT_SIZE
        ),

        .WEIGHT_SIZE (
            `OP7_WEIGHT_SIZE
        ),

        .INPUT_FILE (
            "op007_input.mem"
        ),

        .WEIGHT_FILE (
            "op007_weights.mem"
        ),

        .BIAS_FILE (
            "op007_bias.mem"
        ),

        .MULT_FILE (
            "op007_multiplier.mem"
        ),

        .SHIFT_FILE (
            "op007_shift.mem"
        ),

        .GOLDEN_FILE (
            "op007_output_golden.mem"
        ),

        .TEST_NAME (
            "OP7 CORRECTION 1x1 Cin4 Cout1"
        )

    )
    u_test();

endmodule