`timescale 1ns / 1ps

module qparam_rom #
(
    parameter integer DEPTH = 8,
    parameter integer ADDR_WIDTH = 3,

    parameter MULT_FILE = "",
    parameter SHIFT_FILE = ""
)
(
    input  wire [ADDR_WIDTH-1:0] addr,

    output wire signed [31:0] multiplier,
    output wire signed [7:0]  shift
);

    reg signed [31:0] multiplier_memory [0:DEPTH-1];

    reg signed [7:0] shift_memory [0:DEPTH-1];

    initial begin

        if (MULT_FILE != "") begin

            $readmemh(
                MULT_FILE,
                multiplier_memory
            );

        end

        if (SHIFT_FILE != "") begin

            $readmemh(
                SHIFT_FILE,
                shift_memory
            );

        end

    end

    assign multiplier =
        (addr < DEPTH)
        ?
        multiplier_memory[addr]
        :
        32'sd0;

    assign shift =
        (addr < DEPTH)
        ?
        shift_memory[addr]
        :
        8'sd0;

endmodule