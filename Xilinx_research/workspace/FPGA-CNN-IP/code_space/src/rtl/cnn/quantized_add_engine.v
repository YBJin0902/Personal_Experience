`timescale 1ns / 1ps

// ============================================================================
// Quantized ADD Sequential Engine
//
// Wraps the already verified combinational quantized_add.v.
//
// Flow:
//
//   RAM A[index]
//       +
//   RAM B[index]
//       ↓
//   quantized_add
//       ↓
//   RAM OUT[index]
//
// Supported:
//   OP5 : 1536 elements
//   OP8 :  192 elements
// ============================================================================

module quantized_add_engine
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

    input  wire [10:0] element_count,

    output reg         busy,
    output reg         done,

    output reg [31:0]  cycle_count,

    // ========================================================================
    // Quantization parameters
    // ========================================================================

    input wire signed [31:0]
        cfg_a_zero_point,

    input wire signed [31:0]
        cfg_b_zero_point,

    input wire signed [31:0]
        cfg_a_multiplier,

    input wire signed [7:0]
        cfg_a_shift,

    input wire signed [31:0]
        cfg_b_multiplier,

    input wire signed [7:0]
        cfg_b_shift,

    input wire signed [31:0]
        cfg_output_multiplier,

    input wire signed [7:0]
        cfg_output_shift,

    input wire signed [31:0]
        cfg_output_zero_point,

    input wire signed [31:0]
        cfg_activation_min,

    input wire signed [31:0]
        cfg_activation_max,

    // ========================================================================
    // Input RAM A
    // ========================================================================

    output reg  [10:0] a_rd_addr,

    input wire signed [7:0]
        a_rd_data,

    // ========================================================================
    // Input RAM B
    // ========================================================================

    output reg  [10:0] b_rd_addr,

    input wire signed [7:0]
        b_rd_data,

    // ========================================================================
    // Output RAM
    // ========================================================================

    output reg         output_wr_en,

    output reg [10:0]  output_wr_addr,

    output reg signed [7:0]
        output_wr_data
);

    // ========================================================================
    // FSM
    // ========================================================================

    localparam [2:0]
        S_IDLE  = 3'd0,
        S_READ  = 3'd1,
        S_CALC  = 3'd2,
        S_WRITE = 3'd3,
        S_NEXT  = 3'd4,
        S_DONE  = 3'd5;

    reg [2:0] state;

    // ========================================================================
    // Element index
    // ========================================================================

    reg [10:0] element_index;

    // ========================================================================
    // Input registers
    // ========================================================================

    reg signed [7:0] input_a_reg;
    reg signed [7:0] input_b_reg;

    // ========================================================================
    // Combinational quantized ADD core
    // ========================================================================

    wire signed [7:0] add_result;

    quantized_add
    u_quantized_add
    (
        .input_a (
            input_a_reg
        ),

        .input_b (
            input_b_reg
        ),

        .input_a_zero_point (
            cfg_a_zero_point
        ),

        .input_b_zero_point (
            cfg_b_zero_point
        ),

        .input_a_multiplier (
            cfg_a_multiplier
        ),

        .input_a_shift (
            cfg_a_shift
        ),

        .input_b_multiplier (
            cfg_b_multiplier
        ),

        .input_b_shift (
            cfg_b_shift
        ),

        .output_multiplier (
            cfg_output_multiplier
        ),

        .output_shift (
            cfg_output_shift
        ),

        .output_zero_point (
            cfg_output_zero_point
        ),

        .activation_min (
            cfg_activation_min
        ),

        .activation_max (
            cfg_activation_max
        ),

        .output_data (
            add_result
        )
    );

    // ========================================================================
    // Sequential FSM
    // ========================================================================

    always @(posedge clk) begin

        if (!resetn) begin

            state <= S_IDLE;

            busy <= 1'b0;
            done <= 1'b0;

            cycle_count <= 32'd0;

            element_index <= 11'd0;

            a_rd_addr <= 11'd0;
            b_rd_addr <= 11'd0;

            input_a_reg <= 8'sd0;
            input_b_reg <= 8'sd0;

            output_wr_en <= 1'b0;
            output_wr_addr <= 11'd0;
            output_wr_data <= 8'sd0;

        end
        else begin

            // =================================================
            // Default one-cycle signals
            // =================================================

            done <= 1'b0;
            output_wr_en <= 1'b0;

            if (busy)
                cycle_count <=
                    cycle_count + 1'b1;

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

                        element_index <= 11'd0;

                        a_rd_addr <= 11'd0;
                        b_rd_addr <= 11'd0;

                        state <= S_READ;

                    end

                end

                // =================================================
                // READ
                //
                // Current RAMs use combinational read.
                //
                // Address is already element_index.
                // Capture A/B into registers.
                // =================================================

                S_READ:
                begin

                    a_rd_addr <=
                        element_index;

                    b_rd_addr <=
                        element_index;

                    input_a_reg <=
                        a_rd_data;

                    input_b_reg <=
                        b_rd_data;

                    state <= S_CALC;

                end

                // =================================================
                // CALC
                //
                // quantized_add.v is combinational.
                //
                // input_a_reg/input_b_reg now contain the current
                // element.
                // =================================================

                S_CALC:
                begin

                    output_wr_data <=
                        add_result;

                    output_wr_addr <=
                        element_index;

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
                        element_index
                        ==
                        element_count - 1'b1
                    ) begin

                        state <= S_DONE;

                    end
                    else begin

                        element_index <=
                            element_index + 1'b1;

                        a_rd_addr <=
                            element_index + 1'b1;

                        b_rd_addr <=
                            element_index + 1'b1;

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
                // Default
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