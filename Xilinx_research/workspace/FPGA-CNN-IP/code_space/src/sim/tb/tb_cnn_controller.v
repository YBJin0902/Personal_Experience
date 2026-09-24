`timescale 1ns / 1ps

module tb_cnn_controller;

    // ========================================================================
    // Constants
    // ========================================================================

    localparam integer CNN_INPUT_SIZE  = 576;
    localparam integer CNN_OUTPUT_SIZE = 192;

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
    // Controller
    // ========================================================================

    reg start;

    wire busy;
    wire done;

    wire [31:0]
        cycle_count;

    // ========================================================================
    // CNN input write port
    // ========================================================================

    reg input_wr_en;

    reg [10:0]
        input_wr_addr;

    reg signed [7:0]
        input_wr_data;

    // ========================================================================
    // CNN output
    // ========================================================================

    wire output_wr_en;

    wire [7:0]
        output_wr_addr;

    wire [7:0]
        output_wr_data;

    // ========================================================================
    // Input Golden Tensor
    //
    // This is OP0 output / OP1+OP2 input.
    //
    // Shape:
    //
    // 8 × 24 × 3
    // =
    // 576 INT8
    // ========================================================================

    reg signed [7:0]
        cnn_input [0:CNN_INPUT_SIZE-1];

    // ========================================================================
    // Final TFLite UINT8 Golden
    //
    // Shape:
    //
    // 8 × 24 × 1
    // =
    // 192
    // ========================================================================

    reg [7:0]
        golden_output [0:CNN_OUTPUT_SIZE-1];

    // ========================================================================
    // Capture RTL final output
    // ========================================================================

    reg [7:0]
        rtl_output [0:CNN_OUTPUT_SIZE-1];

    // ========================================================================
    // Track which output positions were written
    // ========================================================================

    reg output_written [0:CNN_OUTPUT_SIZE-1];

    // ========================================================================
    // Counters
    // ========================================================================

    integer i;

    integer pass_count;
    integer fail_count;

    integer first_fail_index;

    integer output_write_count;

    // ========================================================================
    // DUT
    // ========================================================================

    cnn_controller
    u_cnn_controller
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

        // ----------------------------------------------------
        // Input
        // ----------------------------------------------------

        .input_wr_en (
            input_wr_en
        ),

        .input_wr_addr (
            input_wr_addr
        ),

        .input_wr_data (
            input_wr_data
        ),

        // ----------------------------------------------------
        // Output
        // ----------------------------------------------------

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
    // Capture output writes
    // ========================================================================

    always @(posedge clk) begin

        if (output_wr_en) begin

            rtl_output[
                output_wr_addr
            ] <=
                output_wr_data;

            output_written[
                output_wr_addr
            ] <=
                1'b1;

            output_write_count <=
                output_write_count + 1;

        end

    end

    // ========================================================================
    // Main Test
    // ========================================================================

    initial begin

        // ====================================================
        // Initial values
        // ====================================================

        resetn = 1'b0;

        start = 1'b0;

        input_wr_en = 1'b0;
        input_wr_addr = 11'd0;
        input_wr_data = 8'sd0;

        pass_count = 0;
        fail_count = 0;

        first_fail_index = -1;

        output_write_count = 0;

        // ====================================================
        // Clear simulation buffers
        // ====================================================

        for (
            i = 0;
            i < CNN_OUTPUT_SIZE;
            i = i + 1
        ) begin

            rtl_output[i] = 8'd0;

            output_written[i] = 1'b0;

        end

        // ====================================================
        // Header
        // ====================================================

        $display("");
        $display(
            "============================================================"
        );

        $display(
            "FULL CNN MODEL RTL TEST"
        );

        $display(
            "============================================================"
        );

        $display(
            "Model input  : 8 x 24 x 3 = %0d INT8",
            CNN_INPUT_SIZE
        );

        $display(
            "Model output : 8 x 24 x 1 = %0d UINT8",
            CNN_OUTPUT_SIZE
        );

        $display(
            "------------------------------------------------------------"
        );

        // ====================================================
        // Load test vectors
        // ====================================================

        $display(
            "Loading CNN input..."
        );

        $readmemh(
            "op001_input.mem",
            cnn_input
        );

        $display(
            "Loading final TFLite golden..."
        );

        $readmemh(
            "op011_output_golden.mem",
            golden_output
        );

        // ====================================================
        // Reset
        // ====================================================

        repeat (10)
            @(posedge clk);

        resetn = 1'b1;

        repeat (5)
            @(posedge clk);

        // ====================================================
        // Load 576 INT8 CNN inputs through the REAL controller
        // write interface.
        //
        // Do not hierarchically initialize RAM here.
        //
        // This also verifies the controller input port.
        // ====================================================

        $display(
            "Writing %0d CNN input values...",
            CNN_INPUT_SIZE
        );

        for (
            i = 0;
            i < CNN_INPUT_SIZE;
            i = i + 1
        ) begin

            @(negedge clk);

            input_wr_en =
                1'b1;

            input_wr_addr =
                i;

            input_wr_data =
                cnn_input[i];

        end

        // ----------------------------------------------------
        // Disable write after last element
        // ----------------------------------------------------

        @(negedge clk);

        input_wr_en =
            1'b0;

        input_wr_addr =
            11'd0;

        input_wr_data =
            8'sd0;

        // Give RAM one extra cycle.

        repeat (2)
            @(posedge clk);

        $display(
            "CNN input load complete."
        );

        // ====================================================
        // Optional input RAM verification
        //
        // This is simulation-only hierarchical inspection.
        // ====================================================

        $display(
            "Verifying input RAM..."
        );

        for (
            i = 0;
            i < CNN_INPUT_SIZE;
            i = i + 1
        ) begin

            if (
                u_cnn_controller
                .u_feature_ram_a
                .memory[i]
                !==
                cnn_input[i]
            ) begin

                $display(
                    "[INPUT FAIL] "
                    "idx=%0d expected=%0d actual=%0d",
                    i,
                    cnn_input[i],
                    u_cnn_controller
                    .u_feature_ram_a
                    .memory[i]
                );

                $finish;

            end

        end

        $display(
            "Input RAM verification PASS: %0d/%0d",
            CNN_INPUT_SIZE,
            CNN_INPUT_SIZE
        );

        // ====================================================
        // START CNN
        // ====================================================

        $display(
            "------------------------------------------------------------"
        );

        $display(
            "Starting FULL CNN..."
        );

        @(negedge clk);

        start =
            1'b1;

        @(negedge clk);

        start =
            1'b0;

        // ====================================================
        // Wait for controller busy
        // ====================================================

        wait (
            busy === 1'b1
        );

        $display(
            "CNN Controller BUSY"
        );

        // ====================================================
        // Wait for completion
        // ====================================================

        wait (
            done === 1'b1
        );

        $display(
            "CNN Controller DONE"
        );

        $display(
            "CNN cycle count = %0d",
            cycle_count
        );

        // Final output write settle.

        repeat (5)
            @(posedge clk);

        // ====================================================
        // Check number of output writes
        // ====================================================

        $display(
            "Final output writes captured = %0d",
            output_write_count
        );

        // ====================================================
        // Compare whole CNN output
        // ====================================================

        $display(
            "------------------------------------------------------------"
        );

        $display(
            "Comparing RTL against TFLite final output..."
        );

        for (
            i = 0;
            i < CNN_OUTPUT_SIZE;
            i = i + 1
        ) begin

            // ------------------------------------------------
            // First make sure address was actually written.
            // ------------------------------------------------

            if (
                output_written[i] !== 1'b1
            ) begin

                fail_count =
                    fail_count + 1;

                if (
                    first_fail_index < 0
                )
                    first_fail_index = i;

                if (
                    fail_count <= 20
                )
                    $display(
                        "[FAIL] idx=%0d NEVER WRITTEN",
                        i
                    );

            end
            else if (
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
                )
                    first_fail_index = i;

                if (
                    fail_count <= 20
                ) begin

                    $display(
                        "[FAIL] "
                        "idx=%0d "
                        "expected=%0d "
                        "actual=%0d",
                        i,
                        golden_output[i],
                        rtl_output[i]
                    );

                end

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
            "FULL CNN MODEL RESULT"
        );

        $display(
            "============================================================"
        );

        $display(
            "TOTAL         : %0d",
            CNN_OUTPUT_SIZE
        );

        $display(
            "PASS          : %0d",
            pass_count
        );

        $display(
            "FAIL          : %0d",
            fail_count
        );

        $display(
            "OUTPUT WRITES : %0d",
            output_write_count
        );

        $display(
            "CNN CYCLES    : %0d",
            cycle_count
        );

        if (
            fail_count == 0
            &&
            pass_count == CNN_OUTPUT_SIZE
            &&
            output_write_count == CNN_OUTPUT_SIZE
        ) begin

            $display("");
            $display(
                "RESULT: FULL CNN BIT-EXACT PASS"
            );

        end
        else begin

            $display("");
            $display(
                "RESULT: FULL CNN FAILED"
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
    //
    // Current layer cycle estimates:
    //
    // OP1      ~1k
    // OP2     ~75k
    // OP3    ~144k
    // OP4    ~144k
    // OP5      ~6k
    // OP6     ~72k
    // OP7      ~1k
    // OP8     <1k
    // FINAL   <1k
    //
    // Whole CNN should comfortably finish below 5 ms simulation time.
    // ========================================================================

    initial begin

        #5000000;

        $display("");
        $display(
            "============================================================"
        );

        $display(
            "[TIMEOUT] FULL CNN"
        );

        $display(
            "busy=%0d done=%0d cycle_count=%0d",
            busy,
            done,
            cycle_count
        );

        $display(
            "============================================================"
        );

        $finish;

    end

endmodule