`timescale 1ns / 1ps

`include "op005_config.vh"

module tb_add_op5;

    tb_quantized_add_engine #
    (
        .ELEMENT_COUNT (
            `OP5_ELEMENTS
        ),

        .A_ZP (
            `OP5_A_ZP
        ),

        .B_ZP (
            `OP5_B_ZP
        ),

        .A_MULT (
            `OP5_A_MULT
        ),

        .A_SHIFT (
            `OP5_A_SHIFT
        ),

        .B_MULT (
            `OP5_B_MULT
        ),

        .B_SHIFT (
            `OP5_B_SHIFT
        ),

        .OUT_MULT (
            `OP5_OUT_MULT
        ),

        .OUT_SHIFT (
            `OP5_OUT_SHIFT
        ),

        .OUT_ZP (
            `OP5_OUT_ZP
        ),

        .ACT_MIN (
            `OP5_ACT_MIN
        ),

        .ACT_MAX (
            `OP5_ACT_MAX
        ),

        .A_FILE (
            "op005_input_a.mem"
        ),

        .B_FILE (
            "op005_input_b.mem"
        ),

        .GOLDEN_FILE (
            "op005_output_golden.mem"
        ),

        .TEST_NAME (
            "OP5 RESIDUAL QUANTIZED ADD"
        )

    )
    u_test();

endmodule