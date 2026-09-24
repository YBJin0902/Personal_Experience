`timescale 1ns / 1ps

// Canonical integration set: 2026-09-15
// Register-map/debug compatible set. Keep these five files together.
// ============================================================================


// ============================================================================
// Adaptive Zone CNN Preprocessing Pipeline
//
// RGB888
//   ??
// RGB -> Y8
//   ??
// Adaptive Zone Mapper
//   ??
// Zone Accumulator
//   ??
// Zone Feature Generator
//   ??
// 576 x INT8 NHWC feature stream
//
// Frozen feature order:
//
// zone 0:
//   addr 0 Mean
//   addr 1 Max
//   addr 2 Variance
//
// ...
//
// zone 191:
//   addr 573 Mean
//   addr 574 Max
//   addr 575 Variance
//
// ============================================================================

module preprocessing_pipeline
(
    // ========================================================================
    // Clock / Reset
    // ========================================================================

    input  wire        clk,
    input  wire        resetn,

    // ========================================================================
    // Frame control
    // ========================================================================

    input  wire        start,

    input  wire [15:0] image_width,
    input  wire [15:0] image_height,

    output reg         busy,
    output reg         ready_for_pixels,
    output reg         done,
    output reg         error,

    // ========================================================================
    // RGB pixel input
    //
    // Raster order:
    //
    // (0,0), (1,0), ...
    //
    // Pixel is consumed when:
    //
    //   pixel_valid && ready_for_pixels
    // ========================================================================

    input  wire        pixel_valid,

    input  wire [15:0] pixel_x,
    input  wire [15:0] pixel_y,

    input  wire [7:0]  pixel_r,
    input  wire [7:0]  pixel_g,
    input  wire [7:0]  pixel_b,

    // Pulse after the final pixel has been presented.
    input  wire        frame_end,

    // ========================================================================
    // Feature output
    // ========================================================================

    output wire        feature_wr_en,

    output wire [9:0]  feature_wr_addr,

    output wire signed [7:0]
                       feature_wr_data,

    // ========================================================================
    // Debug outputs
    // ========================================================================

    output wire [3:0]  debug_state,
    output wire        debug_accumulator_clear_busy,
    output wire        debug_accumulator_clear_done
);

    // ========================================================================
    // FSM
    // ========================================================================

    localparam [3:0]
        S_IDLE          = 4'd0,
        S_CLEAR_START   = 4'd1,
        S_CLEAR_WAIT    = 4'd2,
        S_MAPPER_START  = 4'd3,
        S_RECEIVE       = 4'd4,
        S_FLUSH         = 4'd5,
        S_FEATURE_START = 4'd6,
        S_FEATURE_WAIT  = 4'd7,
        S_DONE          = 4'd8,
        S_ERROR         = 4'd9;

    reg [3:0]
        state;

    assign debug_state =
        state;


    // ========================================================================
    // Accepted pixel
    // ========================================================================

    wire pixel_accept;

    assign pixel_accept =
        pixel_valid
        &&
        ready_for_pixels;


    // ========================================================================
    // RGB -> Y
    // ========================================================================

    wire [7:0]
        rgb_y;

    rgb_to_y
    u_rgb_to_y
    (
        .r (
            pixel_r
        ),

        .g (
            pixel_g
        ),

        .b (
            pixel_b
        ),

        .y (
            rgb_y
        )
    );


    // ========================================================================
    // Y pipeline register
    //
    // zone_mapper output is registered.
    //
    // Store Y on the same edge on which mapper consumes the pixel.
    //
    // On the next edge:
    //
    // mapper zone_id and y_pipe correspond to the SAME pixel.
    // ========================================================================

    reg [7:0]
        y_pipe;

    always @(posedge clk) begin

        if (!resetn) begin

            y_pipe <=
                8'd0;

        end
        else if (
            pixel_accept
        ) begin

            y_pipe <=
                rgb_y;

        end

    end


    // ========================================================================
    // Zone Mapper
    // ========================================================================

    reg mapper_frame_start;

    wire mapper_zone_valid;

    wire [4:0]
        mapper_zone_x;

    wire [2:0]
        mapper_zone_y;

    wire [7:0]
        mapper_zone_id;


    zone_mapper
    u_zone_mapper
    (
        .clk (
            clk
        ),

        .resetn (
            resetn
        ),

        .image_width (
            image_width
        ),

        .image_height (
            image_height
        ),

        .frame_start (
            mapper_frame_start
        ),

        .pixel_valid (
            pixel_accept
        ),

        .pixel_x (
            pixel_x
        ),

        .pixel_y (
            pixel_y
        ),

        .zone_valid (
            mapper_zone_valid
        ),

        .zone_x (
            mapper_zone_x
        ),

        .zone_y (
            mapper_zone_y
        ),

        .zone_id (
            mapper_zone_id
        )
    );


    // ========================================================================
    // Accumulator
    // ========================================================================

    reg accumulator_clear_start;

    wire accumulator_clear_busy;
    wire accumulator_clear_done;

    assign debug_accumulator_clear_busy =
        accumulator_clear_busy;

    assign debug_accumulator_clear_done =
        accumulator_clear_done;

    wire [7:0]
        accumulator_stat_rd_addr;

    wire [31:0]
        accumulator_stat_count;

    wire [39:0]
        accumulator_stat_sum_y;

    wire [7:0]
        accumulator_stat_max_y;

    wire [47:0]
        accumulator_stat_sum_y2;


    zone_accumulator
    u_zone_accumulator
    (
        .clk (
            clk
        ),

        .resetn (
            resetn
        ),

        .clear_start (
            accumulator_clear_start
        ),

        .clear_busy (
            accumulator_clear_busy
        ),

        .clear_done (
            accumulator_clear_done
        ),

        // -------------------------------------------------------------
        // Important:
        //
        // mapper_zone_valid and y_pipe are aligned.
        // -------------------------------------------------------------

        .pixel_valid (
            mapper_zone_valid
        ),

        .zone_id (
            mapper_zone_id
        ),

        .y_value (
            y_pipe
        ),

        .stat_rd_addr (
            accumulator_stat_rd_addr
        ),

        .stat_count (
            accumulator_stat_count
        ),

        .stat_sum_y (
            accumulator_stat_sum_y
        ),

        .stat_max_y (
            accumulator_stat_max_y
        ),

        .stat_sum_y2 (
            accumulator_stat_sum_y2
        )
    );


    // ========================================================================
    // Feature generator
    // ========================================================================

    reg feature_start;

    wire feature_busy;
    wire feature_done;
    wire feature_error;


    zone_feature_gen
    u_zone_feature_gen
    (
        .clk (
            clk
        ),

        .resetn (
            resetn
        ),

        .start (
            feature_start
        ),

        .busy (
            feature_busy
        ),

        .done (
            feature_done
        ),

        .error (
            feature_error
        ),

        .stat_rd_addr (
            accumulator_stat_rd_addr
        ),

        .stat_count (
            accumulator_stat_count
        ),

        .stat_sum_y (
            accumulator_stat_sum_y
        ),

        .stat_max_y (
            accumulator_stat_max_y
        ),

        .stat_sum_y2 (
            accumulator_stat_sum_y2
        ),

        .feature_wr_en (
            feature_wr_en
        ),

        .feature_wr_addr (
            feature_wr_addr
        ),

        .feature_wr_data (
            feature_wr_data
        )
    );


    // ========================================================================
    // Control FSM
    // ========================================================================

    always @(posedge clk) begin

        if (!resetn) begin

            state <=
                S_IDLE;

            busy <=
                1'b0;

            ready_for_pixels <=
                1'b0;

            done <=
                1'b0;

            error <=
                1'b0;

            accumulator_clear_start <=
                1'b0;

            mapper_frame_start <=
                1'b0;

            feature_start <=
                1'b0;

        end
        else begin

            // ----------------------------------------------------------------
            // Default pulses
            // ----------------------------------------------------------------

            done <=
                1'b0;

            accumulator_clear_start <=
                1'b0;

            mapper_frame_start <=
                1'b0;

            feature_start <=
                1'b0;


            case (state)

                // ============================================================
                // IDLE
                // ============================================================

                S_IDLE: begin

                    busy <=
                        1'b0;

                    ready_for_pixels <=
                        1'b0;

                    error <=
                        1'b0;

                    if (start) begin

                        busy <=
                            1'b1;

                        state <=
                            S_CLEAR_START;

                    end

                end


                // ============================================================
                // Clear accumulator
                // ============================================================

                S_CLEAR_START: begin

                    accumulator_clear_start <=
                        1'b1;

                    state <=
                        S_CLEAR_WAIT;

                end


                S_CLEAR_WAIT: begin

                    if (
                        accumulator_clear_done
                    ) begin

                        state <=
                            S_MAPPER_START;

                    end

                end


                // ============================================================
                // Reset mapper to zone (0,0)
                // ============================================================

                S_MAPPER_START: begin

                    mapper_frame_start <=
                        1'b1;

                    state <=
                        S_RECEIVE;

                end


                // ============================================================
                // Receive pixels
                // ============================================================

                S_RECEIVE: begin

                    ready_for_pixels <=
                        1'b1;

                    if (
                        frame_end
                    ) begin

                        ready_for_pixels <=
                            1'b0;

                        state <=
                            S_FLUSH;

                    end

                end


                // ============================================================
                // Flush final mapper/Y pipeline sample.
                //
                // The last accepted pixel entered mapper/y_pipe on the
                // previous clock.
                //
                // During this state accumulator sees that final registered
                // zone_id + Y pair.
                // ============================================================

                S_FLUSH: begin

                    ready_for_pixels <=
                        1'b0;

                    state <=
                        S_FEATURE_START;

                end


                // ============================================================
                // Feature generation
                // ============================================================

                S_FEATURE_START: begin

                    feature_start <=
                        1'b1;

                    state <=
                        S_FEATURE_WAIT;

                end


                S_FEATURE_WAIT: begin

                    if (
                        feature_done
                    ) begin

                        if (
                            feature_error
                        ) begin

                            state <=
                                S_ERROR;

                        end
                        else begin

                            state <=
                                S_DONE;

                        end

                    end

                end


                // ============================================================
                // DONE
                // ============================================================

                S_DONE: begin

                    busy <=
                        1'b0;

                    ready_for_pixels <=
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

                    ready_for_pixels <=
                        1'b0;

                    error <=
                        1'b1;

                    done <=
                        1'b1;

                    state <=
                        S_IDLE;

                end


                default: begin

                    state <=
                        S_ERROR;

                end

            endcase

        end

    end

endmodule