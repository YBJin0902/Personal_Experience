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
// Adaptive Zone CNN Top
//
// AXI4-Lite
//   -> control / status / output-map read
//
// AXI4-Stream RGB888
//   -> axis_rgb_receiver
//   -> raster coordinate generator
//   -> adaptive_zone_cnn_core
//   -> output_map_ram
//
// Phase 9 integration:
//   - Frozen numerical core is not modified.
//   - AXIS TREADY is asserted only while the core is ready for pixels.
//   - TLAST is interpreted as end-of-frame.
//   - 192 CNN outputs are stored in output_map_ram.
// ============================================================================

module adaptive_zone_cnn_top #
(
    parameter integer C_S_AXI_DATA_WIDTH  = 32,
    parameter integer C_S_AXI_ADDR_WIDTH  = 12,
    parameter integer C_S_AXIS_DATA_WIDTH = 32
)
(
    // ========================================================================
    // Global Clock / Reset
    // ========================================================================

    input  wire                             aclk,
    input  wire                             aresetn,

    // ========================================================================
    // AXI4-Stream RGB Input
    // ========================================================================

    input  wire [C_S_AXIS_DATA_WIDTH-1:0]  s_axis_tdata,
    input  wire                             s_axis_tvalid,
    output wire                             s_axis_tready,
    input  wire                             s_axis_tlast,

    // ========================================================================
    // AXI4-Lite Slave
    // ========================================================================

    input  wire [C_S_AXI_ADDR_WIDTH-1:0]   s_axi_awaddr,
    input  wire                             s_axi_awvalid,
    output wire                             s_axi_awready,

    input  wire [C_S_AXI_DATA_WIDTH-1:0]   s_axi_wdata,
    input  wire [(C_S_AXI_DATA_WIDTH/8)-1:0]
                                                s_axi_wstrb,
    input  wire                             s_axi_wvalid,
    output wire                             s_axi_wready,

    output wire [1:0]                       s_axi_bresp,
    output wire                             s_axi_bvalid,
    input  wire                             s_axi_bready,

    input  wire [C_S_AXI_ADDR_WIDTH-1:0]   s_axi_araddr,
    input  wire                             s_axi_arvalid,
    output wire                             s_axi_arready,

    output wire [C_S_AXI_DATA_WIDTH-1:0]   s_axi_rdata,
    output wire [1:0]                       s_axi_rresp,
    output wire                             s_axi_rvalid,
    input  wire                             s_axi_rready,

    // ========================================================================
    // Interrupt
    // ========================================================================

    output wire                             interrupt
);

    // ========================================================================
    // AXI-Lite control
    // ========================================================================

    wire        ctrl_start;
    wire        ctrl_soft_reset;

    wire [15:0] image_width;
    wire [15:0] image_height;

    // ========================================================================
    // Core status
    // ========================================================================

    wire        core_busy;
    wire        core_done;
    wire        core_error;

    wire        core_ready_for_pixels;

    wire [31:0] core_total_cycle_count;
    wire [31:0] cnn_cycle_count;

    // Software-visible sticky status.
    // core_done/core_error from the frozen core are pulse/transient signals,
    // so they must be latched for reliable AXI-Lite polling.
    reg         status_done;
    reg         status_error;

    // ========================================================================
    // Software-visible counters
    // ========================================================================

    reg [31:0] pixel_count;
    reg [31:0] frame_count;
    reg [31:0] error_code;

    // ========================================================================
    // Output map RAM interfaces
    // ========================================================================

    wire [5:0]  output_map_word_addr;
    wire [31:0] output_map_word_data;

    wire        output_map_wr_en;
    wire [7:0]  output_map_wr_addr;
    wire [7:0]  output_map_wr_data;

    // ========================================================================
    // Core / preprocessing debug
    // ========================================================================

    wire [3:0]  core_debug_state;
    wire [3:0]  pre_debug_state;

    wire        pre_debug_busy;
    wire        pre_debug_done;
    wire        pre_debug_start;

    wire        debug_accumulator_clear_busy;
    wire        debug_accumulator_clear_done;

    wire [31:0] debug_status;

    wire signed [7:0] debug_op8_last_a;
    wire signed [7:0] debug_op8_last_b;
    wire signed [7:0] debug_op8_last_output;
    wire [31:0]       debug_op8_write_count;
    wire [31:0]       debug_op8_minus128_count;

    wire signed [7:0] debug_op1_last_output;
    wire [31:0]       debug_op1_write_count;
    wire [31:0]       debug_op1_zp_count;

    wire signed [7:0] debug_op7_last_output;
    wire [31:0]       debug_op7_write_count;
    wire [31:0]       debug_op7_zp_count;

    wire signed [7:0] debug_input_last_data;
    wire [31:0]       debug_input_write_count;
    wire [31:0]       debug_input_zp_count;
    wire signed [7:0] debug_input_min;
    wire signed [7:0] debug_input_max;

    wire [7:0]  debug_pre_feature_word_addr;
    wire [31:0] debug_pre_feature_word_data;

    // ========================================================================
    // Output write debug
    // ========================================================================

    reg [31:0]  debug_output_write_count;
    reg [7:0]   debug_last_output_addr;
    reg [7:0]   debug_last_output_data;

    // ========================================================================
    // Soft-reset domain
    //
    // ctrl_soft_reset is a one-clock AXI-Lite pulse.
    // All processing-side blocks use the combined reset.
    // ========================================================================

    wire processing_resetn;

    assign processing_resetn =
        aresetn &&
        !ctrl_soft_reset;


    // ========================================================================
    // AXI-Lite Slave
    // ========================================================================

    axi_lite_slave #
    (
        .C_S_AXI_DATA_WIDTH (
            C_S_AXI_DATA_WIDTH
        ),

        .C_S_AXI_ADDR_WIDTH (
            C_S_AXI_ADDR_WIDTH
        )
    )
    u_axi_lite_slave
    (
        .aclk (
            aclk
        ),

        .aresetn (
            aresetn
        ),

        .s_axi_awaddr (
            s_axi_awaddr
        ),

        .s_axi_awvalid (
            s_axi_awvalid
        ),

        .s_axi_awready (
            s_axi_awready
        ),

        .s_axi_wdata (
            s_axi_wdata
        ),

        .s_axi_wstrb (
            s_axi_wstrb
        ),

        .s_axi_wvalid (
            s_axi_wvalid
        ),

        .s_axi_wready (
            s_axi_wready
        ),

        .s_axi_bresp (
            s_axi_bresp
        ),

        .s_axi_bvalid (
            s_axi_bvalid
        ),

        .s_axi_bready (
            s_axi_bready
        ),

        .s_axi_araddr (
            s_axi_araddr
        ),

        .s_axi_arvalid (
            s_axi_arvalid
        ),

        .s_axi_arready (
            s_axi_arready
        ),

        .s_axi_rdata (
            s_axi_rdata
        ),

        .s_axi_rresp (
            s_axi_rresp
        ),

        .s_axi_rvalid (
            s_axi_rvalid
        ),

        .s_axi_rready (
            s_axi_rready
        ),

        .ctrl_start (
            ctrl_start
        ),

        .ctrl_soft_reset (
            ctrl_soft_reset
        ),

        .image_width (
            image_width
        ),

        .image_height (
            image_height
        ),

        .core_busy (
            core_busy
        ),

        .core_done (
            status_done
        ),

        .core_error (
            status_error
        ),

        .pixel_count (
            pixel_count
        ),

        .cnn_cycle_count (
            cnn_cycle_count
        ),

        .frame_count (
            frame_count
        ),

        .error_code (
            error_code
        ),

        .debug_status (
            debug_status
        ),

        .debug_core_state (
            core_debug_state
        ),

        .debug_pre_state (
            pre_debug_state
        ),

        .debug_output_write_count (
            debug_output_write_count
        ),

        .debug_last_output_addr (
            debug_last_output_addr
        ),

        .debug_last_output_data (
            debug_last_output_data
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
        ),

        .debug_pre_feature_word_addr (
            debug_pre_feature_word_addr
        ),

        .debug_pre_feature_word_data (
            debug_pre_feature_word_data
        ),

        .output_map_word_addr (
            output_map_word_addr
        ),

        .output_map_word_data (
            output_map_word_data
        )
    );


    // ========================================================================
    // AXI4-Stream RGB Receiver
    //
    // IMPORTANT:
    //
    // Do NOT enable it simply from core_busy.
    //
    // core_busy remains high during:
    //   - accumulator clear
    //   - feature generation
    //   - 576-cycle CNN input load
    //   - CNN execution
    //
    // The receiver may accept AXIS pixels ONLY when the core explicitly says
    // it is ready for the RGB frame.
    // ========================================================================

    wire       axis_pixel_valid;

    wire [7:0] axis_pixel_r;
    wire [7:0] axis_pixel_g;
    wire [7:0] axis_pixel_b;

    wire       axis_frame_last;


    axis_rgb_receiver
    u_axis_rgb_receiver
    (
        .aclk (
            aclk
        ),

        .aresetn (
            processing_resetn
        ),

        .enable (
            core_ready_for_pixels
        ),

        .s_axis_tdata (
            s_axis_tdata
        ),

        .s_axis_tvalid (
            s_axis_tvalid
        ),

        .s_axis_tready (
            s_axis_tready
        ),

        .s_axis_tlast (
            s_axis_tlast
        ),

        .pixel_valid (
            axis_pixel_valid
        ),

        .pixel_r (
            axis_pixel_r
        ),

        .pixel_g (
            axis_pixel_g
        ),

        .pixel_b (
            axis_pixel_b
        ),

        .frame_last (
            axis_frame_last
        )
    );


    // ========================================================================
    // Raster coordinate generator
    //
    // axis_rgb_receiver produces one registered pixel_valid pulse for every
    // accepted AXIS beat.  Coordinates advance from those pulses, so stalls in
    // TVALID/TREADY do not disturb raster position.
    // ========================================================================

    reg [15:0] pixel_x;
    reg [15:0] pixel_y;

    always @(posedge aclk) begin

        if (!processing_resetn) begin

            pixel_x <=
                16'd0;

            pixel_y <=
                16'd0;

        end
        else begin

            // A new software START always begins a new raster.
            if (ctrl_start) begin

                pixel_x <=
                    16'd0;

                pixel_y <=
                    16'd0;

            end
            else if (axis_pixel_valid) begin

                if (
                    pixel_x
                    ==
                    image_width - 1'b1
                ) begin

                    pixel_x <=
                        16'd0;

                    if (
                        pixel_y
                        ==
                        image_height - 1'b1
                    ) begin

                        pixel_y <=
                            16'd0;

                    end
                    else begin

                        pixel_y <=
                            pixel_y
                            +
                            1'b1;

                    end

                end
                else begin

                    pixel_x <=
                        pixel_x
                        +
                        1'b1;

                end

            end

        end

    end


    // ========================================================================
    // TLAST -> frame_end alignment
    //
    // axis_frame_last is asserted together with axis_pixel_valid for the final
    // RGB pixel.  The frozen preprocessing interface was verified using a
    // frame_end pulse AFTER the final pixel.  Delay TLAST by one clock to keep
    // exactly that contract.
    // ========================================================================

    reg frame_end_d;

    always @(posedge aclk) begin

        if (!processing_resetn) begin

            frame_end_d <=
                1'b0;

        end
        else begin

            frame_end_d <=
                axis_frame_last;

        end

    end


    // ========================================================================
    // Sticky DONE / ERROR status for AXI-Lite polling
    //
    // Cleared by a new START or processing reset.
    // DONE remains asserted after inference until the next START.
    // ERROR remains asserted after an error until the next START.
    // ========================================================================

    always @(posedge aclk) begin

        if (!processing_resetn) begin

            status_done <=
                1'b0;

            status_error <=
                1'b0;

        end
        else begin

            if (ctrl_start) begin

                status_done <=
                    1'b0;

                status_error <=
                    1'b0;

            end
            else begin

                if (core_done) begin

                    status_done <=
                        1'b1;

                end

                if (core_error) begin

                    status_error <=
                        1'b1;

                end

            end

        end

    end


    // ========================================================================
    // Pixel counter
    // ========================================================================

    always @(posedge aclk) begin

        if (!processing_resetn) begin

            pixel_count <=
                32'd0;

        end
        else begin

            if (ctrl_start) begin

                pixel_count <=
                    32'd0;

            end
            else if (axis_pixel_valid) begin

                pixel_count <=
                    pixel_count
                    +
                    1'b1;

            end

        end

    end


    // ========================================================================
    // Frame counter
    //
    // Counts completed inference frames, not merely received TLAST events.
    // ========================================================================

    always @(posedge aclk) begin

        if (!processing_resetn) begin

            frame_count <=
                32'd0;

        end
        else if (core_done && !core_error) begin

            frame_count <=
                frame_count
                +
                1'b1;

        end

    end


    // ========================================================================
    // Error code
    //
    // Current core only exports a generic error bit.
    // Reserve error_code=1 for a core processing error.
    // ========================================================================

    always @(posedge aclk) begin

        if (!processing_resetn) begin

            error_code <=
                32'd0;

        end
        else begin

            if (ctrl_start) begin

                error_code <=
                    32'd0;

            end
            else if (core_error) begin

                error_code <=
                    32'd1;

            end

        end

    end


    // ========================================================================
    // Debug Status
    //
    // bit0  = core_ready_for_pixels
    // bit1  = preprocessing busy
    // bit2  = preprocessing done
    // bit3  = preprocessing start pulse
    // bit4  = core busy
    // bit5  = AXIS TREADY
    // bit6  = AXIS TVALID
    // bit7  = accepted/registered axis pixel valid
    // bit8  = accumulator clear busy
    // bit9  = accumulator clear done
    // bit10 = processing resetn
    // bit11 = control start pulse
    // ========================================================================

    assign debug_status =
    {
        20'd0,
        ctrl_start,
        processing_resetn,
        debug_accumulator_clear_done,
        debug_accumulator_clear_busy,
        axis_pixel_valid,
        s_axis_tvalid,
        s_axis_tready,
        core_busy,
        pre_debug_start,
        pre_debug_done,
        pre_debug_busy,
        core_ready_for_pixels
    };


    // ========================================================================
    // Output Write Debug
    //
    // These registers observe the exact write interface between
    // adaptive_zone_cnn_core and output_map_ram.
    // ========================================================================

    always @(posedge aclk) begin

        if (!processing_resetn) begin

            debug_output_write_count <=
                32'd0;

            debug_last_output_addr <=
                8'd0;

            debug_last_output_data <=
                8'd0;

        end
        else begin

            if (ctrl_start) begin

                debug_output_write_count <=
                    32'd0;

                debug_last_output_addr <=
                    8'd0;

                debug_last_output_data <=
                    8'd0;

            end
            else if (output_map_wr_en) begin

                debug_output_write_count <=
                    debug_output_write_count
                    +
                    1'b1;

                debug_last_output_addr <=
                    output_map_wr_addr;

                debug_last_output_data <=
                    output_map_wr_data;

            end

        end

    end


    // ========================================================================
    // Frozen Adaptive Zone CNN Core
    //
    // IMPORTANT:
    // Do not alter CNN/preprocessing arithmetic here.
    // ========================================================================

    adaptive_zone_cnn_core
    u_adaptive_zone_cnn_core
    (
        .clk (
            aclk
        ),

        .resetn (
            processing_resetn
        ),

        .start (
            ctrl_start
        ),

        .image_width (
            image_width
        ),

        .image_height (
            image_height
        ),

        .busy (
            core_busy
        ),

        .done (
            core_done
        ),

        .error (
            core_error
        ),

        .pixel_valid (
            axis_pixel_valid
        ),

        .pixel_x (
            pixel_x
        ),

        .pixel_y (
            pixel_y
        ),

        .pixel_r (
            axis_pixel_r
        ),

        .pixel_g (
            axis_pixel_g
        ),

        .pixel_b (
            axis_pixel_b
        ),

        .frame_end (
            frame_end_d
        ),

        .ready_for_pixels (
            core_ready_for_pixels
        ),

        .output_wr_en (
            output_map_wr_en
        ),

        .output_wr_addr (
            output_map_wr_addr
        ),

        .output_wr_data (
            output_map_wr_data
        ),

        .total_cycle_count (
            core_total_cycle_count
        ),

        .cnn_cycle_count (
            cnn_cycle_count
        ),

        .debug_state (
            core_debug_state
        ),

        .debug_pre_state (
            pre_debug_state
        ),

        .debug_pre_busy (
            pre_debug_busy
        ),

        .debug_pre_done (
            pre_debug_done
        ),

        .debug_pre_start (
            pre_debug_start
        ),

        .debug_accumulator_clear_busy (
            debug_accumulator_clear_busy
        ),

        .debug_accumulator_clear_done (
            debug_accumulator_clear_done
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
        ),

        .debug_pre_feature_word_addr (
            debug_pre_feature_word_addr
        ),

        .debug_pre_feature_word_data (
            debug_pre_feature_word_data
        )
    );


    // ========================================================================
    // Output Map RAM
    //
    // CNN:
    //   192 x uint8 write
    //
    // AXI-Lite:
    //   48 x uint32 read
    // ========================================================================

    output_map_ram
    u_output_map_ram
    (
        .clk (
            aclk
        ),

        .resetn (
            processing_resetn
        ),

        .wr_en (
            output_map_wr_en
        ),

        .wr_addr (
            output_map_wr_addr
        ),

        .wr_data (
            output_map_wr_data
        ),

        .rd_word_addr (
            output_map_word_addr
        ),

        .rd_word_data (
            output_map_word_data
        )
    );


    // ========================================================================
    // Interrupt
    //
    // One-clock pulse, matching core_done.
    // ========================================================================

    assign interrupt =
        core_done;

endmodule
