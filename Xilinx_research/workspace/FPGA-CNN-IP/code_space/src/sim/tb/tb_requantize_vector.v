`timescale 1ns / 1ps

module tb_requantize_vector;

    // ========================================================
    // Configuration
    // ========================================================

    parameter integer NUM_TESTS = 5000;

    // ========================================================
    // 176-bit Golden Vector
    //
    // [175:144] accumulator
    // [143:112] multiplier
    // [111:104] shift
    // [103:72]  zero point
    // [71:40]   activation min
    // [39:8]    activation max
    // [7:0]     expected
    // ========================================================

    reg [175:0] vectors [0:NUM_TESTS-1];

    // ========================================================
    // DUT inputs
    // ========================================================

    reg signed [31:0] accumulator;
    reg signed [31:0] multiplier;

    reg signed [7:0] shift;

    reg signed [31:0] output_zero_point;

    reg signed [31:0] activation_min;
    reg signed [31:0] activation_max;

    // ========================================================
    // DUT output
    // ========================================================

    wire signed [7:0] output_data;

    // ========================================================
    // Expected
    // ========================================================

    reg signed [7:0] expected;

    // ========================================================
    // Test counters
    // ========================================================

    integer i;

    integer pass_count;
    integer fail_count;

    integer first_fail_index;

    // ========================================================
    // DUT
    // ========================================================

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

    // ========================================================
    // Main Test
    // ========================================================

    initial begin

        // ----------------------------------------------------
        // Initialization
        // ----------------------------------------------------

        accumulator       = 32'sd0;
        multiplier        = 32'sd0;
        shift             = 8'sd0;

        output_zero_point = 32'sd0;

        activation_min    = -32'sd128;
        activation_max    = 32'sd127;

        expected          = 8'sd0;

        pass_count        = 0;
        fail_count        = 0;

        first_fail_index  = -1;

        // ----------------------------------------------------
        // Load vectors
        // ----------------------------------------------------

        $display(
            "============================================================"
        );

        $display(
            "REQUANTIZE MASS VECTOR TEST"
        );

        $display(
            "============================================================"
        );

        $display(
            "Loading %0d vectors...",
            NUM_TESTS
        );

        $readmemh(
            "requantize_vectors_real_model.mem",
            vectors
        );

        #10;

        // ----------------------------------------------------
        // Run all vectors
        // ----------------------------------------------------

        for (
            i = 0;
            i < NUM_TESTS;
            i = i + 1
        ) begin

            // ------------------------------------------------
            // Decode vector
            // ------------------------------------------------

            accumulator =
                $signed(
                    vectors[i][175:144]
                );

            multiplier =
                $signed(
                    vectors[i][143:112]
                );

            shift =
                $signed(
                    vectors[i][111:104]
                );

            output_zero_point =
                $signed(
                    vectors[i][103:72]
                );

            activation_min =
                $signed(
                    vectors[i][71:40]
                );

            activation_max =
                $signed(
                    vectors[i][39:8]
                );

            expected =
                $signed(
                    vectors[i][7:0]
                );

            // ------------------------------------------------
            // requantize.v is combinational.
            //
            // Allow signal propagation.
            // ------------------------------------------------

            #1;

            // ------------------------------------------------
            // Compare
            // ------------------------------------------------

            if (
                output_data === expected
            ) begin

                pass_count =
                    pass_count + 1;

            end
            else begin

                fail_count =
                    fail_count + 1;

                if (
                    first_fail_index < 0
                ) begin

                    first_fail_index = i;

                end

                // --------------------------------------------
                // Print first 20 failures only.
                // --------------------------------------------

                if (
                    fail_count <= 20
                ) begin

                    $display(
                        "[FAIL] index=%0d ",
                        "acc=%0d ",
                        "mult=%0d ",
                        "shift=%0d ",
                        "zp=%0d ",
                        "amin=%0d ",
                        "amax=%0d ",
                        "expected=%0d ",
                        "actual=%0d",
                        i,
                        accumulator,
                        multiplier,
                        shift,
                        output_zero_point,
                        activation_min,
                        activation_max,
                        expected,
                        output_data
                    );

                end

            end

            // ------------------------------------------------
            // Progress
            // ------------------------------------------------

            if (
                ((i + 1) % 500) == 0
            ) begin

                $display(
                    "[PROGRESS] %0d / %0d  PASS=%0d FAIL=%0d",
                    i + 1,
                    NUM_TESTS,
                    pass_count,
                    fail_count
                );

            end

        end

        // ====================================================
        // Final summary
        // ====================================================

        $display(
            ""
        );

        $display(
            "============================================================"
        );

        $display(
            "REQUANTIZE MASS TEST RESULT"
        );

        $display(
            "============================================================"
        );

        $display(
            "TOTAL : %0d",
            NUM_TESTS
        );

        $display(
            "PASS  : %0d",
            pass_count
        );

        $display(
            "FAIL  : %0d",
            fail_count
        );

        if (
            fail_count == 0
        ) begin

            $display(
                "RESULT: ALL TESTS PASS"
            );

        end
        else begin

            $display(
                "RESULT: FAILED"
            );

            $display(
                "FIRST FAIL INDEX: %0d",
                first_fail_index
            );

        end

        $display(
            "============================================================"
        );

        $finish;

    end

endmodule