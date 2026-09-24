`timescale 1ns / 1ps

module tb_quantized_add_vector;

    // ========================================================
    // 20 samples:
    //
    // OP5 = 1536 values
    // OP8 =  192 values
    //
    // total/sample = 1728
    //
    // 20 * 1728 = 34560
    // ========================================================

    parameter integer NUM_TESTS = 34560;

    // ========================================================
    // Golden Vector Memory
    // ========================================================

    reg [239:0] vectors [0:NUM_TESTS-1];

    // ========================================================
    // DUT Inputs
    // ========================================================

    reg signed [7:0] input_a;
    reg signed [7:0] input_b;

    reg signed [31:0] input_a_zero_point;
    reg signed [31:0] input_b_zero_point;

    reg signed [31:0] input_a_multiplier;
    reg signed [7:0]  input_a_shift;

    reg signed [31:0] input_b_multiplier;
    reg signed [7:0]  input_b_shift;

    reg signed [31:0] output_multiplier;
    reg signed [7:0]  output_shift;

    reg signed [31:0] output_zero_point;

    reg signed [31:0] activation_min;
    reg signed [31:0] activation_max;

    // ========================================================
    // DUT Output
    // ========================================================

    wire signed [7:0] output_data;

    // ========================================================
    // Golden
    // ========================================================

    reg signed [7:0] expected;

    reg [7:0] op_id;

    // ========================================================
    // Counters
    // ========================================================

    integer i;

    integer pass_count;
    integer fail_count;

    integer op5_pass;
    integer op5_fail;

    integer op8_pass;
    integer op8_fail;

    integer first_fail_index;

    // ========================================================
    // DUT
    // ========================================================

    quantized_add dut
    (
        .input_a (
            input_a
        ),

        .input_b (
            input_b
        ),

        .input_a_zero_point (
            input_a_zero_point
        ),

        .input_b_zero_point (
            input_b_zero_point
        ),

        .input_a_multiplier (
            input_a_multiplier
        ),

        .input_a_shift (
            input_a_shift
        ),

        .input_b_multiplier (
            input_b_multiplier
        ),

        .input_b_shift (
            input_b_shift
        ),

        .output_multiplier (
            output_multiplier
        ),

        .output_shift (
            output_shift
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
    // Test
    // ========================================================

    initial begin

        input_a = 0;
        input_b = 0;

        input_a_zero_point = 0;
        input_b_zero_point = 0;

        input_a_multiplier = 0;
        input_a_shift      = 0;

        input_b_multiplier = 0;
        input_b_shift      = 0;

        output_multiplier  = 0;
        output_shift       = 0;

        output_zero_point  = 0;

        activation_min = -128;
        activation_max = 127;

        expected = 0;

        pass_count = 0;
        fail_count = 0;

        op5_pass = 0;
        op5_fail = 0;

        op8_pass = 0;
        op8_fail = 0;

        first_fail_index = -1;

        // ====================================================
        // Load
        // ====================================================

        $display(
            "============================================================"
        );

        $display(
            "QUANTIZED ADD REAL MODEL TEST"
        );

        $display(
            "============================================================"
        );

        $readmemh(
            "quantized_add_real_vectors.mem",
            vectors
        );

        #10;

        // ====================================================
        // Loop
        // ====================================================

        for (
            i = 0;
            i < NUM_TESTS;
            i = i + 1
        ) begin

            // ------------------------------------------------
            // Decode 240-bit vector
            // ------------------------------------------------

            input_a =
                $signed(
                    vectors[i][239:232]
                );

            input_b =
                $signed(
                    vectors[i][231:224]
                );

            input_a_zero_point =
                $signed(
                    vectors[i][223:192]
                );

            input_b_zero_point =
                $signed(
                    vectors[i][191:160]
                );

            input_a_multiplier =
                $signed(
                    vectors[i][159:128]
                );

            input_a_shift =
                $signed(
                    vectors[i][127:120]
                );

            input_b_multiplier =
                $signed(
                    vectors[i][119:88]
                );

            input_b_shift =
                $signed(
                    vectors[i][87:80]
                );

            output_multiplier =
                $signed(
                    vectors[i][79:48]
                );

            output_shift =
                $signed(
                    vectors[i][47:40]
                );

            // Packed as signed 8-bit in generator.
            output_zero_point =
                $signed(
                    vectors[i][39:32]
                );

            activation_min =
                $signed(
                    vectors[i][31:24]
                );

            activation_max =
                $signed(
                    vectors[i][23:16]
                );

            expected =
                $signed(
                    vectors[i][15:8]
                );

            op_id =
                vectors[i][7:0];

            #1;

            // =================================================
            // Compare
            // =================================================

            if (
                output_data === expected
            ) begin

                pass_count =
                    pass_count + 1;

                if (op_id == 8'd5)
                    op5_pass =
                        op5_pass + 1;

                else if (
                    op_id == 8'd8
                )
                    op8_pass =
                        op8_pass + 1;

            end
            else begin

                fail_count =
                    fail_count + 1;

                if (
                    first_fail_index < 0
                )
                    first_fail_index = i;

                if (op_id == 8'd5)
                    op5_fail =
                        op5_fail + 1;

                else if (
                    op_id == 8'd8
                )
                    op8_fail =
                        op8_fail + 1;

                if (
                    fail_count <= 20
                ) begin

                    $display(
                        "[FAIL] "
                        "index=%0d "
                        "OP=%0d "
                        "A=%0d "
                        "B=%0d "
                        "A_ZP=%0d "
                        "B_ZP=%0d "
                        "A_M=%0d "
                        "A_S=%0d "
                        "B_M=%0d "
                        "B_S=%0d "
                        "O_M=%0d "
                        "O_S=%0d "
                        "O_ZP=%0d "
                        "MIN=%0d "
                        "MAX=%0d "
                        "EXP=%0d "
                        "ACT=%0d",
                        i,
                        op_id,
                        input_a,
                        input_b,
                        input_a_zero_point,
                        input_b_zero_point,
                        input_a_multiplier,
                        input_a_shift,
                        input_b_multiplier,
                        input_b_shift,
                        output_multiplier,
                        output_shift,
                        output_zero_point,
                        activation_min,
                        activation_max,
                        expected,
                        output_data
                    );

                end

            end

            // =================================================
            // Progress
            // =================================================

            if (
                ((i + 1) % 5000)
                == 0
            ) begin

                $display(
                    "[PROGRESS] "
                    "%0d / %0d "
                    "PASS=%0d "
                    "FAIL=%0d",
                    i + 1,
                    NUM_TESTS,
                    pass_count,
                    fail_count
                );

            end

        end

        // ====================================================
        // Summary
        // ====================================================

        $display("");

        $display(
            "============================================================"
        );

        $display(
            "QUANTIZED ADD RESULT"
        );

        $display(
            "============================================================"
        );

        $display(
            "TOTAL     : %0d",
            NUM_TESTS
        );

        $display(
            "PASS      : %0d",
            pass_count
        );

        $display(
            "FAIL      : %0d",
            fail_count
        );

        $display("");

        $display(
            "OP5 PASS  : %0d",
            op5_pass
        );

        $display(
            "OP5 FAIL  : %0d",
            op5_fail
        );

        $display(
            "OP8 PASS  : %0d",
            op8_pass
        );

        $display(
            "OP8 FAIL  : %0d",
            op8_fail
        );

        if (
            fail_count == 0
        ) begin

            $display("");

            $display(
                "RESULT: ALL TESTS PASS"
            );

        end
        else begin

            $display("");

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