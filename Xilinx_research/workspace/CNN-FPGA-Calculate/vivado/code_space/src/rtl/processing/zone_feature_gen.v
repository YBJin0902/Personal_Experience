`timescale 1ns / 1ps

// ============================================================================
// Zone Feature Generator
//
// Input:
//   192-zone accumulated statistics
//
// For each zone:
//
//   N    = count
//   S1   = sum_y
//   MAX  = max_y
//   S2   = sum_y2
//
// Feature 0:
//   mean_u8 = round_half_up(S1 / N)
//
// Feature 1:
//   max_u8 = MAX
//
// Feature 2:
//
//   var_num = N*S2 - S1^2
//   var_den = N^2 * 255
//
//   var_u8 = round_half_up(var_num / var_den)
//
// Output:
//
//   INT8 = UINT8 - 128
//
// Memory order:
//   NHWC
//
//   addr = zone*3 + channel
//
// ============================================================================

module zone_feature_gen
(
    // ========================================================================
    // Clock / reset
    // ========================================================================

    input  wire        clk,
    input  wire        resetn,

    // ========================================================================
    // Control
    // ========================================================================

    input  wire        start,

    output reg         busy,
    output reg         done,

    output reg         error,

    // ========================================================================
    // Accumulator statistics read port
    // ========================================================================

    output reg  [7:0]  stat_rd_addr,

    input  wire [31:0] stat_count,
    input  wire [39:0] stat_sum_y,
    input  wire [7:0]  stat_max_y,
    input  wire [47:0] stat_sum_y2,

    // ========================================================================
    // Feature write port
    //
    // 576 values => 10-bit address.
    // ========================================================================

    output reg         feature_wr_en,

    output reg  [9:0]  feature_wr_addr,

    output reg signed [7:0]
                        feature_wr_data
);

    // ========================================================================
    // Constants
    // ========================================================================

    localparam integer NUM_ZONES =
        192;

    localparam integer DIV_WIDTH =
        80;

    // ========================================================================
    // FSM
    // ========================================================================

    localparam [3:0]
        S_IDLE            = 4'd0,
        S_SET_ADDR        = 4'd1,
        S_CAPTURE         = 4'd2,
        S_MEAN_PREP       = 4'd3,
        S_MEAN_START      = 4'd4,
        S_MEAN_WAIT       = 4'd5,
        S_VAR_PREP        = 4'd6,
        S_VAR_START       = 4'd7,
        S_VAR_WAIT        = 4'd8,
        S_WRITE_MEAN      = 4'd9,
        S_WRITE_MAX       = 4'd10,
        S_WRITE_VAR       = 4'd11,
        S_NEXT_ZONE       = 4'd12,
        S_DONE            = 4'd13,
        S_ERROR           = 4'd14;

    reg [3:0]
        state;

    // ========================================================================
    // Zone counter
    // ========================================================================

    reg [7:0]
        zone_index;

    // ========================================================================
    // Captured accumulator statistics
    // ========================================================================

    reg [31:0]
        count_reg;

    reg [39:0]
        sum_y_reg;

    reg [7:0]
        max_y_reg;

    reg [47:0]
        sum_y2_reg;

    // ========================================================================
    // Integer arithmetic
    // ========================================================================

    // N * S2
    //
    // 32 × 48 = 80 bits

    wire [79:0]
        n_times_s2;

    assign n_times_s2 =
        count_reg
        *
        sum_y2_reg;


    // S1^2
    //
    // 40 × 40 = 80 bits

    wire [79:0]
        sum_y_squared;

    assign sum_y_squared =
        sum_y_reg
        *
        sum_y_reg;


    // Variance numerator

    wire [79:0]
        variance_numerator_calc;

    assign variance_numerator_calc =
        (
            n_times_s2
            >=
            sum_y_squared
        )
        ?
        (
            n_times_s2
            -
            sum_y_squared
        )
        :
        80'd0;


    // N^2
    //
    // 32 × 32 = 64 bits

    wire [63:0]
        count_squared;

    assign count_squared =
        count_reg
        *
        count_reg;


    // N^2 * 255
    //
    // 64 × 8 = 72 bits

    wire [71:0]
        variance_denominator_72;

    assign variance_denominator_72 =
        count_squared
        *
        8'd255;


    wire [79:0]
        variance_denominator_calc;

    assign variance_denominator_calc =
        {
            8'd0,
            variance_denominator_72
        };


    // ========================================================================
    // Shared divider
    // ========================================================================

    reg
        div_start;

    reg [79:0]
        div_numerator;

    reg [79:0]
        div_denominator;

    wire
        div_busy;

    wire
        div_done;

    wire [79:0]
        div_quotient;

    wire [79:0]
        div_remainder;

    wire [79:0]
        div_rounded_quotient;

    wire
        div_zero;


    udiv_round_half_up #
    (
        .WIDTH (
            DIV_WIDTH
        )
    )
    u_divider
    (
        .clk (
            clk
        ),

        .resetn (
            resetn
        ),

        .start (
            div_start
        ),

        .busy (
            div_busy
        ),

        .done (
            div_done
        ),

        .numerator (
            div_numerator
        ),

        .denominator (
            div_denominator
        ),

        .quotient (
            div_quotient
        ),

        .remainder (
            div_remainder
        ),

        .rounded_quotient (
            div_rounded_quotient
        ),

        .divide_by_zero (
            div_zero
        )
    );


    // ========================================================================
    // Feature result registers
    // ========================================================================

    reg [7:0]
        mean_u8_reg;

    reg [7:0]
        variance_u8_reg;


    // ========================================================================
    // Feature address
    //
    // zone * 3
    //
    // 3 = 2 + 1
    // ========================================================================

    wire [9:0]
        zone_feature_base;

    assign zone_feature_base =
        (
            {
                2'b00,
                zone_index
            }
            <<
            1
        )
        +
        {
            2'b00,
            zone_index
        };


    // ========================================================================
    // FSM
    // ========================================================================

    always @(posedge clk) begin

        if (!resetn) begin

            state <=
                S_IDLE;

            busy <=
                1'b0;

            done <=
                1'b0;

            error <=
                1'b0;

            zone_index <=
                8'd0;

            stat_rd_addr <=
                8'd0;

            count_reg <=
                32'd0;

            sum_y_reg <=
                40'd0;

            max_y_reg <=
                8'd0;

            sum_y2_reg <=
                48'd0;

            div_start <=
                1'b0;

            div_numerator <=
                80'd0;

            div_denominator <=
                80'd0;

            mean_u8_reg <=
                8'd0;

            variance_u8_reg <=
                8'd0;

            feature_wr_en <=
                1'b0;

            feature_wr_addr <=
                10'd0;

            feature_wr_data <=
                8'sd0;

        end
        else begin

            // ----------------------------------------------------------------
            // Default pulses
            // ----------------------------------------------------------------

            done <=
                1'b0;

            div_start <=
                1'b0;

            feature_wr_en <=
                1'b0;


            case (state)

                // ============================================================
                // IDLE
                // ============================================================

                S_IDLE: begin

                    busy <=
                        1'b0;

                    error <=
                        1'b0;

                    if (start) begin

                        busy <=
                            1'b1;

                        zone_index <=
                            8'd0;

                        state <=
                            S_SET_ADDR;

                    end

                end


                // ============================================================
                // Set accumulator read address
                // ============================================================

                S_SET_ADDR: begin

                    stat_rd_addr <=
                        zone_index;

                    state <=
                        S_CAPTURE;

                end


                // ============================================================
                // Capture statistics
                // ============================================================

                S_CAPTURE: begin

                    count_reg <=
                        stat_count;

                    sum_y_reg <=
                        stat_sum_y;

                    max_y_reg <=
                        stat_max_y;

                    sum_y2_reg <=
                        stat_sum_y2;

                    // Empty zone is illegal in our current image constraints.

                    if (
                        stat_count
                        ==
                        32'd0
                    ) begin

                        state <=
                            S_ERROR;

                    end
                    else begin

                        state <=
                            S_MEAN_PREP;

                    end

                end


                // ============================================================
                // Mean:
                //
                // sum_y / count
                // ============================================================

                S_MEAN_PREP: begin

                    div_numerator <=
                        {
                            40'd0,
                            sum_y_reg
                        };

                    div_denominator <=
                        {
                            48'd0,
                            count_reg
                        };

                    state <=
                        S_MEAN_START;

                end


                S_MEAN_START: begin

                    div_start <=
                        1'b1;

                    state <=
                        S_MEAN_WAIT;

                end


                S_MEAN_WAIT: begin

                    if (div_done) begin

                        if (div_zero) begin

                            state <=
                                S_ERROR;

                        end
                        else begin

                            // Mean cannot exceed 255.

                            if (
                                div_rounded_quotient
                                >
                                80'd255
                            ) begin

                                mean_u8_reg <=
                                    8'd255;

                            end
                            else begin

                                mean_u8_reg <=
                                    div_rounded_quotient[
                                        7:0
                                    ];

                            end

                            state <=
                                S_VAR_PREP;

                        end

                    end

                end


                // ============================================================
                // Variance
                // ============================================================

                S_VAR_PREP: begin

                    div_numerator <=
                        variance_numerator_calc;

                    div_denominator <=
                        variance_denominator_calc;

                    state <=
                        S_VAR_START;

                end


                S_VAR_START: begin

                    div_start <=
                        1'b1;

                    state <=
                        S_VAR_WAIT;

                end


                S_VAR_WAIT: begin

                    if (div_done) begin

                        if (div_zero) begin

                            state <=
                                S_ERROR;

                        end
                        else begin

                            if (
                                div_rounded_quotient
                                >
                                80'd255
                            ) begin

                                variance_u8_reg <=
                                    8'd255;

                            end
                            else begin

                                variance_u8_reg <=
                                    div_rounded_quotient[
                                        7:0
                                    ];

                            end

                            state <=
                                S_WRITE_MEAN;

                        end

                    end

                end


                // ============================================================
                // Write Mean
                //
                // UINT8 -> INT8:
                //
                // xor 0x80
                // ============================================================

                S_WRITE_MEAN: begin

                    feature_wr_en <=
                        1'b1;

                    feature_wr_addr <=
                        zone_feature_base;

                    feature_wr_data <=
                        $signed(
                            mean_u8_reg
                            ^
                            8'h80
                        );

                    state <=
                        S_WRITE_MAX;

                end


                // ============================================================
                // Write Max
                // ============================================================

                S_WRITE_MAX: begin

                    feature_wr_en <=
                        1'b1;

                    feature_wr_addr <=
                        zone_feature_base
                        +
                        10'd1;

                    feature_wr_data <=
                        $signed(
                            max_y_reg
                            ^
                            8'h80
                        );

                    state <=
                        S_WRITE_VAR;

                end


                // ============================================================
                // Write Variance
                // ============================================================

                S_WRITE_VAR: begin

                    feature_wr_en <=
                        1'b1;

                    feature_wr_addr <=
                        zone_feature_base
                        +
                        10'd2;

                    feature_wr_data <=
                        $signed(
                            variance_u8_reg
                            ^
                            8'h80
                        );

                    state <=
                        S_NEXT_ZONE;

                end


                // ============================================================
                // Next zone
                // ============================================================

                S_NEXT_ZONE: begin

                    if (
                        zone_index
                        ==
                        NUM_ZONES - 1
                    ) begin

                        state <=
                            S_DONE;

                    end
                    else begin

                        zone_index <=
                            zone_index
                            +
                            1'b1;

                        state <=
                            S_SET_ADDR;

                    end

                end


                // ============================================================
                // DONE
                // ============================================================

                S_DONE: begin

                    busy <=
                        1'b0;

                    done <=
                        1'b1;

                    state <=
                        S_IDLE;

                end


                // ============================================================
                // ERROR
                // ============================================================

                S_ERROR: begin

                    busy <=
                        1'b0;

                    error <=
                        1'b1;

                    done <=
                        1'b1;

                    state <=
                        S_IDLE;

                end


                // ============================================================
                // Default
                // ============================================================

                default: begin

                    state <=
                        S_ERROR;

                end

            endcase

        end

    end

endmodule