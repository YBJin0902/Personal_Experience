`timescale 1ns / 1ps

// Canonical OP8 debug integration set: 2026-09-16
// BUILD_ID  : 0x434E4E0A (CNN10: ASCII "CNN" + version byte 10)
// BUILD_DATE: 0x20260916
// Keep this RTL set together.
// ============================================================================


// Canonical integration set: 2026-09-15
// Register-map/debug compatible set. Keep these five files together.
// ============================================================================


// ============================================================================
// Adaptive Zone CNN Core
//
// RGB888 frame
//   -> preprocessing_pipeline
//   -> staging feature RAM (576 x INT8)
//   -> explicit 576-cycle load into cnn_controller input RAM
//   -> cnn_controller
//   -> 192 x UINT8 backlight map
//
// Important integration rule:
//
//   The preprocessing output is first captured into a small staging RAM.
//   Only after preprocessing is DONE do we explicitly load all 576 values
//   into cnn_controller while cnn_controller is still IDLE.
//
// This keeps the frozen cnn_controller unchanged and removes any ambiguity
// around direct cross-module write timing.
// ============================================================================

module adaptive_zone_cnn_core
(
    input  wire        clk,
    input  wire        resetn,

    input  wire        start,

    input  wire [15:0] image_width,
    input  wire [15:0] image_height,

    output reg         busy,
    output reg         done,
    output reg         error,

    input  wire        pixel_valid,

    input  wire [15:0] pixel_x,
    input  wire [15:0] pixel_y,

    input  wire [7:0]  pixel_r,
    input  wire [7:0]  pixel_g,
    input  wire [7:0]  pixel_b,

    input  wire        frame_end,

    output wire        ready_for_pixels,

    output wire        output_wr_en,
    output wire [7:0]  output_wr_addr,
    output wire [7:0]  output_wr_data,

    output reg  [31:0] total_cycle_count,
    output wire [31:0] cnn_cycle_count,

    // ========================================================================
    // Debug outputs
    // ========================================================================

    output wire [3:0]  debug_state,
    output wire [3:0]  debug_pre_state,
    output wire        debug_pre_busy,
    output wire        debug_pre_done,
    output wire        debug_pre_start,
    output wire        debug_accumulator_clear_busy,
    output wire        debug_accumulator_clear_done,

    output wire signed [7:0] debug_op8_last_a,
    output wire signed [7:0] debug_op8_last_b,
    output wire signed [7:0] debug_op8_last_output,
    output wire [31:0]       debug_op8_write_count,
    output wire [31:0]       debug_op8_minus128_count,

    output wire signed [7:0] debug_op1_last_output,
    output wire [31:0]       debug_op1_write_count,
    output wire [31:0]       debug_op1_zp_count,

    output wire signed [7:0] debug_op7_last_output,
    output wire [31:0]       debug_op7_write_count,
    output wire [31:0]       debug_op7_zp_count,

    output wire signed [7:0] debug_input_last_data,
    output wire [31:0]       debug_input_write_count,
    output wire [31:0]       debug_input_zp_count,
    output wire signed [7:0] debug_input_min,
    output wire signed [7:0] debug_input_max,

    // ========================================================================
    // Preprocessing feature dump read port
    // 576 x INT8 -> 144 x 32-bit words
    // ========================================================================

    input  wire [7:0]  debug_pre_feature_word_addr,
    output wire [31:0] debug_pre_feature_word_data
);

    // ========================================================================
    // Constants
    // ========================================================================

    localparam integer FEATURE_SIZE = 576;

    // ========================================================================
    // FSM
    // ========================================================================

    localparam [3:0]
        S_IDLE             = 4'd0,
        S_PRE_START        = 4'd1,
        S_PRE_WAIT         = 4'd2,
        S_LOAD_CNN_INIT    = 4'd3,
        S_LOAD_CNN         = 4'd4,
        S_CNN_START        = 4'd5,
        S_CNN_WAIT         = 4'd6,
        S_DONE             = 4'd7,
        S_ERROR            = 4'd8;

    reg [3:0] state;

    assign debug_state =
        state;

    // ========================================================================
    // Preprocessing
    // ========================================================================

    reg pre_start;

    wire pre_busy;
    wire pre_done;
    wire pre_error;

    wire pre_feature_wr_en;
    wire [9:0] pre_feature_wr_addr;
    wire signed [7:0] pre_feature_wr_data;

    wire [3:0] pre_debug_state;
    wire pre_debug_accumulator_clear_busy;
    wire pre_debug_accumulator_clear_done;

    assign debug_pre_state =
        pre_debug_state;

    assign debug_pre_busy =
        pre_busy;

    assign debug_pre_done =
        pre_done;

    assign debug_pre_start =
        pre_start;

    assign debug_accumulator_clear_busy =
        pre_debug_accumulator_clear_busy;

    assign debug_accumulator_clear_done =
        pre_debug_accumulator_clear_done;


    // ========================================================================
    // Preprocessing Feature Debug Mirror
    //
    // Mirrors the exact 576 INT8 values generated by preprocessing_pipeline
    // before they enter cnn_controller / OP1.
    //
    // Word packing:
    //   byte[7:0]   = feature[index + 0]
    //   byte[15:8]  = feature[index + 1]
    //   byte[23:16] = feature[index + 2]
    //   byte[31:24] = feature[index + 3]
    // ========================================================================

    reg signed [7:0] debug_pre_feature_mem [0:575];

    wire [9:0] debug_pre_feature_base_addr;

    assign debug_pre_feature_base_addr =
        {
            debug_pre_feature_word_addr,
            2'b00
        };

    assign debug_pre_feature_word_data =
    {
        debug_pre_feature_mem[debug_pre_feature_base_addr + 10'd3],
        debug_pre_feature_mem[debug_pre_feature_base_addr + 10'd2],
        debug_pre_feature_mem[debug_pre_feature_base_addr + 10'd1],
        debug_pre_feature_mem[debug_pre_feature_base_addr + 10'd0]
    };

    integer debug_pre_feature_i;

    always @(posedge clk) begin

        if (!resetn) begin

            for (
                debug_pre_feature_i = 0;
                debug_pre_feature_i <= 575;
                debug_pre_feature_i = debug_pre_feature_i + 1
            ) begin

                debug_pre_feature_mem[debug_pre_feature_i] <=
                    8'sd0;

            end

        end
        else if (
            pre_feature_wr_en
            &&
            pre_feature_wr_addr <= 10'd575
        ) begin

            debug_pre_feature_mem[pre_feature_wr_addr] <=
                pre_feature_wr_data;

        end

    end


    preprocessing_pipeline
    u_preprocessing
    (
        .clk (
            clk
        ),

        .resetn (
            resetn
        ),

        .start (
            pre_start
        ),

        .image_width (
            image_width
        ),

        .image_height (
            image_height
        ),

        .busy (
            pre_busy
        ),

        .ready_for_pixels (
            ready_for_pixels
        ),

        .done (
            pre_done
        ),

        .error (
            pre_error
        ),

        .pixel_valid (
            pixel_valid
        ),

        .pixel_x (
            pixel_x
        ),

        .pixel_y (
            pixel_y
        ),

        .pixel_r (
            pixel_r
        ),

        .pixel_g (
            pixel_g
        ),

        .pixel_b (
            pixel_b
        ),

        .frame_end (
            frame_end
        ),

        .feature_wr_en (
            pre_feature_wr_en
        ),

        .feature_wr_addr (
            pre_feature_wr_addr
        ),

        .feature_wr_data (
            pre_feature_wr_data
        ),

        .debug_state (
            pre_debug_state
        ),

        .debug_accumulator_clear_busy (
            pre_debug_accumulator_clear_busy
        ),

        .debug_accumulator_clear_done (
            pre_debug_accumulator_clear_done
        )
    );


    // ========================================================================
    // Feature staging RAM
    //
    // Captures all 576 preprocessing outputs first.
    //
    // This is deliberately separate from cnn_controller RAM A so the frozen
    // controller does not need to be modified.
    // ========================================================================

    reg signed [7:0]
        feature_stage_mem [0:FEATURE_SIZE-1];

    always @(posedge clk) begin

        if (
            resetn
            &&
            pre_feature_wr_en
            &&
            pre_feature_wr_addr < FEATURE_SIZE
        ) begin

            feature_stage_mem[
                pre_feature_wr_addr
            ] <=
                pre_feature_wr_data;

        end

    end


    // ========================================================================
    // Explicit CNN input load
    // ========================================================================

    reg [9:0]
        cnn_load_addr;

    wire
        cnn_input_wr_en;

    wire [10:0]
        cnn_input_wr_addr;

    wire signed [7:0]
        cnn_input_wr_data;

    assign cnn_input_wr_en =
        (
            state == S_LOAD_CNN
        );

    assign cnn_input_wr_addr =
        {
            1'b0,
            cnn_load_addr
        };

    assign cnn_input_wr_data =
        feature_stage_mem[
            cnn_load_addr
        ];


    // ========================================================================
    // CNN
    // ========================================================================

    reg cnn_start;

    wire cnn_busy;
    wire cnn_done;

    cnn_controller
    u_cnn_controller
    (
        .clk (
            clk
        ),

        .resetn (
            resetn
        ),

        .start (
            cnn_start
        ),

        .busy (
            cnn_busy
        ),

        .done (
            cnn_done
        ),

        .cycle_count (
            cnn_cycle_count
        ),

        .input_wr_en (
            cnn_input_wr_en
        ),

        .input_wr_addr (
            cnn_input_wr_addr
        ),

        .input_wr_data (
            cnn_input_wr_data
        ),

        .output_wr_en (
            output_wr_en
        ),

        .output_wr_addr (
            output_wr_addr
        ),

        .output_wr_data (
            output_wr_data
        ),

        .debug_op8_last_a (
            debug_op8_last_a
        ),

        .debug_op8_last_b (
            debug_op8_last_b
        ),

        .debug_op8_last_output (
            debug_op8_last_output
        ),

        .debug_op8_write_count (
            debug_op8_write_count
        ),

        .debug_op8_minus128_count (
            debug_op8_minus128_count
        ),

        .debug_op1_last_output (
            debug_op1_last_output
        ),

        .debug_op1_write_count (
            debug_op1_write_count
        ),

        .debug_op1_zp_count (
            debug_op1_zp_count
        ),

        .debug_op7_last_output (
            debug_op7_last_output
        ),

        .debug_op7_write_count (
            debug_op7_write_count
        ),

        .debug_op7_zp_count (
            debug_op7_zp_count
        ),

        .debug_input_last_data (
            debug_input_last_data
        ),

        .debug_input_write_count (
            debug_input_write_count
        ),

        .debug_input_zp_count (
            debug_input_zp_count
        ),

        .debug_input_min (
            debug_input_min
        ),

        .debug_input_max (
            debug_input_max
        )
    );


    // ========================================================================
    // Total cycle counter
    // ========================================================================

    always @(posedge clk) begin

        if (!resetn) begin

            total_cycle_count <=
                32'd0;

        end
        else begin

            if (
                state == S_IDLE
            ) begin

                total_cycle_count <=
                    32'd0;

            end
            else if (
                busy
            ) begin

                total_cycle_count <=
                    total_cycle_count
                    +
                    1'b1;

            end

        end

    end


    // ========================================================================
    // Control FSM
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

            pre_start <=
                1'b0;

            cnn_start <=
                1'b0;

            cnn_load_addr <=
                10'd0;

        end
        else begin

            // ----------------------------------------------------------------
            // One-cycle pulses
            // ----------------------------------------------------------------

            done <=
                1'b0;

            pre_start <=
                1'b0;

            cnn_start <=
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

                    cnn_load_addr <=
                        10'd0;

                    if (start) begin

                        busy <=
                            1'b1;

                        state <=
                            S_PRE_START;

                    end

                end


                // ============================================================
                // Start preprocessing
                // ============================================================

                S_PRE_START: begin

                    pre_start <=
                        1'b1;

                    state <=
                        S_PRE_WAIT;

                end


                // ============================================================
                // Wait preprocessing
                // ============================================================

                S_PRE_WAIT: begin

                    if (pre_done) begin

                        if (pre_error) begin

                            state <=
                                S_ERROR;

                        end
                        else begin

                            // All 576 preprocessing values are now in
                            // feature_stage_mem.
                            state <=
                                S_LOAD_CNN_INIT;

                        end

                    end

                end


                // ============================================================
                // Initialize explicit CNN load
                //
                // Keep a separate setup cycle so address/data are stable
                // before the first actual controller RAM write.
                // ============================================================

                S_LOAD_CNN_INIT: begin

                    cnn_load_addr <=
                        10'd0;

                    state <=
                        S_LOAD_CNN;

                end


                // ============================================================
                // Load 576 INT8 values into frozen cnn_controller RAM A
                //
                // cnn_input_wr_en is combinationally HIGH in this state.
                //
                // At each posedge cnn_controller sees:
                //
                //   input_wr_en   = 1
                //   input_wr_addr = cnn_load_addr
                //   input_wr_data = feature_stage_mem[cnn_load_addr]
                //
                // cnn_controller remains IDLE throughout this phase.
                // ============================================================

                S_LOAD_CNN: begin

                    if (
                        cnn_load_addr
                        ==
                        FEATURE_SIZE - 1
                    ) begin

                        // Address 575 is written at this clock edge.
                        //
                        // Move to CNN_START.  cnn_start is not asserted until
                        // the following cycle, providing a clean separation
                        // between final input write and CNN execution.
                        cnn_load_addr <=
                            10'd0;

                        state <=
                            S_CNN_START;

                    end
                    else begin

                        cnn_load_addr <=
                            cnn_load_addr
                            +
                            1'b1;

                    end

                end


                // ============================================================
                // Start CNN
                // ============================================================

                S_CNN_START: begin

                    cnn_start <=
                        1'b1;

                    state <=
                        S_CNN_WAIT;

                end


                // ============================================================
                // Wait CNN
                // ============================================================

                S_CNN_WAIT: begin

                    if (cnn_done) begin

                        state <=
                            S_DONE;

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


                default: begin

                    state <=
                        S_ERROR;

                end

            endcase

        end

    end

endmodule
