`timescale 1ns / 1ps

module tb_requantize;

    reg signed [31:0] accumulator;
    reg signed [31:0] multiplier;
    reg signed [7:0]  shift;

    reg signed [31:0] output_zero_point;

    reg signed [31:0] activation_min;
    reg signed [31:0] activation_max;

    wire signed [7:0] output_data;

    requantize dut
    (
        .accumulator (
            accumulator
        ),

        .multiplier (
            multiplier
        ),

        .shift (
            shift
        ),

        .output_zero_point (
            output_zero_point
        ),

        .activation_min (
            activation_min
        ),

        .activation_max (
            activation_max
        ),

        .output_data (
            output_data
        )
    );

    initial begin

        $display(
            "============================================================"
        );

        $display(
            "REQUANTIZE TEST START"
        );

        $display(
            "============================================================"
        );

        // ====================================================
        // INT8 normal activation range
        // ====================================================

        activation_min = -128;
        activation_max = 127;

        // ====================================================
        // TEST 1
        //
        // OP4 rounding boundary case.
        //
        // IMPORTANT:
        //
        // Optimized TFLite kernel previously produced:
        //     -30
        //
        // TFLite BUILTIN_REF produces:
        //     -31
        //
        // FPGA numerical specification follows BUILTIN_REF.
        //
        // ACC        = -14905
        // multiplier = 1383101681
        // shift      = -8
        // zp         = 7
        //
        // BUILTIN_REF expected = -31
        // ====================================================

        accumulator       = -14905;
        multiplier        = 1383101681;
        shift             = -8;
        output_zero_point = 7;

        #10;

        if (output_data === -8'sd31)
            $display(
                "[PASS] TEST 1: result=%0d",
                output_data
            );
        else
            $display(
                "[FAIL] TEST 1: expected=-31 result=%0d",
                output_data
            );

        // ====================================================
        // TEST 2
        //
        // OP4 diagnostic
        //
        // ACC = -4158
        // multiplier = 1123915951
        // shift = -8
        // zp = 7
        //
        // expected = -1
        // TEST 2 BUILTIN_REF = -2
        // ====================================================

        accumulator       = -4158;
        multiplier        = 1123915951;
        shift             = -8;
        output_zero_point = 7;

        #10;

        if (output_data === -8'sd2)
            $display(
                "[PASS] TEST 2: result=%0d",
                output_data
            );
        else
            $display(
                "[FAIL] TEST 2: expected=-2 result=%0d",
                output_data
            );

        // ====================================================
        // TEST 3
        //
        // OP4 diagnostic
        //
        // ACC = -12111
        // multiplier = 2133491414
        // shift = -9
        // zp = 7
        //
        // expected = -16
        // TEST 3 BUILTIN_REF = -17
        // ====================================================

        accumulator       = -12111;
        multiplier        = 2133491414;
        shift             = -9;
        output_zero_point = 7;

        #10;

        if (output_data === -8'sd17)
            $display(
                "[PASS] TEST 3: result=%0d",
                output_data
            );
        else
            $display(
                "[FAIL] TEST 3: expected=-17 result=%0d",
                output_data
            );

        // ====================================================
        // TEST 4
        //
        // OP4 diagnostic
        //
        // ACC = -18465
        // multiplier = 1577955529
        // shift = -9
        // zp = 7
        //
        // expected = -20
        // TEST 4 BUILTIN_REF = -20
        // ====================================================

        accumulator       = -18465;
        multiplier        = 1577955529;
        shift             = -9;
        output_zero_point = 7;

        #10;

        if (output_data === -8'sd20)
            $display(
                "[PASS] TEST 4: result=%0d",
                output_data
            );
        else
            $display(
                "[FAIL] TEST 4: expected=-20 result=%0d",
                output_data
            );

        // ====================================================
        // TEST 5
        // Zero
        // ====================================================

        accumulator       = 0;
        multiplier        = 1073741824;
        shift             = 0;
        output_zero_point = 0;

        #10;

        if (output_data === 8'sd0)
            $display(
                "[PASS] TEST 5: result=%0d",
                output_data
            );
        else
            $display(
                "[FAIL] TEST 5: expected=0 result=%0d",
                output_data
            );

        // ====================================================
        // TEST 6
        // Positive simple
        //
        // multiplier approx 0.5
        // ====================================================

        accumulator       = 100;
        multiplier        = 1073741824;
        shift             = 0;
        output_zero_point = 0;

        #10;

        if (output_data === 8'sd50)
            $display(
                "[PASS] TEST 6: result=%0d",
                output_data
            );
        else
            $display(
                "[FAIL] TEST 6: expected=50 result=%0d",
                output_data
            );

        // ====================================================
        // TEST 7
        // Positive saturation
        // ====================================================

        accumulator       = 100000;
        multiplier        = 2147483647;
        shift             = 0;
        output_zero_point = 0;

        #10;

        if (output_data === 8'sd127)
            $display(
                "[PASS] TEST 7: saturation result=%0d",
                output_data
            );
        else
            $display(
                "[FAIL] TEST 7: expected=127 result=%0d",
                output_data
            );

        // ====================================================
        // TEST 8
        // Negative saturation
        // ====================================================

        accumulator       = -100000;
        multiplier        = 2147483647;
        shift             = 0;
        output_zero_point = 0;

        #10;

        if (output_data === -8'sd128)
            $display(
                "[PASS] TEST 8: saturation result=%0d",
                output_data
            );
        else
            $display(
                "[FAIL] TEST 8: expected=-128 result=%0d",
                output_data
            );

        $display(
            "============================================================"
        );

        $display(
            "REQUANTIZE TEST COMPLETE"
        );

        $display(
            "============================================================"
        );

        $finish;

    end

endmodule