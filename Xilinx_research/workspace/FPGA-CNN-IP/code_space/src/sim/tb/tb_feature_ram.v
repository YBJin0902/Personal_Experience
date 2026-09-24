`timescale 1ns / 1ps

module tb_feature_ram;

    reg clk;

    reg wr_en;
    reg [10:0] wr_addr;
    reg signed [7:0] wr_data;

    reg [10:0] rd_addr;

    wire signed [7:0] rd_data;

    feature_ram dut
    (
        .clk (
            clk
        ),

        .wr_en (
            wr_en
        ),

        .wr_addr (
            wr_addr
        ),

        .wr_data (
            wr_data
        ),

        .rd_addr (
            rd_addr
        ),

        .rd_data (
            rd_data
        )
    );

    // ========================================================
    // Clock
    // ========================================================

    initial begin

        clk = 0;

        forever #5 clk = ~clk;

    end

    // ========================================================
    // Test
    // ========================================================

    initial begin

        wr_en   = 0;
        wr_addr = 0;
        wr_data = 0;

        rd_addr = 0;

        $display(
            "============================================================"
        );

        $display(
            "FEATURE RAM TEST START"
        );

        $display(
            "============================================================"
        );

        // ====================================================
        // TEST 1
        // Write +10 to address 0
        // ====================================================

        @(negedge clk);

        wr_en   = 1;
        wr_addr = 11'd0;
        wr_data = 8'sd10;

        @(negedge clk);

        wr_en = 0;

        rd_addr = 11'd0;

        #1;

        if (rd_data === 8'sd10)
            $display(
                "[PASS] TEST 1 addr=0 data=%0d",
                rd_data
            );
        else
            $display(
                "[FAIL] TEST 1 expected=10 actual=%0d",
                rd_data
            );

        // ====================================================
        // TEST 2
        // Signed negative
        // ====================================================

        @(negedge clk);

        wr_en   = 1;
        wr_addr = 11'd100;
        wr_data = -8'sd33;

        @(negedge clk);

        wr_en = 0;

        rd_addr = 11'd100;

        #1;

        if (rd_data === -8'sd33)
            $display(
                "[PASS] TEST 2 addr=100 data=%0d",
                rd_data
            );
        else
            $display(
                "[FAIL] TEST 2 expected=-33 actual=%0d",
                rd_data
            );

        // ====================================================
        // TEST 3
        // Last valid address
        // ====================================================

        @(negedge clk);

        wr_en   = 1;
        wr_addr = 11'd1535;
        wr_data = 8'sd127;

        @(negedge clk);

        wr_en = 0;

        rd_addr = 11'd1535;

        #1;

        if (rd_data === 8'sd127)
            $display(
                "[PASS] TEST 3 addr=1535 data=%0d",
                rd_data
            );
        else
            $display(
                "[FAIL] TEST 3 expected=127 actual=%0d",
                rd_data
            );

        // ====================================================
        // TEST 4
        // Another signed edge
        // ====================================================

        @(negedge clk);

        wr_en   = 1;
        wr_addr = 11'd500;
        wr_data = -8'sd128;

        @(negedge clk);

        wr_en = 0;

        rd_addr = 11'd500;

        #1;

        if (rd_data === -8'sd128)
            $display(
                "[PASS] TEST 4 addr=500 data=%0d",
                rd_data
            );
        else
            $display(
                "[FAIL] TEST 4 expected=-128 actual=%0d",
                rd_data
            );

        $display(
            "============================================================"
        );

        $display(
            "FEATURE RAM TEST COMPLETE"
        );

        $display(
            "============================================================"
        );

        $finish;

    end

endmodule