`timescale 1ns / 1ps

module bias_rom #
(
    parameter integer DEPTH = 8,
    parameter integer ADDR_WIDTH = 3,

    parameter MEM_FILE = ""
)
(
    input  wire [ADDR_WIDTH-1:0] addr,

    output wire signed [31:0] data
);

    reg signed [31:0] memory [0:DEPTH-1];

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
        32'sd0;

endmodule