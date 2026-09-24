`timescale 1ns / 1ps

// ============================================================================
// Final Output Engine
//
// Frozen model mapping:
//
// OP9  MINIMUM(x, 127)  -> identity for INT8
// OP10 RELU             -> identity because real zero = INT8 -128
// OP11 QUANTIZE
//
//      INT8:
//          scale = 1/255
//          zp    = -128
//
//      UINT8:
//          scale = 1/255
//          zp    = 0
//
// Therefore:
//
//      uint8_output = int8_input + 128
//
// Two's-complement equivalent:
//
//      uint8_output = int8_input ^ 8'h80
//
// Input:
//      192 × signed INT8
//
// Output:
//      192 × UINT8 backlight map
// ============================================================================

module final_output_engine
(
    // ========================================================================
    // Clock / Reset
    // ========================================================================

    input  wire        clk,
    input  wire        resetn,

    // ========================================================================
    // Control
    // ========================================================================

    input  wire        start,

    output reg         busy,
    output reg         done,

    output reg [31:0]  cycle_count,

    // ========================================================================
    // Input Feature RAM
    //
    // OP8 output:
    // 8 × 24 × 1 = 192 signed INT8
    // ========================================================================

    output reg  [7:0]  input_rd_addr,

    input wire signed [7:0]
                       input_rd_data,

    // ========================================================================
    // Final Output Map RAM
    // ========================================================================

    output reg         output_wr_en,

    output reg  [7:0]  output_wr_addr,

    output reg  [7:0]  output_wr_data
);

    // ========================================================================
    // Number of zones
    // ========================================================================

    localparam integer NUM_OUTPUTS = 192;

    // ========================================================================
    // FSM
    // ========================================================================

    localparam [2:0]
        S_IDLE    = 3'd0,
        S_READ    = 3'd1,
        S_CONVERT = 3'd2,
        S_WRITE   = 3'd3,
        S_NEXT    = 3'd4,
        S_DONE    = 3'd5;

    reg [2:0] state;

    // ========================================================================
    // Index
    // ========================================================================

    reg [7:0] output_index;

    // ========================================================================
    // Input register
    // ========================================================================

    reg signed [7:0]
        input_value_reg;

    // ========================================================================
    // OP11 exact conversion
    //
    // signed INT8 [-128 .. 127]
    //
    // bit pattern:
    //
    //   80 -> 00
    //   81 -> 01
    //   ...
    //   FF -> 7F
    //   00 -> 80
    //   ...
    //   7F -> FF
    //
    // Therefore flip sign bit.
    // ========================================================================

    wire [7:0]
        converted_value;

    assign converted_value =
        input_value_reg[7:0]
        ^
        8'h80;

    // ========================================================================
    // Sequential FSM
    // ========================================================================

    always @(posedge clk) begin

        if (!resetn) begin

            state <= S_IDLE;

            busy <= 1'b0;
            done <= 1'b0;

            cycle_count <= 32'd0;

            output_index <= 8'd0;

            input_rd_addr <= 8'd0;

            input_value_reg <= 8'sd0;

            output_wr_en <= 1'b0;
            output_wr_addr <= 8'd0;
            output_wr_data <= 8'd0;

        end
        else begin

            // ------------------------------------------------
            // Default pulse signals
            // ------------------------------------------------

            done <= 1'b0;

            output_wr_en <= 1'b0;

            // ------------------------------------------------
            // Cycle counter
            // ------------------------------------------------

            if (busy) begin

                cycle_count <=
                    cycle_count + 1'b1;

            end

            // =================================================
            // FSM
            // =================================================

            case (state)

                // =================================================
                // IDLE
                // =================================================

                S_IDLE:
                begin

                    busy <= 1'b0;

                    if (start) begin

                        busy <= 1'b1;

                        cycle_count <= 32'd0;

                        output_index <= 8'd0;

                        input_rd_addr <= 8'd0;

                        state <= S_READ;

                    end

                end

                // =================================================
                // READ
                //
                // Current feature_ram uses combinational read.
                // Capture current INT8 OP8 value.
                // =================================================

                S_READ:
                begin

                    input_rd_addr <=
                        output_index;

                    input_value_reg <=
                        input_rd_data;

                    state <= S_CONVERT;

                end

                // =================================================
                // CONVERT
                //
                // OP9 identity
                // OP10 identity
                // OP11 INT8 -> UINT8
                // =================================================

                S_CONVERT:
                begin

                    output_wr_addr <=
                        output_index;

                    output_wr_data <=
                        converted_value;

                    state <= S_WRITE;

                end

                // =================================================
                // WRITE
                // =================================================

                S_WRITE:
                begin

                    output_wr_en <=
                        1'b1;

                    state <= S_NEXT;

                end

                // =================================================
                // NEXT
                // =================================================

                S_NEXT:
                begin

                    if (
                        output_index
                        ==
                        NUM_OUTPUTS - 1
                    ) begin

                        state <= S_DONE;

                    end
                    else begin

                        output_index <=
                            output_index + 1'b1;

                        input_rd_addr <=
                            output_index + 1'b1;

                        state <= S_READ;

                    end

                end

                // =================================================
                // DONE
                // =================================================

                S_DONE:
                begin

                    busy <= 1'b0;

                    done <= 1'b1;

                    state <= S_IDLE;

                end

                // =================================================
                // DEFAULT
                // =================================================

                default:
                begin

                    state <= S_IDLE;

                    busy <= 1'b0;

                end

            endcase

        end

    end

endmodule