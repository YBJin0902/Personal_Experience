`timescale 1ns / 1ps

module tb_final_output_engine;

    // ========================================================================
    // Constants
    // ========================================================================

    localparam integer NUM_OUTPUTS = 192;

    // ========================================================================
    // Clock / Reset
    // ========================================================================

    reg clk;
    reg resetn;

    initial begin

        clk = 1'b0;

        forever #5 clk = ~clk;

    end

    // ========================================================================
    // Control
    // ========================================================================

    reg start;

    wire busy;
    wire done;

    wire [31:0]
        cycle_count;

    // ========================================================================
    // Input RAM
    // ========================================================================

    wire [7:0]
        input_rd_addr;

    wire signed [7:0]
        input_rd_data;

    // ========================================================================
    // Output
    // ========================================================================

    wire output_wr_en;

    wire [7:0]
        output_wr_addr;

    wire [7:0]
        output_wr_data;

    // ========================================================================
    // Input memory
    //
    // OP8 output is signed INT8.
    // ========================================================================

    reg signed [7:0]
        input_memory [0:NUM_OUTPUTS-1];

    assign input_rd_data =
        input_memory[
            input_rd_addr
        ];

    // ========================================================================
    // RTL Output Memory
    // ========================================================================

    reg [7:0]
        rtl_output [0:NUM_OUTPUTS-1];

    // ========================================================================
    // Golden OP11 UINT8
    // ========================================================================

    reg [7:0]
        golden_output [0:NUM_OUTPUTS-1];

    // ========================================================================
    // Capture output writes
    // ========================================================================

    always @(posedge clk) begin

        if (output_wr_en) begin

            rtl_output[
                output_wr_addr
            ] <=
                output_wr_data;

        end

    end

    // ========================================================================
    // DUT
    // ========================================================================

    final_output_engine
    u_final_output_engine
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

        .cycle_count (
            cycle_count
        ),

        .input_rd_addr (
            input_rd_addr
        ),

        .input_rd_data (
            input_rd_data
        ),

        .output_wr_en (
            output_wr_en
        ),

        .output_wr_addr (
            output_wr_addr
        ),

        .output_wr_data (
            output_wr_data
        )
    );

    // ========================================================================
    // Test counters
    // ========================================================================

    integer i;

    integer pass_count;
    integer fail_count;

    integer first_fail_index;

    // ========================================================================
    // Main Test
    // ========================================================================

    initial begin

        resetn = 1'b0;
        start = 1'b0;

        pass_count = 0;
        fail_count = 0;

        first_fail_index = -1;

        // ====================================================
        // Header
        // ====================================================

        $display(
            ""
        );

        $display(
            "============================================================"
        );

        $display(
            "FINAL OUTPUT ENGINE TEST"
        );

        $display(
            "OP9 + OP10 + OP11"
        );

        $display(
            "============================================================"
        );

        // ====================================================
        // Load OP8 INT8 input
        //
        // Because OP9 / OP10 are mathematically identity,
        // OP8 output can directly feed the final engine.
        // ====================================================

        $display(
            "Loading OP8 output..."
        );

        $readmemh(
            "op008_output_golden.mem",
            input_memory
        );

        // ====================================================
        // Load final UINT8 TFLite output
        // ====================================================

        $display(
            "Loading OP11 golden..."
        );

        $readmemh(
            "op011_output_golden.mem",
            golden_output
        );

        // ====================================================
        // Reset
        // ====================================================

        repeat (5)
            @(posedge clk);

        resetn = 1'b1;

        repeat (3)
            @(posedge clk);

        // ====================================================
        // Start
        // ====================================================

        start = 1'b1;

        @(posedge clk);

        start = 1'b0;

        wait (
            busy === 1'b1
        );

        $display(
            "Final Engine BUSY"
        );

        wait (
            done === 1'b1
        );

        $display(
            "Final Engine DONE"
        );

        $display(
            "Cycle count = %0d",
            cycle_count
        );

        repeat (2)
            @(posedge clk);

        // ====================================================
        // Compare
        // ====================================================

        $display(
            "Comparing %0d values...",
            NUM_OUTPUTS
        );

        for (
            i = 0;
            i < NUM_OUTPUTS;
            i = i + 1
        ) begin

            if (
                rtl_output[i]
                ===
                golden_output[i]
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

                if (
                    fail_count <= 20
                ) begin

                    $display(
                        "[FAIL] "
                        "idx=%0d "
                        "input_int8=%0d "
                        "expected_uint8=%0d "
                        "actual_uint8=%0d",
                        i,
                        input_memory[i],
                        golden_output[i],
                        rtl_output[i]
                    );

                end

            end

        end

        // ====================================================
        // Summary
        // ====================================================

        $display(
            ""
        );

        $display(
            "============================================================"
        );

        $display(
            "FINAL OUTPUT ENGINE RESULT"
        );

        $display(
            "============================================================"
        );

        $display(
            "TOTAL  : %0d",
            NUM_OUTPUTS
        );

        $display(
            "PASS   : %0d",
            pass_count
        );

        $display(
            "FAIL   : %0d",
            fail_count
        );

        $display(
            "CYCLES : %0d",
            cycle_count
        );

        if (
            fail_count == 0
        ) begin

            $display(
                ""
            );

            $display(
                "RESULT: FINAL OUTPUT BIT-EXACT PASS"
            );

        end
        else begin

            $display(
                ""
            );

            $display(
                "RESULT: FINAL OUTPUT FAILED"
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

    // ========================================================================
    // Watchdog
    // ========================================================================

    initial begin

        #100000;

        $display(
            "[TIMEOUT] FINAL OUTPUT ENGINE"
        );

        $finish;

    end

endmodule