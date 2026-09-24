`timescale 1ns / 1ps

module tb_conv_op2;

    // ========================================================
    // OP2 frozen configuration
    // ========================================================

    localparam integer INPUT_H  = 8;
    localparam integer INPUT_W  = 24;
    localparam integer INPUT_C  = 3;

    localparam integer OUTPUT_H = 8;
    localparam integer OUTPUT_W = 24;
    localparam integer OUTPUT_C = 8;

    localparam integer KERNEL_H = 3;
    localparam integer KERNEL_W = 3;

    localparam integer INPUT_SIZE =
        INPUT_H * INPUT_W * INPUT_C;

    localparam integer OUTPUT_SIZE =
        OUTPUT_H * OUTPUT_W * OUTPUT_C;

    localparam integer WEIGHT_SIZE =
        OUTPUT_C * KERNEL_H * KERNEL_W * INPUT_C;

    // ========================================================
    // IMPORTANT:
    //
    // These values came from exported OP2 config.
    // ========================================================

    localparam signed [7:0] INPUT_ZP =
        -8'sd128;

    localparam signed [31:0] OUTPUT_ZP =
        -32'sd128;

    localparam signed [31:0] ACT_MIN =
        -32'sd128;

    localparam signed [31:0] ACT_MAX =
        32'sd127;

    // ========================================================
    // Clock / Reset
    // ========================================================

    reg clk;
    reg resetn;

    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    // ========================================================
    // Control
    // ========================================================

    reg start;

    wire busy;
    wire done;

    wire [31:0] cycle_count;

    // ========================================================
    // Conv Engine <-> Input RAM
    // ========================================================

    wire [10:0] input_rd_addr;
    wire signed [7:0] input_rd_data;

    // ========================================================
    // Conv Engine <-> Weight ROM
    // ========================================================

    wire [10:0] weight_rd_addr;
    wire signed [7:0] weight_rd_data;

    // ========================================================
    // Conv Engine <-> Bias ROM
    // ========================================================

    wire [2:0] bias_rd_addr;
    wire signed [31:0] bias_rd_data;

    // ========================================================
    // Conv Engine <-> QParam ROM
    // ========================================================

    wire [2:0] qparam_rd_addr;

    wire signed [31:0] qparam_multiplier;
    wire signed [7:0]  qparam_shift;

    // ========================================================
    // Conv Engine -> Output RAM
    // ========================================================

    wire output_wr_en;
    wire [10:0] output_wr_addr;
    wire signed [7:0] output_wr_data;

    // ========================================================
    // Golden Output
    // ========================================================

    reg signed [7:0]
        golden_output [0:OUTPUT_SIZE-1];

    // ========================================================
    // Test counters
    // ========================================================

    integer i;

    integer pass_count;
    integer fail_count;

    integer first_fail_index;

    // ========================================================
    // Input Feature RAM
    // ========================================================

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

    // ========================================================
    // Weight ROM
    // ========================================================

    weight_rom #
    (
        .DEPTH (
            WEIGHT_SIZE
        ),

        .ADDR_WIDTH (
            11
        ),

        .MEM_FILE (
            "op002_weights.mem"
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

    // ========================================================
    // Bias ROM
    // ========================================================

    bias_rom #
    (
        .DEPTH (
            OUTPUT_C
        ),

        .ADDR_WIDTH (
            3
        ),

        .MEM_FILE (
            "op002_bias.mem"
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

    // ========================================================
    // QParam ROM
    // ========================================================

    qparam_rom #
    (
        .DEPTH (
            OUTPUT_C
        ),

        .ADDR_WIDTH (
            3
        ),

        .MULT_FILE (
            "op002_multiplier.mem"
        ),

        .SHIFT_FILE (
            "op002_shift.mem"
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

    // ========================================================
    // Output Feature RAM
    // ========================================================

    wire signed [7:0] unused_output_read_data;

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
            unused_output_read_data
        )
    );

    // ========================================================
    // Conv Engine DUT
    // ========================================================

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
        // Configuration
        // ----------------------------------------------------

        .cfg_height (
            INPUT_H
        ),

        .cfg_width (
            INPUT_W
        ),

        .cfg_input_channels (
            INPUT_C
        ),

        .cfg_output_channels (
            OUTPUT_C
        ),

        .cfg_kernel_h (
            KERNEL_H
        ),

        .cfg_kernel_w (
            KERNEL_W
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
        // Bias ROM
        // ----------------------------------------------------

        .bias_rd_addr (
            bias_rd_addr
        ),

        .bias_rd_data (
            bias_rd_data
        ),

        // ----------------------------------------------------
        // QParam ROM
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
        // Output RAM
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

    // ========================================================
    // Main Test
    // ========================================================

    initial begin

        // ----------------------------------------------------
        // Init
        // ----------------------------------------------------

        resetn = 1'b0;
        start  = 1'b0;

        pass_count = 0;
        fail_count = 0;

        first_fail_index = -1;

        // ----------------------------------------------------
        // Load input directly into RAM memory
        //
        // Simulation-only hierarchical loading.
        // ----------------------------------------------------

        $display(
            "============================================================"
        );

        $display(
            "OP2 RTL CONV TEST START"
        );

        $display(
            "============================================================"
        );

        $display(
            "Loading OP2 input..."
        );

        $readmemh(
            "op002_input.mem",
            u_input_ram.memory
        );

        $display(
            "Loading OP2 golden output..."
        );

        $readmemh(
            "op002_output_golden.mem",
            golden_output
        );

        // ----------------------------------------------------
        // Reset
        // ----------------------------------------------------

        repeat (5)
            @(posedge clk);

        resetn = 1'b1;

        repeat (3)
            @(posedge clk);

        // ----------------------------------------------------
        // Start
        // ----------------------------------------------------

        $display(
            "Starting Conv Engine..."
        );

        start = 1'b1;

        @(posedge clk);

        start = 1'b0;

        // ----------------------------------------------------
        // Wait until engine starts
        // ----------------------------------------------------

        wait (
            busy == 1'b1
        );

        $display(
            "Conv Engine BUSY..."
        );

        // ----------------------------------------------------
        // Wait done
        // ----------------------------------------------------

        wait (
            done == 1'b1
        );

        $display(
            "Conv Engine DONE"
        );

        $display(
            "Cycle count = %0d",
            cycle_count
        );

        // ----------------------------------------------------
        // Allow final RAM write to settle
        // ----------------------------------------------------

        repeat (2)
            @(posedge clk);

        // ====================================================
        // Compare
        // ====================================================

        $display(
            "Comparing %0d output elements...",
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

                // --------------------------------------------
                // Only print first 20 mismatches
                // --------------------------------------------

                if (
                    fail_count <= 20
                ) begin

                    $display(
                        "[FAIL] idx=%0d "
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
        // Summary
        // ====================================================

        $display("");

        $display(
            "============================================================"
        );

        $display(
            "OP2 RTL CONV RESULT"
        );

        $display(
            "============================================================"
        );

        $display(
            "TOTAL : %0d",
            OUTPUT_SIZE
        );

        $display(
            "PASS  : %0d",
            pass_count
        );

        $display(
            "FAIL  : %0d",
            fail_count
        );

        $display(
            "CYCLES: %0d",
            cycle_count
        );

        if (
            fail_count == 0
        ) begin

            $display(
                ""
            );

            $display(
                "RESULT: OP2 BIT-EXACT PASS"
            );

        end
        else begin

            $display(
                ""
            );

            $display(
                "RESULT: OP2 FAILED"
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