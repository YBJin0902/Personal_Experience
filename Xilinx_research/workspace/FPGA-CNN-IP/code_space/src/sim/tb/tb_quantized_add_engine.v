`timescale 1ns / 1ps

module tb_quantized_add_engine #
(
    parameter integer ELEMENT_COUNT = 1536,

    parameter signed [31:0] A_ZP = 0,
    parameter signed [31:0] B_ZP = 0,

    parameter signed [31:0] A_MULT = 0,
    parameter signed [7:0]  A_SHIFT = 0,

    parameter signed [31:0] B_MULT = 0,
    parameter signed [7:0]  B_SHIFT = 0,

    parameter signed [31:0] OUT_MULT = 0,
    parameter signed [7:0]  OUT_SHIFT = 0,

    parameter signed [31:0] OUT_ZP = 0,

    parameter signed [31:0] ACT_MIN = -128,
    parameter signed [31:0] ACT_MAX = 127,

    parameter A_FILE = "",
    parameter B_FILE = "",
    parameter GOLDEN_FILE = "",

    parameter TEST_NAME = "QUANTIZED ADD ENGINE"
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
    // RAM signals
    // ========================================================================

    wire [10:0] a_rd_addr;
    wire [10:0] b_rd_addr;

    wire signed [7:0] a_rd_data;
    wire signed [7:0] b_rd_data;

    wire output_wr_en;

    wire [10:0] output_wr_addr;

    wire signed [7:0]
        output_wr_data;

    // ========================================================================
    // Golden
    // ========================================================================

    reg signed [7:0]
        golden [0:1535];

    integer i;

    integer pass_count;
    integer fail_count;
    integer first_fail_index;

    // ========================================================================
    // RAM A
    // ========================================================================

    feature_ram #
    (
        .DEPTH (1536),
        .ADDR_WIDTH (11)
    )
    u_ram_a
    (
        .clk (clk),

        .wr_en (1'b0),
        .wr_addr (11'd0),
        .wr_data (8'sd0),

        .rd_addr (a_rd_addr),
        .rd_data (a_rd_data)
    );

    // ========================================================================
    // RAM B
    // ========================================================================

    feature_ram #
    (
        .DEPTH (1536),
        .ADDR_WIDTH (11)
    )
    u_ram_b
    (
        .clk (clk),

        .wr_en (1'b0),
        .wr_addr (11'd0),
        .wr_data (8'sd0),

        .rd_addr (b_rd_addr),
        .rd_data (b_rd_data)
    );

    // ========================================================================
    // Output RAM
    // ========================================================================

    wire signed [7:0]
        dummy_output;

    feature_ram #
    (
        .DEPTH (1536),
        .ADDR_WIDTH (11)
    )
    u_output_ram
    (
        .clk (clk),

        .wr_en (output_wr_en),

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
            dummy_output
        )
    );

    // ========================================================================
    // DUT
    // ========================================================================

    quantized_add_engine
    u_add_engine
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

        .element_count (
            ELEMENT_COUNT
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

        .cfg_a_zero_point (
            A_ZP
        ),

        .cfg_b_zero_point (
            B_ZP
        ),

        .cfg_a_multiplier (
            A_MULT
        ),

        .cfg_a_shift (
            A_SHIFT
        ),

        .cfg_b_multiplier (
            B_MULT
        ),

        .cfg_b_shift (
            B_SHIFT
        ),

        .cfg_output_multiplier (
            OUT_MULT
        ),

        .cfg_output_shift (
            OUT_SHIFT
        ),

        .cfg_output_zero_point (
            OUT_ZP
        ),

        .cfg_activation_min (
            ACT_MIN
        ),

        .cfg_activation_max (
            ACT_MAX
        ),

        .a_rd_addr (
            a_rd_addr
        ),

        .a_rd_data (
            a_rd_data
        ),

        .b_rd_addr (
            b_rd_addr
        ),

        .b_rd_data (
            b_rd_data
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
    // Main
    // ========================================================================

    initial begin

        resetn = 1'b0;
        start = 1'b0;

        pass_count = 0;
        fail_count = 0;

        first_fail_index = -1;

        $display("");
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

        // ====================================================
        // Load
        // ====================================================

        $readmemh(
            A_FILE,
            u_ram_a.memory
        );

        $readmemh(
            B_FILE,
            u_ram_b.memory
        );

        $readmemh(
            GOLDEN_FILE,
            golden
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

        wait (
            done === 1'b1
        );

        $display(
            "ADD Engine DONE"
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

        for (
            i = 0;
            i < ELEMENT_COUNT;
            i = i + 1
        ) begin

            if (
                u_output_ram.memory[i]
                ===
                golden[i]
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
                        "[FAIL] idx=%0d "
                        "A=%0d "
                        "B=%0d "
                        "expected=%0d "
                        "actual=%0d",
                        i,
                        u_ram_a.memory[i],
                        u_ram_b.memory[i],
                        golden[i],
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
            "%s RESULT",
            TEST_NAME
        );

        $display(
            "============================================================"
        );

        $display(
            "TOTAL  : %0d",
            ELEMENT_COUNT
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
        )
            $display(
                "RESULT: BIT-EXACT PASS"
            );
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

    // ========================================================================
    // Watchdog
    // ========================================================================

    initial begin

        #1000000;

        $display(
            "[TIMEOUT] ADD engine"
        );

        $finish;

    end

endmodule