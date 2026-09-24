`timescale 1ns / 1ps

`include "op001_config.vh"

module tb_conv_op1;

    tb_conv_layer #
    (
        .INPUT_H (
            `OP1_INPUT_H
        ),

        .INPUT_W (
            `OP1_INPUT_W
        ),

        .INPUT_C (
            `OP1_INPUT_C
        ),

        .OUTPUT_H (
            `OP1_OUTPUT_H
        ),

        .OUTPUT_W (
            `OP1_OUTPUT_W
        ),

        .OUTPUT_C (
            `OP1_OUTPUT_C
        ),

        .KERNEL_H (
            `OP1_KERNEL_H
        ),

        .KERNEL_W (
            `OP1_KERNEL_W
        ),

        .INPUT_ZP (
            `OP1_INPUT_ZP
        ),

        .OUTPUT_ZP (
            `OP1_OUTPUT_ZP
        ),

        .ACT_MIN (
            `OP1_ACT_MIN
        ),

        .ACT_MAX (
            `OP1_ACT_MAX
        ),

        .INPUT_SIZE (
            `OP1_INPUT_SIZE
        ),

        .OUTPUT_SIZE (
            `OP1_OUTPUT_SIZE
        ),

        .WEIGHT_SIZE (
            `OP1_WEIGHT_SIZE
        ),

        .INPUT_FILE (
            "op001_input.mem"
        ),

        .WEIGHT_FILE (
            "op001_weights.mem"
        ),

        .BIAS_FILE (
            "op001_bias.mem"
        ),

        .MULT_FILE (
            "op001_multiplier.mem"
        ),

        .SHIFT_FILE (
            "op001_shift.mem"
        ),

        .GOLDEN_FILE (
            "op001_output_golden.mem"
        ),

        .TEST_NAME (
            "OP1 BASELINE 1x1 Cin3 Cout1"
        )

    )
    u_test();

endmodule