`timescale 1ns / 1ps

module feature_ram #
(
    parameter integer DEPTH = 1536,
    parameter integer ADDR_WIDTH = 11
)
(
    input  wire                  clk,

    // ========================================================
    // Write Port
    // ========================================================

    input  wire                  wr_en,
    input  wire [ADDR_WIDTH-1:0] wr_addr,
    input  wire signed [7:0]     wr_data,

    // ========================================================
    // Read Port
    // ========================================================

    input  wire [ADDR_WIDTH-1:0] rd_addr,
    output wire signed [7:0]     rd_data
);

    // ========================================================
    // Memory
    // ========================================================

    reg signed [7:0] memory [0:DEPTH-1];

    // ========================================================
    // Synchronous Write
    // ========================================================

    always @(posedge clk) begin

        if (wr_en) begin

            if (wr_addr < DEPTH) begin

                memory[wr_addr] <= wr_data;

            end

        end

    end

    // ========================================================
    // Combinational Read
    // ========================================================

    assign rd_data =
        (rd_addr < DEPTH)
        ?
        memory[rd_addr]
        :
        8'sd0;

endmodule