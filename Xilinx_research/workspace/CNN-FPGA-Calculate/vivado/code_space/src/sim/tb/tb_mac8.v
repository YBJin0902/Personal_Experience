`timescale 1ns / 1ps

module tb_mac8;

    // ========================================================================
    // Inputs
    // ========================================================================

    reg signed [7:0] in0;
    reg signed [7:0] in1;
    reg signed [7:0] in2;
    reg signed [7:0] in3;
    reg signed [7:0] in4;
    reg signed [7:0] in5;
    reg signed [7:0] in6;
    reg signed [7:0] in7;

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

    // ========================================================================
    // Test
    // ========================================================================

    initial begin

        $display(
            "============================================================"
        );

        $display(
            "MAC8 TEST START"
        );

        $display(
            "============================================================"
        );

        // ====================================================
        // TEST 1
        //
        // 1+2+3+4+5+6+7+8 = 36
        // ====================================================

        in0 = 1;
        in1 = 2;
        in2 = 3;
        in3 = 4;

        in4 = 5;
        in5 = 6;
        in6 = 7;
        in7 = 8;

        weight0 = 1;
        weight1 = 1;
        weight2 = 1;
        weight3 = 1;

        weight4 = 1;
        weight5 = 1;
        weight6 = 1;
        weight7 = 1;

        #10;

        if (mac_sum === 32'sd36)
            $display(
                "[PASS] TEST 1: result=%0d",
                mac_sum
            );
        else
            $display(
                "[FAIL] TEST 1: expected=36 result=%0d",
                mac_sum
            );


        // ====================================================
        // TEST 2
        //
        // (-1*1)
        // +(2*-2)
        // +(-3*3)
        // +(4*-4)
        // +(-5*5)
        // +(6*-6)
        // +(-7*7)
        // +(8*-8)
        //
        // = -204
        // ====================================================

        in0 = -1;
        in1 =  2;
        in2 = -3;
        in3 =  4;

        in4 = -5;
        in5 =  6;
        in6 = -7;
        in7 =  8;

        weight0 =  1;
        weight1 = -2;
        weight2 =  3;
        weight3 = -4;

        weight4 =  5;
        weight5 = -6;
        weight6 =  7;
        weight7 = -8;

        #10;

        if (mac_sum === -32'sd204)
            $display(
                "[PASS] TEST 2: result=%0d",
                mac_sum
            );
        else
            $display(
                "[FAIL] TEST 2: expected=-204 result=%0d",
                mac_sum
            );


        // ====================================================
        // TEST 3
        //
        // Cin = 3 simulation
        //
        // 10*2
        // +20*3
        // +30*4
        //
        // = 20 + 60 + 120
        // = 200
        // ====================================================

        in0 = 10;
        in1 = 20;
        in2 = 30;

        in3 = 0;
        in4 = 0;
        in5 = 0;
        in6 = 0;
        in7 = 0;

        weight0 = 2;
        weight1 = 3;
        weight2 = 4;

        weight3 = 0;
        weight4 = 0;
        weight5 = 0;
        weight6 = 0;
        weight7 = 0;

        #10;

        if (mac_sum === 32'sd200)
            $display(
                "[PASS] TEST 3: result=%0d",
                mac_sum
            );
        else
            $display(
                "[FAIL] TEST 3: expected=200 result=%0d",
                mac_sum
            );


        // ====================================================
        // TEST 4
        //
        // Maximum positive product:
        //
        // (-128 * -128) * 8
        //
        // 16384 * 8
        // =
        // 131072
        // ====================================================

        in0 = -128;
        in1 = -128;
        in2 = -128;
        in3 = -128;

        in4 = -128;
        in5 = -128;
        in6 = -128;
        in7 = -128;

        weight0 = -128;
        weight1 = -128;
        weight2 = -128;
        weight3 = -128;

        weight4 = -128;
        weight5 = -128;
        weight6 = -128;
        weight7 = -128;

        #10;

        if (mac_sum === 32'sd131072)
            $display(
                "[PASS] TEST 4: result=%0d",
                mac_sum
            );
        else
            $display(
                "[FAIL] TEST 4: expected=131072 result=%0d",
                mac_sum
            );


        // ====================================================
        // TEST 5
        //
        // Negative extreme:
        //
        // (-128 * 127) * 8
        //
        // -16256 * 8
        // =
        // -130048
        // ====================================================

        in0 = -128;
        in1 = -128;
        in2 = -128;
        in3 = -128;

        in4 = -128;
        in5 = -128;
        in6 = -128;
        in7 = -128;

        weight0 = 127;
        weight1 = 127;
        weight2 = 127;
        weight3 = 127;

        weight4 = 127;
        weight5 = 127;
        weight6 = 127;
        weight7 = 127;

        #10;

        if (mac_sum === -32'sd130048)
            $display(
                "[PASS] TEST 5: result=%0d",
                mac_sum
            );
        else
            $display(
                "[FAIL] TEST 5: expected=-130048 result=%0d",
                mac_sum
            );


        $display(
            "============================================================"
        );

        $display(
            "MAC8 TEST COMPLETE"
        );

        $display(
            "============================================================"
        );

        $finish;

    end

endmodule