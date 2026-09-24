`timescale 1ns / 1ps

module tb_udiv_round_half_up;

    localparam integer WIDTH =
        80;

    reg clk;
    reg resetn;

    reg start;

    reg [WIDTH-1:0]
        numerator;

    reg [WIDTH-1:0]
        denominator;

    wire busy;
    wire done;

    wire [WIDTH-1:0]
        quotient;

    wire [WIDTH-1:0]
        remainder;

    wire [WIDTH-1:0]
        rounded_quotient;

    wire divide_by_zero;


    udiv_round_half_up #
    (
        .WIDTH (
            WIDTH
        )
    )
    dut
    (
        .clk (
            clk
        ),

        .resetn (
            resetn
        ),

        .start (
            start
        ),

        .busy (
            busy
        ),

        .done (
            done
        ),

        .numerator (
            numerator
        ),

        .denominator (
            denominator
        ),

        .quotient (
            quotient
        ),

        .remainder (
            remainder
        ),

        .rounded_quotient (
            rounded_quotient
        ),

        .divide_by_zero (
            divide_by_zero
        )
    );


    initial begin

        clk =
            1'b0;

        forever #5
            clk = ~clk;

    end


    integer pass_count;
    integer fail_count;


    // ========================================================================
    // Basic test task
    // ========================================================================

    task run_test;

        input [WIDTH-1:0]
            test_num;

        input [WIDTH-1:0]
            test_den;

        input [WIDTH-1:0]
            expected_q;

        input [WIDTH-1:0]
            expected_r;

        input [WIDTH-1:0]
            expected_round;

        begin

            @(negedge clk);

            numerator =
                test_num;

            denominator =
                test_den;

            start =
                1'b1;

            @(negedge clk);

            start =
                1'b0;


            wait (
                done === 1'b1
            );

            #1;


            if (
                quotient === expected_q
                &&
                remainder === expected_r
                &&
                rounded_quotient === expected_round
                &&
                divide_by_zero === 1'b0
            ) begin

                pass_count =
                    pass_count
                    +
                    1;

            end
            else begin

                fail_count =
                    fail_count
                    +
                    1;

                $display(
                    "[FAIL] "
                    "N=%0d D=%0d | "
                    "Q exp=%0d got=%0d | "
                    "R exp=%0d got=%0d | "
                    "ROUND exp=%0d got=%0d | "
                    "DIV0=%0d",
                    test_num,
                    test_den,
                    expected_q,
                    quotient,
                    expected_r,
                    remainder,
                    expected_round,
                    rounded_quotient,
                    divide_by_zero
                );

            end


            @(posedge clk);

        end

    endtask


    // ========================================================================
    // Divide-by-zero
    // ========================================================================

    task run_div0_test;

        input [WIDTH-1:0]
            test_num;

        begin

            @(negedge clk);

            numerator =
                test_num;

            denominator =
                {WIDTH{1'b0}};

            start =
                1'b1;

            @(negedge clk);

            start =
                1'b0;

            wait (
                done === 1'b1
            );

            #1;

            if (
                divide_by_zero
                ===
                1'b1
            ) begin

                pass_count =
                    pass_count
                    +
                    1;

            end
            else begin

                fail_count =
                    fail_count
                    +
                    1;

                $display(
                    "[FAIL DIV0] numerator=%0d",
                    test_num
                );

            end

            @(posedge clk);

        end

    endtask


    // ========================================================================
    // Main
    // ========================================================================

    initial begin

        resetn =
            1'b0;

        start =
            1'b0;

        numerator =
            {WIDTH{1'b0}};

        denominator =
            {WIDTH{1'b0}};

        pass_count =
            0;

        fail_count =
            0;


        $display(
            "============================================================"
        );

        $display(
            "UDIV ROUND HALF UP TEST"
        );

        $display(
            "============================================================"
        );


        repeat (5)
            @(posedge clk);

        resetn =
            1'b1;

        repeat (2)
            @(posedge clk);


        // ====================================================================
        // Exact divisions
        // ====================================================================

        run_test(
            80'd0,
            80'd1,
            80'd0,
            80'd0,
            80'd0
        );

        run_test(
            80'd100,
            80'd10,
            80'd10,
            80'd0,
            80'd10
        );

        run_test(
            80'd60,
            80'd3,
            80'd20,
            80'd0,
            80'd20
        );


        // ====================================================================
        // Below half
        // ====================================================================

        // 10 / 4 = 2 remainder 2
        // exactly .5 → round up
        run_test(
            80'd10,
            80'd4,
            80'd2,
            80'd2,
            80'd3
        );

        // 9 / 4 = 2.25 → 2
        run_test(
            80'd9,
            80'd4,
            80'd2,
            80'd1,
            80'd2
        );


        // ====================================================================
        // Above half
        // ====================================================================

        // 11 / 4 = 2.75 → 3
        run_test(
            80'd11,
            80'd4,
            80'd2,
            80'd3,
            80'd3
        );


        // ====================================================================
        // Mean-style cases
        // ====================================================================

        // 1295 / 10 = 129.5
        //
        // Frozen FPGA policy:
        // half-up => 130
        run_test(
            80'd1295,
            80'd10,
            80'd129,
            80'd5,
            80'd130
        );

        // 1275 / 10 = 127.5 => 128
        run_test(
            80'd1275,
            80'd10,
            80'd127,
            80'd5,
            80'd128
        );


        // ====================================================================
        // Variance-style example
        //
        // Y = [0,255]
        //
        // N  = 2
        // S1 = 255
        // S2 = 65025
        //
        // var_num =
        // N*S2 - S1^2
        // =
        // 65025
        //
        // var_den =
        // N^2 * 255
        // =
        // 1020
        //
        // 65025 / 1020
        // =
        // 63 remainder 765
        //
        // rounded = 64
        // ====================================================================

        run_test(
            80'd65025,
            80'd1020,
            80'd63,
            80'd765,
            80'd64
        );


        // ====================================================================
        // Large values
        // ====================================================================

        run_test(
            80'd1000000000,
            80'd192,
            80'd5208333,
            80'd64,
            80'd5208333
        );


        // ====================================================================
        // Divide by zero
        // ====================================================================

        run_div0_test(
            80'd123456
        );


        // ====================================================================
        // Result
        // ====================================================================

        $display("");
        $display(
            "============================================================"
        );

        $display(
            "UDIV RESULT"
        );

        $display(
            "============================================================"
        );

        $display(
            "PASS : %0d",
            pass_count
        );

        $display(
            "FAIL : %0d",
            fail_count
        );

        if (
            fail_count == 0
        ) begin

            $display(
                "RESULT: UDIV ROUND HALF UP PASS"
            );

        end
        else begin

            $display(
                "RESULT: UDIV FAILED"
            );

        end

        $display(
            "============================================================"
        );

        $finish;

    end


    // ========================================================================
    // Watchdog
    // ========================================================================

    initial begin

        #100000;

        $display(
            "[TIMEOUT]"
        );

        $finish;

    end

endmodule