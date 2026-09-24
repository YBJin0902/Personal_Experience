`timescale 1ns / 1ps

`include "op006_config.vh"

module tb_conv_op6;

    tb_conv_layer #
    (
        .INPUT_H (
            `OP6_INPUT_H
        ),

        .INPUT_W (
            `OP6_INPUT_W
        ),

        .INPUT_C (
            `OP6_INPUT_C
        ),

        .OUTPUT_H (
            `OP6_OUTPUT_H
        ),

        .OUTPUT_W (
            `OP6_OUTPUT_W
        ),

        .OUTPUT_C (
            `OP6_OUTPUT_C
        ),

        .KERNEL_H (
            `OP6_KERNEL_H
        ),

        .KERNEL_W (
            `OP6_KERNEL_W
        ),

        .INPUT_ZP (
            `OP6_INPUT_ZP
        ),

        .OUTPUT_ZP (
            `OP6_OUTPUT_ZP
        ),

        .ACT_MIN (
            `OP6_ACT_MIN
        ),

        .ACT_MAX (
            `OP6_ACT_MAX
        ),

        .INPUT_SIZE (
            `OP6_INPUT_SIZE
        ),

        .OUTPUT_SIZE (
            `OP6_OUTPUT_SIZE
        ),

        .WEIGHT_SIZE (
            `OP6_WEIGHT_SIZE
        ),

        .INPUT_FILE (
            "op006_input.mem"
        ),

        .WEIGHT_FILE (
            "op006_weights.mem"
        ),

        .BIAS_FILE (
            "op006_bias.mem"
        ),

        .MULT_FILE (
            "op006_multiplier.mem"
        ),

        .SHIFT_FILE (
            "op006_shift.mem"
        ),

        .GOLDEN_FILE (
            "op006_output_golden.mem"
        ),

        .TEST_NAME (
            "OP6 CONV_REDUCE 3x3 Cin8 Cout4"
        )

    )
    u_test();

endmodule