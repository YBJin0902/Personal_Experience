`timescale 1ns / 1ps

`include "op008_config.vh"

module tb_add_op8;

    tb_quantized_add_engine #
    (
        .ELEMENT_COUNT (
            `OP8_ELEMENTS
        ),

        .A_ZP (
            `OP8_A_ZP
        ),

        .B_ZP (
            `OP8_B_ZP
        ),

        .A_MULT (
            `OP8_A_MULT
        ),

        .A_SHIFT (
            `OP8_A_SHIFT
        ),

        .B_MULT (
            `OP8_B_MULT
        ),

        .B_SHIFT (
            `OP8_B_SHIFT
        ),

        .OUT_MULT (
            `OP8_OUT_MULT
        ),

        .OUT_SHIFT (
            `OP8_OUT_SHIFT
        ),

        .OUT_ZP (
            `OP8_OUT_ZP
        ),

        .ACT_MIN (
            `OP8_ACT_MIN
        ),

        .ACT_MAX (
            `OP8_ACT_MAX
        ),

        .A_FILE (
            "op008_input_a.mem"
        ),

        .B_FILE (
            "op008_input_b.mem"
        ),

        .GOLDEN_FILE (
            "op008_output_golden.mem"
        ),

        .TEST_NAME (
            "OP8 BASELINE PLUS CORRECTION ADD"
        )

    )
    u_test();

endmodule