`timescale 1ns / 1ps

// ============================================================================
// Generic INT8 Quantized Convolution Engine
//
// Current supported configuration:
//
//   - NHWC activation layout
//   - OHWI weight layout
//   - Kernel 1x1 / 3x3
//   - Stride = 1
//   - SAME padding
//   - Cin <= 8
//   - Cout <= 8
//   - Signed INT8 activation / weight
//   - Signed INT9 centered activation
//   - Signed INT32 bias / accumulator
//   - Per-output-channel requantization
//
// Primary Phase-4 target:
//   OP2 Conv1
//   8x24x3 -> 8x24x8
// ============================================================================

module conv_engine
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
    // Layer configuration
    // ========================================================================

    input wire [7:0]   cfg_height,
    input wire [7:0]   cfg_width,

    input wire [3:0]   cfg_input_channels,
    input wire [3:0]   cfg_output_channels,

    input wire [2:0]   cfg_kernel_h,
    input wire [2:0]   cfg_kernel_w,

    input wire signed [7:0]
                       cfg_input_zero_point,

    input wire signed [31:0]
                       cfg_output_zero_point,

    input wire signed [31:0]
                       cfg_activation_min,

    input wire signed [31:0]
                       cfg_activation_max,

    // ========================================================================
    // Input Feature RAM
    // ========================================================================

    output reg  [10:0] input_rd_addr,

    input wire signed [7:0]
                       input_rd_data,

    // ========================================================================
    // Weight ROM
    // ========================================================================

    output reg  [10:0] weight_rd_addr,

    input wire signed [7:0]
                       weight_rd_data,

    // ========================================================================
    // Bias ROM
    // ========================================================================

    output wire [2:0] bias_rd_addr,

    input wire signed [31:0]
                      bias_rd_data,

    // ========================================================================
    // QParam ROM
    // ========================================================================

    output wire [2:0] qparam_rd_addr,

    input wire signed [31:0]
                      qparam_multiplier,

    input wire signed [7:0]
                      qparam_shift,

    // ========================================================================
    // Output Feature RAM
    // ========================================================================

    output reg         output_wr_en,

    output reg [10:0]  output_wr_addr,

    output reg signed [7:0]
                       output_wr_data
);

    // ========================================================================
    // FSM
    // ========================================================================

    localparam [3:0]
        S_IDLE          = 4'd0,
        S_LOAD_BIAS     = 4'd1,
        S_PREP_KERNEL   = 4'd2,
        S_LOAD_CHANNEL  = 4'd3,
        S_MAC_ACCUM     = 4'd4,
        S_REQUANT       = 4'd5,
        S_WRITE_OUTPUT  = 4'd6,
        S_NEXT_OUTPUT   = 4'd7,
        S_DONE          = 4'd8;

    reg [3:0] state;

    // ========================================================================
    // Output coordinates
    // ========================================================================

    reg [7:0] out_y;
    reg [7:0] out_x;

    reg [3:0] out_channel;

    // ========================================================================
    // Kernel coordinates
    // ========================================================================

    reg [2:0] kernel_y;
    reg [2:0] kernel_x;

    // ========================================================================
    // Input channel
    // ========================================================================

    reg [3:0] input_channel;

    // ========================================================================
    // MAC lane registers
    // ========================================================================

    reg signed [8:0] mac_in0;
    reg signed [8:0] mac_in1;
    reg signed [8:0] mac_in2;
    reg signed [8:0] mac_in3;

    reg signed [8:0] mac_in4;
    reg signed [8:0] mac_in5;
    reg signed [8:0] mac_in6;
    reg signed [8:0] mac_in7;

    reg signed [7:0] mac_w0;
    reg signed [7:0] mac_w1;
    reg signed [7:0] mac_w2;
    reg signed [7:0] mac_w3;

    reg signed [7:0] mac_w4;
    reg signed [7:0] mac_w5;
    reg signed [7:0] mac_w6;
    reg signed [7:0] mac_w7;

    // ========================================================================
    // MAC
    // ========================================================================

    wire signed [31:0] mac_sum;

    mac8 u_mac8
    (
        .in0     (mac_in0),
        .in1     (mac_in1),
        .in2     (mac_in2),
        .in3     (mac_in3),

        .in4     (mac_in4),
        .in5     (mac_in5),
        .in6     (mac_in6),
        .in7     (mac_in7),

        .weight0 (mac_w0),
        .weight1 (mac_w1),
        .weight2 (mac_w2),
        .weight3 (mac_w3),

        .weight4 (mac_w4),
        .weight5 (mac_w5),
        .weight6 (mac_w6),
        .weight7 (mac_w7),

        .mac_sum (mac_sum)
    );

    // ========================================================================
    // INT32 accumulator
    // ========================================================================

    reg signed [31:0] accumulator;

    // ========================================================================
    // Requantize
    // ========================================================================

    wire signed [7:0] requantized_data;

    requantize u_requantize
    (
        .accumulator (
            accumulator
        ),

        .multiplier (
            qparam_multiplier
        ),

        .shift (
            qparam_shift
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
            requantized_data
        )
    );

    // ========================================================================
    // Bias / QParam address
    //
    // Per-output-channel parameters.
    // ========================================================================

    assign bias_rd_addr =
        out_channel[2:0];

    assign qparam_rd_addr =
        out_channel[2:0];

    // ========================================================================
    // Input coordinate calculation
    //
    // SAME padding:
    //
    // iy = oy + ky - floor(KH/2)
    // ix = ox + kx - floor(KW/2)
    // ========================================================================

    integer calc_input_y;
    integer calc_input_x;

    integer padding_y;
    integer padding_x;

    reg input_in_bounds;

    integer input_addr_calc;
    integer weight_addr_calc;
    integer output_addr_calc;

    // ========================================================================
    // Address generation
    // ========================================================================

    always @(*) begin

        // ----------------------------------------------------
        // Padding size
        // ----------------------------------------------------

        padding_y =
            cfg_kernel_h >> 1;

        padding_x =
            cfg_kernel_w >> 1;

        // ----------------------------------------------------
        // Input coordinates
        // ----------------------------------------------------

        calc_input_y =
            out_y
            +
            kernel_y
            -
            padding_y;

        calc_input_x =
            out_x
            +
            kernel_x
            -
            padding_x;

        // ----------------------------------------------------
        // Boundary
        // ----------------------------------------------------

        if (
            calc_input_y >= 0
            &&
            calc_input_y < cfg_height
            &&
            calc_input_x >= 0
            &&
            calc_input_x < cfg_width
        ) begin

            input_in_bounds =
                1'b1;

        end
        else begin

            input_in_bounds =
                1'b0;

        end

        // ----------------------------------------------------
        // NHWC Feature Address
        //
        // ((Y * W) + X) * Cin + C
        // ----------------------------------------------------

        if (input_in_bounds) begin

            input_addr_calc =
                (
                    (
                        calc_input_y
                        *
                        cfg_width
                    )
                    +
                    calc_input_x
                )
                *
                cfg_input_channels
                +
                input_channel;

        end
        else begin

            input_addr_calc = 0;

        end

        input_rd_addr =
            input_addr_calc[10:0];

        // ----------------------------------------------------
        // OHWI Weight Address
        //
        // (((OC * KH + KY) * KW + KX) * Cin + IC)
        // ----------------------------------------------------

        weight_addr_calc =
            (
                (
                    (
                        out_channel
                        *
                        cfg_kernel_h
                    )
                    +
                    kernel_y
                )
                *
                cfg_kernel_w
                +
                kernel_x
            )
            *
            cfg_input_channels
            +
            input_channel;

        weight_rd_addr =
            weight_addr_calc[10:0];

        // ----------------------------------------------------
        // NHWC Output Address
        //
        // ((OY * W) + OX) * Cout + OC
        // ----------------------------------------------------

        output_addr_calc =
            (
                (
                    out_y
                    *
                    cfg_width
                )
                +
                out_x
            )
            *
            cfg_output_channels
            +
            out_channel;

    end

    // ========================================================================
    // Center input
    //
    // raw INT8 - input zero point
    //
    // Both operands are explicitly extended to 9 bits.
    // ========================================================================

    wire signed [8:0] input_data_ext;

    wire signed [8:0] input_zero_point_ext;

    wire signed [8:0] centered_input;

    assign input_data_ext =
    {
        input_rd_data[7],
        input_rd_data
    };

    assign input_zero_point_ext =
    {
        cfg_input_zero_point[7],
        cfg_input_zero_point
    };

    assign centered_input =
        input_data_ext
        -
        input_zero_point_ext;

    // ========================================================================
    // Sequential FSM
    // ========================================================================

    always @(posedge clk) begin

        if (!resetn) begin

            state <= S_IDLE;

            busy <= 1'b0;
            done <= 1'b0;

            cycle_count <= 32'd0;

            out_y <= 0;
            out_x <= 0;
            out_channel <= 0;

            kernel_y <= 0;
            kernel_x <= 0;

            input_channel <= 0;

            accumulator <= 0;

            output_wr_en <= 1'b0;
            output_wr_addr <= 0;
            output_wr_data <= 0;

            mac_in0 <= 0;
            mac_in1 <= 0;
            mac_in2 <= 0;
            mac_in3 <= 0;

            mac_in4 <= 0;
            mac_in5 <= 0;
            mac_in6 <= 0;
            mac_in7 <= 0;

            mac_w0 <= 0;
            mac_w1 <= 0;
            mac_w2 <= 0;
            mac_w3 <= 0;

            mac_w4 <= 0;
            mac_w5 <= 0;
            mac_w6 <= 0;
            mac_w7 <= 0;

        end
        else begin

            // ------------------------------------------------
            // Default one-cycle pulses
            // ------------------------------------------------

            done <= 1'b0;

            output_wr_en <= 1'b0;

            // ------------------------------------------------
            // Cycle counter
            // ------------------------------------------------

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

                        out_y <= 0;
                        out_x <= 0;
                        out_channel <= 0;

                        kernel_y <= 0;
                        kernel_x <= 0;

                        input_channel <= 0;

                        state <= S_LOAD_BIAS;

                    end

                end

                // =================================================
                // LOAD BIAS
                //
                // ACC = bias[OC]
                // =================================================

                S_LOAD_BIAS:
                begin

                    accumulator <=
                        bias_rd_data;

                    kernel_y <= 0;
                    kernel_x <= 0;

                    input_channel <= 0;

                    state <= S_PREP_KERNEL;

                end

                // =================================================
                // PREP KERNEL
                //
                // Clear all 8 MAC lanes.
                //
                // Then LOAD_CHANNEL will fill Cin active lanes.
                // =================================================

                S_PREP_KERNEL:
                begin

                    mac_in0 <= 0;
                    mac_in1 <= 0;
                    mac_in2 <= 0;
                    mac_in3 <= 0;

                    mac_in4 <= 0;
                    mac_in5 <= 0;
                    mac_in6 <= 0;
                    mac_in7 <= 0;

                    mac_w0 <= 0;
                    mac_w1 <= 0;
                    mac_w2 <= 0;
                    mac_w3 <= 0;

                    mac_w4 <= 0;
                    mac_w5 <= 0;
                    mac_w6 <= 0;
                    mac_w7 <= 0;

                    input_channel <= 0;

                    state <= S_LOAD_CHANNEL;

                end

                // =================================================
                // LOAD CHANNEL
                //
                // Capture one activation / weight pair each cycle.
                //
                // For padding:
                //
                // centered activation = 0
                //
                // because quantized real-zero becomes zero after
                // subtracting input zero point.
                // =================================================

                S_LOAD_CHANNEL:
                begin

                    case (input_channel)

                        4'd0:
                        begin

                            if (input_in_bounds)
                                mac_in0 <=
                                    centered_input;
                            else
                                mac_in0 <=
                                    9'sd0;

                            mac_w0 <=
                                weight_rd_data;

                        end

                        4'd1:
                        begin

                            if (input_in_bounds)
                                mac_in1 <=
                                    centered_input;
                            else
                                mac_in1 <=
                                    9'sd0;

                            mac_w1 <=
                                weight_rd_data;

                        end

                        4'd2:
                        begin

                            if (input_in_bounds)
                                mac_in2 <=
                                    centered_input;
                            else
                                mac_in2 <=
                                    9'sd0;

                            mac_w2 <=
                                weight_rd_data;

                        end

                        4'd3:
                        begin

                            if (input_in_bounds)
                                mac_in3 <=
                                    centered_input;
                            else
                                mac_in3 <=
                                    9'sd0;

                            mac_w3 <=
                                weight_rd_data;

                        end

                        4'd4:
                        begin

                            if (input_in_bounds)
                                mac_in4 <=
                                    centered_input;
                            else
                                mac_in4 <=
                                    9'sd0;

                            mac_w4 <=
                                weight_rd_data;

                        end

                        4'd5:
                        begin

                            if (input_in_bounds)
                                mac_in5 <=
                                    centered_input;
                            else
                                mac_in5 <=
                                    9'sd0;

                            mac_w5 <=
                                weight_rd_data;

                        end

                        4'd6:
                        begin

                            if (input_in_bounds)
                                mac_in6 <=
                                    centered_input;
                            else
                                mac_in6 <=
                                    9'sd0;

                            mac_w6 <=
                                weight_rd_data;

                        end

                        4'd7:
                        begin

                            if (input_in_bounds)
                                mac_in7 <=
                                    centered_input;
                            else
                                mac_in7 <=
                                    9'sd0;

                            mac_w7 <=
                                weight_rd_data;

                        end

                    endcase

                    // -----------------------------------------
                    // Last active input channel?
                    // -----------------------------------------

                    if (
                        input_channel
                        ==
                        cfg_input_channels - 1
                    ) begin

                        state <=
                            S_MAC_ACCUM;

                    end
                    else begin

                        input_channel <=
                            input_channel + 1'b1;

                    end

                end

                // =================================================
                // MAC ACCUM
                //
                // mac8 is combinational.
                //
                // At this point all active lane registers were
                // loaded during the previous cycles.
                // =================================================

                S_MAC_ACCUM:
                begin

                    accumulator <=
                        accumulator
                        +
                        mac_sum;

                    // -----------------------------------------
                    // Last kernel position?
                    // -----------------------------------------

                    if (
                        kernel_y
                        ==
                        cfg_kernel_h - 1
                        &&
                        kernel_x
                        ==
                        cfg_kernel_w - 1
                    ) begin

                        // IMPORTANT:
                        //
                        // accumulator receives the final mac_sum
                        // on this clock edge.
                        //
                        // REQUANT is entered next cycle, so the
                        // requantize module sees the updated ACC.
                        //
                        state <=
                            S_REQUANT;

                    end
                    else begin

                        // -------------------------------------
                        // Advance KX / KY
                        // -------------------------------------

                        if (
                            kernel_x
                            ==
                            cfg_kernel_w - 1
                        ) begin

                            kernel_x <= 0;

                            kernel_y <=
                                kernel_y + 1'b1;

                        end
                        else begin

                            kernel_x <=
                                kernel_x + 1'b1;

                        end

                        state <=
                            S_PREP_KERNEL;

                    end

                end

                // =================================================
                // REQUANT
                //
                // Capture combinational requantize result.
                // =================================================

                S_REQUANT:
                begin

                    output_wr_data <=
                        requantized_data;

                    output_wr_addr <=
                        output_addr_calc[10:0];

                    state <=
                        S_WRITE_OUTPUT;

                end

                // =================================================
                // WRITE OUTPUT
                // =================================================

                S_WRITE_OUTPUT:
                begin

                    output_wr_en <=
                        1'b1;

                    state <=
                        S_NEXT_OUTPUT;

                end

                // =================================================
                // NEXT OUTPUT
                //
                // Loop:
                //
                // OC fastest
                // then X
                // then Y
                //
                // This produces NHWC output layout.
                // =================================================

                S_NEXT_OUTPUT:
                begin

                    if (
                        out_channel
                        <
                        cfg_output_channels - 1
                    ) begin

                        out_channel <=
                            out_channel + 1'b1;

                        state <=
                            S_LOAD_BIAS;

                    end
                    else begin

                        out_channel <= 0;

                        if (
                            out_x
                            <
                            cfg_width - 1
                        ) begin

                            out_x <=
                                out_x + 1'b1;

                            state <=
                                S_LOAD_BIAS;

                        end
                        else begin

                            out_x <= 0;

                            if (
                                out_y
                                <
                                cfg_height - 1
                            ) begin

                                out_y <=
                                    out_y + 1'b1;

                                state <=
                                    S_LOAD_BIAS;

                            end
                            else begin

                                state <=
                                    S_DONE;

                            end

                        end

                    end

                end

                // =================================================
                // DONE
                // =================================================

                S_DONE:
                begin

                    busy <= 1'b0;

                    done <= 1'b1;

                    state <=
                        S_IDLE;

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