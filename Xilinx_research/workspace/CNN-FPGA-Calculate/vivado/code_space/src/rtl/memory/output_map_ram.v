// Canonical integration set: 2026-09-15
// Register-map/debug compatible set. Keep these five files together.
// ============================================================================

module output_map_ram
(
    input  wire        clk,
    input  wire        resetn,

    // ========================================================
    // CNN write side
    // ========================================================
    input  wire        wr_en,
    input  wire [7:0]  wr_addr,
    input  wire [7:0]  wr_data,

    // ========================================================
    // AXI read side
    //
    // One word contains 4 Zones.
    // ========================================================
    input  wire [5:0]  rd_word_addr,
    output wire [31:0] rd_word_data
);

    // ========================================================
    // 192 ?? uint8
    // ========================================================

    reg [7:0] memory [0:191];

    integer i;

    // ========================================================
    // Write
    // ========================================================

    always @(posedge clk) begin

        if (!resetn) begin

            for (i = 0; i < 192; i = i + 1) begin
                memory[i] <= 8'd0;
            end

        end
        else begin

            if (wr_en) begin

                if (wr_addr < 8'd192)
                    memory[wr_addr]
                        <= wr_data;

            end

        end

    end

    // ========================================================
    // 32-bit Read
    //
    // word 0:
    //
    // [7:0]   zone 0
    // [15:8]  zone 1
    // [23:16] zone 2
    // [31:24] zone 3
    //
    // ========================================================

    wire [7:0] base_addr;

    assign base_addr =
        {
            rd_word_addr,
            2'b00
        };

    assign rd_word_data =
    {
        memory[base_addr + 8'd3],
        memory[base_addr + 8'd2],
        memory[base_addr + 8'd1],
        memory[base_addr + 8'd0]
    };

endmodule