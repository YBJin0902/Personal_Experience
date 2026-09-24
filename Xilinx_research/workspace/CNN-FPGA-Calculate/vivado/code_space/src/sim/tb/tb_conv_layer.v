`timescale 1ns / 1ps

// ============================================================================
// Generic Quantized Conv Layer Testbench
//
// Tests:
//
//   Input .mem
//      ↓
//   feature_ram
//      ↓
//   conv_engine
//      ↓
//   output feature_ram
//      ↓
//   Golden .mem compare
//
// This module is instantiated by small wrappers such as:
//
//   tb_conv_op3.v
//   tb_conv_op4.v
//   tb_conv_op6.v
//   ...
// ============================================================================

module tb_conv_layer #
(
    // ========================================================================
    // Layer geometry
    // ========================================================================

    parameter integer INPUT_H  = 8,
    parameter integer INPUT_W  = 24,
    parameter integer INPUT_C  = 8,

    parameter integer OUTPUT_H = 8,
    parameter integer OUTPUT_W = 24,
    parameter integer OUTPUT_C = 8,

    parameter integer KERNEL_H = 3,
    parameter integer KERNEL_W = 3,

    // ========================================================================
    // Quantization
    // ========================================================================

    parameter signed [7:0] INPUT_ZP =
        -8'sd128,

    parameter signed [31:0] OUTPUT_ZP =
        -32'sd128,

    parameter signed [31:0] ACT_MIN =
        -32'sd128,

    parameter signed [31:0] ACT_MAX =
        32'sd127,

    // ========================================================================
    // Memory sizes
    // ========================================================================

    parameter integer INPUT_SIZE =
        INPUT_H * INPUT_W * INPUT_C,

    parameter integer OUTPUT_SIZE =
        OUTPUT_H * OUTPUT_W * OUTPUT_C,

    parameter integer WEIGHT_SIZE =
        OUTPUT_C * KERNEL_H * KERNEL_W * INPUT_C,

    // ========================================================================
    // Files
    // ========================================================================

    parameter INPUT_FILE =
        "",

    parameter WEIGHT_FILE =
        "",

    parameter BIAS_FILE =
        "",

    parameter MULT_FILE =
        "",

    parameter SHIFT_FILE =
        "",

    parameter GOLDEN_FILE =
        "",

    // ========================================================================
    // Display name
    // ========================================================================

    parameter TEST_NAME =
        "GENERIC CONV"
)
();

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

    wire [31:0] cycle_count;

    // ========================================================================
    // Input Feature RAM
    // ========================================================================

    wire [10:0] input_rd_addr;

    wire signed [7:0]
        input_rd_data;

    // ========================================================================
    // Weight ROM
    // ========================================================================

    wire [10:0] weight_rd_addr;

    wire signed [7:0]
        weight_rd_data;

    // ========================================================================
    // Bias ROM
    // ========================================================================

    wire [2:0] bias_rd_addr;

    wire signed [31:0]
        bias_rd_data;

    // ========================================================================
    // QParam ROM
    // ========================================================================

    wire [2:0]
        qparam_rd_addr;

    wire signed [31:0]
        qparam_multiplier;

    wire signed [7:0]
        qparam_shift;

    // ========================================================================
    // Output RAM
    // ========================================================================

    wire output_wr_en;

    wire [10:0]
        output_wr_addr;

    wire signed [7:0]
        output_wr_data;

    wire signed [7:0]
        output_dummy_rd_data;

    // ========================================================================
    // Golden Memory
    //
    // Max feature size of this model:
    //
    // 8 × 24 × 8 = 1536
    // ========================================================================

    reg signed [7:0]
        golden_output [0:1535];

    // ========================================================================
    // Test counters
    // ========================================================================

    integer i;

    integer pass_count;
    integer fail_count;

    integer first_fail_index;

    // ========================================================================
    // Input Feature RAM
    // ========================================================================

    feature_ram #
    (
        .DEPTH (
            1536
        ),

        .ADDR_WIDTH (
            11
        )
    )
    u_input_ram
    (
        .clk (
            clk
        ),

        // ----------------------------------------------------
        // Testbench loads memory using $readmemh directly.
        // ----------------------------------------------------

        .wr_en (
            1'b0
        ),

        .wr_addr (
            11'd0
        ),

        .wr_data (
            8'sd0
        ),

        .rd_addr (
            input_rd_addr
        ),

        .rd_data (
            input_rd_data
        )
    );

    // ========================================================================
    // Weight ROM
    // ========================================================================

    weight_rom #
    (
        .DEPTH (
            WEIGHT_SIZE
        ),

        .ADDR_WIDTH (
            11
        ),

        .MEM_FILE (
            WEIGHT_FILE
        )
    )
    u_weight_rom
    (
        .addr (
            weight_rd_addr
        ),

        .data (
            weight_rd_data
        )
    );

    // ========================================================================
    // Bias ROM
    //
    // Maximum Cout = 8.
    // ========================================================================

    bias_rom #
    (
        .DEPTH (
            OUTPUT_C
        ),

        .ADDR_WIDTH (
            3
        ),

        .MEM_FILE (
            BIAS_FILE
        )
    )
    u_bias_rom
    (
        .addr (
            bias_rd_addr
        ),

        .data (
            bias_rd_data
        )
    );

    // ========================================================================
    // QParam ROM
    // ========================================================================

    qparam_rom #
    (
        .DEPTH (
            OUTPUT_C
        ),

        .ADDR_WIDTH (
            3
        ),

        .MULT_FILE (
            MULT_FILE
        ),

        .SHIFT_FILE (
            SHIFT_FILE
        )
    )
    u_qparam_rom
    (
        .addr (
            qparam_rd_addr
        ),

        .multiplier (
            qparam_multiplier
        ),

        .shift (
            qparam_shift
        )
    );

    // ========================================================================
    // Output Feature RAM
    // ========================================================================

    feature_ram #
    (
        .DEPTH (
            1536
        ),

        .ADDR_WIDTH (
            11
        )
    )
    u_output_ram
    (
        .clk (
            clk
        ),

        .wr_en (
            output_wr_en
        ),

        .wr_addr (
            output_wr_addr
        ),

        .wr_data (
            output_wr_data
        ),

        .rd_addr (
            11'd0
        ),

        .rd_data (
            output_dummy_rd_data
        )
    );

    // ========================================================================
    // DUT
    // ========================================================================

    conv_engine u_conv_engine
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
        // Layer configuration
        // ----------------------------------------------------

        .cfg_height (
            INPUT_H[7:0]
        ),

        .cfg_width (
            INPUT_W[7:0]
        ),

        .cfg_input_channels (
            INPUT_C[3:0]
        ),

        .cfg_output_channels (
            OUTPUT_C[3:0]
        ),

        .cfg_kernel_h (
            KERNEL_H[2:0]
        ),

        .cfg_kernel_w (
            KERNEL_W[2:0]
        ),

        .cfg_input_zero_point (
            INPUT_ZP
        ),

        .cfg_output_zero_point (
            OUTPUT_ZP
        ),

        .cfg_activation_min (
            ACT_MIN
        ),

        .cfg_activation_max (
            ACT_MAX
        ),

        // ----------------------------------------------------
        // Input RAM
        // ----------------------------------------------------

        .input_rd_addr (
            input_rd_addr
        ),

        .input_rd_data (
            input_rd_data
        ),

        // ----------------------------------------------------
        // Weight ROM
        // ----------------------------------------------------

        .weight_rd_addr (
            weight_rd_addr
        ),

        .weight_rd_data (
            weight_rd_data
        ),

        // ----------------------------------------------------
        // Bias
        // ----------------------------------------------------

        .bias_rd_addr (
            bias_rd_addr
        ),

        .bias_rd_data (
            bias_rd_data
        ),

        // ----------------------------------------------------
        // QParams
        // ----------------------------------------------------

        .qparam_rd_addr (
            qparam_rd_addr
        ),

        .qparam_multiplier (
            qparam_multiplier
        ),

        .qparam_shift (
            qparam_shift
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
    // Main Test
    // ========================================================================

    initial begin

        resetn = 1'b0;
        start  = 1'b0;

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
            "%s",
            TEST_NAME
        );

        $display(
            "============================================================"
        );

        $display(
            "Input  : %0dx%0dx%0d",
            INPUT_H,
            INPUT_W,
            INPUT_C
        );

        $display(
            "Output : %0dx%0dx%0d",
            OUTPUT_H,
            OUTPUT_W,
            OUTPUT_C
        );

        $display(
            "Kernel : %0dx%0d",
            KERNEL_H,
            KERNEL_W
        );

        $display(
            "Input ZP  : %0d",
            INPUT_ZP
        );

        $display(
            "Output ZP : %0d",
            OUTPUT_ZP
        );

        $display(
            "Clamp     : %0d ~ %0d",
            ACT_MIN,
            ACT_MAX
        );

        $display(
            "Input elements  : %0d",
            INPUT_SIZE
        );

        $display(
            "Weight elements : %0d",
            WEIGHT_SIZE
        );

        $display(
            "Output elements : %0d",
            OUTPUT_SIZE
        );

        // ====================================================
        // Load data
        // ====================================================

        $display(
            "------------------------------------------------------------"
        );

        $display(
            "Loading input: %s",
            INPUT_FILE
        );

        $readmemh(
            INPUT_FILE,
            u_input_ram.memory
        );

        $display(
            "Loading golden: %s",
            GOLDEN_FILE
        );

        $readmemh(
            GOLDEN_FILE,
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

        $display(
            "Starting Conv Engine..."
        );

        start = 1'b1;

        @(posedge clk);

        start = 1'b0;

        // ====================================================
        // Wait busy
        // ====================================================

        wait (
            busy === 1'b1
        );

        $display(
            "Conv Engine BUSY"
        );

        // ====================================================
        // Wait done
        // ====================================================

        wait (
            done === 1'b1
        );

        $display(
            "Conv Engine DONE"
        );

        $display(
            "Cycle count = %0d",
            cycle_count
        );

        // Allow final synchronous RAM write to settle.

        repeat (2)
            @(posedge clk);

        // ====================================================
        // Compare
        // ====================================================

        $display(
            "------------------------------------------------------------"
        );

        $display(
            "Comparing %0d output values...",
            OUTPUT_SIZE
        );

        for (
            i = 0;
            i < OUTPUT_SIZE;
            i = i + 1
        ) begin

            if (
                u_output_ram.memory[i]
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

                // Print only first 20 mismatches.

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
                        u_output_ram.memory[i]
                    );

                end

            end

        end

        // ====================================================
        // Result
        // ====================================================

        $display(
            ""
        );

        $display(
            "============================================================"
        );

        $display(
            "%s RESULT",
            TEST_NAME
        );

        $display(
            "============================================================"
        );

        $display(
            "TOTAL  : %0d",
            OUTPUT_SIZE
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
                "RESULT: BIT-EXACT PASS"
            );

        end
        else begin

            $display(
                ""
            );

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


    // ========================================================================
    // Simulation watchdog
    //
    // Prevent a broken FSM from causing XSim to run forever.
    //
    // 3 ms @ simulation time.
    // ========================================================================

    initial begin

        #3000000;

        $display(
            ""
        );

        $display(
            "[TIMEOUT] Conv Engine did not finish."
        );

        $display(
            "busy=%0d done=%0d cycles=%0d",
            busy,
            done,
            cycle_count
        );

        $finish;

    end

endmodule