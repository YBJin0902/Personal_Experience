`timescale 1ns / 1ps

module tb_mac8_centered;

    // ========================================================================
    // Centered activations
    // ========================================================================

    reg signed [8:0] in0;
    reg signed [8:0] in1;
    reg signed [8:0] in2;
    reg signed [8:0] in3;

    reg signed [8:0] in4;
    reg signed [8:0] in5;
    reg signed [8:0] in6;
    reg signed [8:0] in7;

    // ========================================================================
    // Weights
    // ========================================================================

    reg signed [7:0] weight0;
    reg signed [7:0] weight1;
    reg signed [7:0] weight2;
    reg signed [7:0] weight3;

    reg signed [7:0] weight4;
    reg signed [7:0] weight5;
    reg signed [7:0] weight6;
    reg signed [7:0] weight7;

    // ========================================================================
    // Output
    // ========================================================================

    wire signed [31:0] mac_sum;

    // ========================================================================
    // DUT
    // ========================================================================

    mac8 dut
    (
        .in0     (in0),
        .in1     (in1),
        .in2     (in2),
        .in3     (in3),

        .in4     (in4),
        .in5     (in5),
        .in6     (in6),
        .in7     (in7),

        .weight0 (weight0),
        .weight1 (weight1),
        .weight2 (weight2),
        .weight3 (weight3),

        .weight4 (weight4),
        .weight5 (weight5),
        .weight6 (weight6),
        .weight7 (weight7),

        .mac_sum (mac_sum)
    );

    initial begin

        $display(
            "============================================================"
        );

        $display(
            "MAC8 CENTERED INPUT TEST START"
        );

        $display(
            "============================================================"
        );

        // ====================================================
        // TEST 1
        //
        // Maximum positive centered activation
        //
        // 255 * 127 * 8
        //
        // 255 * 127 = 32385
        //
        // *8 = 259080
        // ====================================================

        in0 = 9'sd255;
        in1 = 9'sd255;
        in2 = 9'sd255;
        in3 = 9'sd255;

        in4 = 9'sd255;
        in5 = 9'sd255;
        in6 = 9'sd255;
        in7 = 9'sd255;

        weight0 = 8'sd127;
        weight1 = 8'sd127;
        weight2 = 8'sd127;
        weight3 = 8'sd127;

        weight4 = 8'sd127;
        weight5 = 8'sd127;
        weight6 = 8'sd127;
        weight7 = 8'sd127;

        #10;

        if (
            mac_sum
            ===
            32'sd259080
        )
            $display(
                "[PASS] TEST 1 result=%0d",
                mac_sum
            );
        else
            $display(
                "[FAIL] TEST 1 expected=259080 actual=%0d",
                mac_sum
            );

        // ====================================================
        // TEST 2
        //
        // Maximum negative centered input:
        //
        // -255 * 127 * 8
        //
        // = -259080
        // ====================================================

        in0 = -9'sd255;
        in1 = -9'sd255;
        in2 = -9'sd255;
        in3 = -9'sd255;

        in4 = -9'sd255;
        in5 = -9'sd255;
        in6 = -9'sd255;
        in7 = -9'sd255;

        weight0 = 8'sd127;
        weight1 = 8'sd127;
        weight2 = 8'sd127;
        weight3 = 8'sd127;

        weight4 = 8'sd127;
        weight5 = 8'sd127;
        weight6 = 8'sd127;
        weight7 = 8'sd127;

        #10;

        if (
            mac_sum
            ===
            -32'sd259080
        )
            $display(
                "[PASS] TEST 2 result=%0d",
                mac_sum
            );
        else
            $display(
                "[FAIL] TEST 2 expected=-259080 actual=%0d",
                mac_sum
            );

        // ====================================================
        // TEST 3
        //
        // Positive activation × negative weight
        //
        // 255 × -128 × 8
        //
        // = -261120
        // ====================================================

        in0 = 9'sd255;
        in1 = 9'sd255;
        in2 = 9'sd255;
        in3 = 9'sd255;

        in4 = 9'sd255;
        in5 = 9'sd255;
        in6 = 9'sd255;
        in7 = 9'sd255;

        weight0 = -8'sd128;
        weight1 = -8'sd128;
        weight2 = -8'sd128;
        weight3 = -8'sd128;

        weight4 = -8'sd128;
        weight5 = -8'sd128;
        weight6 = -8'sd128;
        weight7 = -8'sd128;

        #10;

        if (
            mac_sum
            ===
            -32'sd261120
        )
            $display(
                "[PASS] TEST 3 result=%0d",
                mac_sum
            );
        else
            $display(
                "[FAIL] TEST 3 expected=-261120 actual=%0d",
                mac_sum
            );

        // ====================================================
        // TEST 4
        //
        // Example centered values
        //
        // in:
        // 255, 128, 64, 1,
        // 0, -1, -128, -255
        //
        // weight:
        // 1,2,3,4,
        // 5,6,7,8
        //
        // result =
        //
        // 255
        // +256
        // +192
        // +4
        // +0
        // -6
        // -896
        // -2040
        //
        // = -2235
        // ====================================================

        in0 =  9'sd255;
        in1 =  9'sd128;
        in2 =  9'sd64;
        in3 =  9'sd1;

        in4 =  9'sd0;
        in5 = -9'sd1;
        in6 = -9'sd128;
        in7 = -9'sd255;

        weight0 = 8'sd1;
        weight1 = 8'sd2;
        weight2 = 8'sd3;
        weight3 = 8'sd4;

        weight4 = 8'sd5;
        weight5 = 8'sd6;
        weight6 = 8'sd7;
        weight7 = 8'sd8;

        #10;

        if (
            mac_sum
            ===
            -32'sd2235
        )
            $display(
                "[PASS] TEST 4 result=%0d",
                mac_sum
            );
        else
            $display(
                "[FAIL] TEST 4 expected=-2235 actual=%0d",
                mac_sum
            );

        // ====================================================
        // TEST 5
        //
        // Cin = 3 example.
        //
        // 255*10
        // +128*(-5)
        // +(-255)*2
        //
        // =
        // 2550
        // -640
        // -510
        //
        // = 1400
        // ====================================================

        in0 =  9'sd255;
        in1 =  9'sd128;
        in2 = -9'sd255;

        in3 = 0;
        in4 = 0;
        in5 = 0;
        in6 = 0;
        in7 = 0;

        weight0 =  8'sd10;
        weight1 = -8'sd5;
        weight2 =  8'sd2;

        weight3 = 0;
        weight4 = 0;
        weight5 = 0;
        weight6 = 0;
        weight7 = 0;

        #10;

        if (
            mac_sum
            ===
            32'sd1400
        )
            $display(
                "[PASS] TEST 5 result=%0d",
                mac_sum
            );
        else
            $display(
                "[FAIL] TEST 5 expected=1400 actual=%0d",
                mac_sum
            );

        $display(
            "============================================================"
        );

        $display(
            "MAC8 CENTERED INPUT TEST COMPLETE"
        );

        $display(
            "============================================================"
        );

        $finish;

    end

endmodule