`timescale 1ns / 1ps

module weight_rom #
(
    parameter integer DEPTH = 216,
    parameter integer ADDR_WIDTH = 8,

    parameter MEM_FILE = ""
)
(
    input  wire [ADDR_WIDTH-1:0] addr,

    output wire signed [7:0] data
);

    reg signed [7:0] memory [0:DEPTH-1];

    initial begin

        if (MEM_FILE != "") begin

            $readmemh(
                MEM_FILE,
                memory
            );

        end

    end

    assign data =
        (addr < DEPTH)
        ?
        memory[addr]
        :
        8'sd0;

endmodule