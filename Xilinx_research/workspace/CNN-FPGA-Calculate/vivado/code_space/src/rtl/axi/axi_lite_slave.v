// Canonical OP8 debug integration set: 2026-09-16
// BUILD_ID  : 0x434E4E0A (CNN10: ASCII "CNN" + version byte 10)
// BUILD_DATE: 0x20260916
// Keep this RTL set together.
// ============================================================================

module axi_lite_slave #
(
    parameter integer C_S_AXI_DATA_WIDTH = 32,
    parameter integer C_S_AXI_ADDR_WIDTH = 12
)
(
    // ========================================================
    // Clock / Reset
    // ========================================================
    input  wire                                  aclk,
    input  wire                                  aresetn,

    // ========================================================
    // AXI4-Lite Write Address Channel
    // ========================================================
    input  wire [C_S_AXI_ADDR_WIDTH-1:0]         s_axi_awaddr,
    input  wire                                  s_axi_awvalid,
    output reg                                   s_axi_awready,

    // ========================================================
    // AXI4-Lite Write Data Channel
    // ========================================================
    input  wire [C_S_AXI_DATA_WIDTH-1:0]         s_axi_wdata,
    input  wire [(C_S_AXI_DATA_WIDTH/8)-1:0]     s_axi_wstrb,
    input  wire                                  s_axi_wvalid,
    output reg                                   s_axi_wready,

    // ========================================================
    // AXI4-Lite Write Response Channel
    // ========================================================
    output reg  [1:0]                            s_axi_bresp,
    output reg                                   s_axi_bvalid,
    input  wire                                  s_axi_bready,

    // ========================================================
    // AXI4-Lite Read Address Channel
    // ========================================================
    input  wire [C_S_AXI_ADDR_WIDTH-1:0]         s_axi_araddr,
    input  wire                                  s_axi_arvalid,
    output reg                                   s_axi_arready,

    // ========================================================
    // AXI4-Lite Read Data Channel
    // ========================================================
    output reg  [C_S_AXI_DATA_WIDTH-1:0]         s_axi_rdata,
    output reg  [1:0]                            s_axi_rresp,
    output reg                                   s_axi_rvalid,
    input  wire                                  s_axi_rready,

    // ========================================================
    // Control outputs to core
    // ========================================================
    output reg                                   ctrl_start,
    output reg                                   ctrl_soft_reset,

    output reg  [15:0]                           image_width,
    output reg  [15:0]                           image_height,

    // ========================================================
    // Status inputs from core
    // ========================================================
    input  wire                                  core_busy,
    input  wire                                  core_done,
    input  wire                                  core_error,

    input  wire [31:0]                           pixel_count,
    input  wire [31:0]                           cnn_cycle_count,
    input  wire [31:0]                           frame_count,
    input  wire [31:0]                           error_code,

    // ========================================================
    // Debug inputs
    // ========================================================

    input  wire [31:0]                           debug_status,
    input  wire [3:0]                            debug_core_state,
    input  wire [3:0]                            debug_pre_state,

    input  wire [31:0]                           debug_output_write_count,
    input  wire [7:0]                            debug_last_output_addr,
    input  wire [7:0]                            debug_last_output_data,

    input  wire signed [7:0]                     debug_op8_last_a,
    input  wire signed [7:0]                     debug_op8_last_b,
    input  wire signed [7:0]                     debug_op8_last_output,
    input  wire [31:0]                           debug_op8_write_count,
    input  wire [31:0]                           debug_op8_minus128_count,

    input  wire signed [7:0]                     debug_op1_last_output,
    input  wire [31:0]                           debug_op1_write_count,
    input  wire [31:0]                           debug_op1_zp_count,

    input  wire signed [7:0]                     debug_op7_last_output,
    input  wire [31:0]                           debug_op7_write_count,
    input  wire [31:0]                           debug_op7_zp_count,

    input  wire signed [7:0]                     debug_input_last_data,
    input  wire [31:0]                           debug_input_write_count,
    input  wire [31:0]                           debug_input_zp_count,
    input  wire signed [7:0]                     debug_input_min,
    input  wire signed [7:0]                     debug_input_max,

    // ========================================================
    // Preprocessing Feature Dump Read Interface
    // ========================================================

    output reg  [7:0]                            debug_pre_feature_word_addr,
    input  wire [31:0]                           debug_pre_feature_word_data,

    // ========================================================
    // Output Map Read Interface
    //
    // 192 Zones
    // 4 Zones / 32-bit AXI word
    // 48 words total
    // ========================================================
    output reg  [5:0]                            output_map_word_addr,
    input  wire [31:0]                           output_map_word_data
);

    // ========================================================
    // Register address definitions
    // ========================================================

    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_CONTROL          = 12'h000;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_STATUS           = 12'h004;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_IMAGE_WIDTH      = 12'h008;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_IMAGE_HEIGHT     = 12'h00C;

    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_PIXEL_COUNT      = 12'h010;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_CNN_CYCLE_COUNT = 12'h014;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_FRAME_COUNT      = 12'h018;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_ERROR_CODE       = 12'h01C;

    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_DEBUG_STATUS     = 12'h020;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_CORE_STATE       = 12'h024;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_PRE_STATE        = 12'h028;

    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_OUTPUT_WR_COUNT  = 12'h02C;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_LAST_OUTPUT_ADDR = 12'h030;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_LAST_OUTPUT_DATA = 12'h034;

    // Canonical RTL identity registers.
    // 0x434E4E0A = CNN10: ASCII "CNN" + version byte 10
    // 0x20260915 = build date tag
    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_BUILD_ID         = 12'h038;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_BUILD_DATE       = 12'h03C;

    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_OP8_LAST_A       = 12'h040;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_OP8_LAST_B       = 12'h044;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_OP8_LAST_OUTPUT  = 12'h048;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_OP8_WRITE_COUNT  = 12'h04C;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_OP8_MINUS128_CNT = 12'h050;

    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_OP1_LAST_OUTPUT  = 12'h054;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_OP1_WRITE_COUNT  = 12'h058;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_OP1_ZP_COUNT     = 12'h05C;

    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_OP7_LAST_OUTPUT  = 12'h060;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_OP7_WRITE_COUNT  = 12'h064;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_OP7_ZP_COUNT     = 12'h068;

    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_INPUT_LAST_DATA  = 12'h06C;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_INPUT_WR_COUNT   = 12'h070;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_INPUT_ZP_COUNT   = 12'h074;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_INPUT_MIN        = 12'h078;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_INPUT_MAX        = 12'h07C;

    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_OUTPUT_BASE      = 12'h100;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_OUTPUT_LAST      = 12'h1BC;

    // 576 INT8 preprocessing features = 144 x 32-bit words.
    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_PRE_FEATURE_BASE = 12'h200;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] ADDR_PRE_FEATURE_LAST = 12'h43C;

    // ========================================================
    // AXI Write internal registers
    // ========================================================

    reg [C_S_AXI_ADDR_WIDTH-1:0]     awaddr_reg;

    reg [C_S_AXI_DATA_WIDTH-1:0]     wdata_reg;
    reg [(C_S_AXI_DATA_WIDTH/8)-1:0] wstrb_reg;

    reg                              write_addr_received;
    reg                              write_data_received;

    // ========================================================
    // Write transaction complete
    //
    // Address and data are allowed to arrive independently.
    // ========================================================

    wire write_transaction_ready;

    assign write_transaction_ready =
        write_addr_received &&
        write_data_received &&
        !s_axi_bvalid;

    // ========================================================
    // AXI Write Address Channel
    // ========================================================

    always @(posedge aclk) begin

        if (!aresetn) begin

            s_axi_awready       <= 1'b0;
            awaddr_reg          <= {C_S_AXI_ADDR_WIDTH{1'b0}};
            write_addr_received <= 1'b0;

        end
        else begin

            // Pulse
            s_axi_awready <= 1'b0;

            if (
                !write_addr_received &&
                !s_axi_bvalid &&
                s_axi_awvalid
            ) begin

                s_axi_awready       <= 1'b1;
                awaddr_reg          <= s_axi_awaddr;
                write_addr_received <= 1'b1;

            end

            // Clear transaction state after response accepted
            if (
                s_axi_bvalid &&
                s_axi_bready
            ) begin

                write_addr_received <= 1'b0;

            end

        end

    end

    // ========================================================
    // AXI Write Data Channel
    //
    // IMPORTANT:
    // WDATA / WSTRB are latched because AW and W channels
    // do not have to arrive in the same clock cycle.
    // ========================================================

    always @(posedge aclk) begin

        if (!aresetn) begin

            s_axi_wready        <= 1'b0;

            wdata_reg           <= {C_S_AXI_DATA_WIDTH{1'b0}};
            wstrb_reg           <= {(C_S_AXI_DATA_WIDTH/8){1'b0}};

            write_data_received <= 1'b0;

        end
        else begin

            // Pulse
            s_axi_wready <= 1'b0;

            if (
                !write_data_received &&
                !s_axi_bvalid &&
                s_axi_wvalid
            ) begin

                s_axi_wready        <= 1'b1;

                wdata_reg           <= s_axi_wdata;
                wstrb_reg           <= s_axi_wstrb;

                write_data_received <= 1'b1;

            end

            if (
                s_axi_bvalid &&
                s_axi_bready
            ) begin

                write_data_received <= 1'b0;

            end

        end

    end

    // ========================================================
    // AXI Write Register Logic
    // ========================================================

    always @(posedge aclk) begin

        if (!aresetn) begin

            ctrl_start      <= 1'b0;
            ctrl_soft_reset <= 1'b0;

            // Default resolution
            image_width     <= 16'd1920;
            image_height    <= 16'd1080;

        end
        else begin

            // ------------------------------------------------
            // Pulse-type control signals
            // ------------------------------------------------

            ctrl_start      <= 1'b0;
            ctrl_soft_reset <= 1'b0;

            if (write_transaction_ready) begin

                case (awaddr_reg)

                    // =========================================
                    // CONTROL
                    //
                    // bit0 = START
                    // bit1 = SOFT RESET
                    // =========================================

                    ADDR_CONTROL: begin

                        if (wstrb_reg[0]) begin

                            if (wdata_reg[0])
                                ctrl_start <= 1'b1;

                            if (wdata_reg[1])
                                ctrl_soft_reset <= 1'b1;

                        end

                    end

                    // =========================================
                    // IMAGE WIDTH
                    // =========================================

                    ADDR_IMAGE_WIDTH: begin

                        if (wstrb_reg[0])
                            image_width[7:0]
                                <= wdata_reg[7:0];

                        if (wstrb_reg[1])
                            image_width[15:8]
                                <= wdata_reg[15:8];

                    end

                    // =========================================
                    // IMAGE HEIGHT
                    // =========================================

                    ADDR_IMAGE_HEIGHT: begin

                        if (wstrb_reg[0])
                            image_height[7:0]
                                <= wdata_reg[7:0];

                        if (wstrb_reg[1])
                            image_height[15:8]
                                <= wdata_reg[15:8];

                    end

                    // =========================================
                    // Read-only / undefined registers
                    // Ignore write
                    // =========================================

                    default: begin
                    end

                endcase

            end

        end

    end

    // ========================================================
    // AXI Write Response Channel
    // ========================================================

    always @(posedge aclk) begin

        if (!aresetn) begin

            s_axi_bvalid <= 1'b0;
            s_axi_bresp  <= 2'b00;

        end
        else begin

            if (write_transaction_ready) begin

                // AXI OKAY
                s_axi_bvalid <= 1'b1;
                s_axi_bresp  <= 2'b00;

            end
            else if (
                s_axi_bvalid &&
                s_axi_bready
            ) begin

                s_axi_bvalid <= 1'b0;

            end

        end

    end

    // ========================================================
    // Read Data MUX
    //
    // IMPORTANT:
    // This function uses the current ARADDR directly.
    //
    // This avoids using an old araddr_reg value during the
    // address handshake cycle.
    // ========================================================

    reg [31:0] read_data_next;

    always @(*) begin

        // ----------------------------------------------------
        // Default
        // ----------------------------------------------------

        read_data_next               = 32'd0;
        output_map_word_addr         = 6'd0;
        debug_pre_feature_word_addr  = 8'd0;

        // ----------------------------------------------------
        // Normal register read
        // ----------------------------------------------------

        case (s_axi_araddr)

            // =============================================
            // CONTROL
            // START / RESET are pulse commands.
            // They read back as zero.
            // =============================================

            ADDR_CONTROL: begin

                read_data_next = 32'd0;

            end

            // =============================================
            // STATUS
            //
            // bit0 = busy
            // bit1 = done
            // bit2 = error
            // =============================================

            ADDR_STATUS: begin

                read_data_next = 32'd0;

                read_data_next[0] = core_busy;
                read_data_next[1] = core_done;
                read_data_next[2] = core_error;

            end

            // =============================================
            // IMAGE WIDTH
            // =============================================

            ADDR_IMAGE_WIDTH: begin

                read_data_next =
                {
                    16'd0,
                    image_width
                };

            end

            // =============================================
            // IMAGE HEIGHT
            // =============================================

            ADDR_IMAGE_HEIGHT: begin

                read_data_next =
                {
                    16'd0,
                    image_height
                };

            end

            // =============================================
            // DEBUG / STATUS
            // =============================================

            ADDR_PIXEL_COUNT: begin

                read_data_next = pixel_count;

            end

            ADDR_CNN_CYCLE_COUNT: begin

                read_data_next = cnn_cycle_count;

            end

            ADDR_FRAME_COUNT: begin

                read_data_next = frame_count;

            end

            ADDR_ERROR_CODE: begin

                read_data_next = error_code;

            end

            ADDR_DEBUG_STATUS: begin

                read_data_next = debug_status;

            end

            ADDR_CORE_STATE: begin

                read_data_next =
                {
                    28'd0,
                    debug_core_state
                };

            end

            ADDR_PRE_STATE: begin

                read_data_next =
                {
                    28'd0,
                    debug_pre_state
                };

            end

            ADDR_OUTPUT_WR_COUNT: begin

                read_data_next =
                    debug_output_write_count;

            end

            ADDR_LAST_OUTPUT_ADDR: begin

                read_data_next =
                {
                    24'd0,
                    debug_last_output_addr
                };

            end

            ADDR_LAST_OUTPUT_DATA: begin

                read_data_next =
                {
                    24'd0,
                    debug_last_output_data
                };

            end

            ADDR_BUILD_ID: begin

                read_data_next =
                    32'h434E4E0A;

            end

            ADDR_BUILD_DATE: begin

                read_data_next =
                    32'h20260917;

            end

            ADDR_OP8_LAST_A: begin

                read_data_next =
                {
                    24'd0,
                    debug_op8_last_a[7:0]
                };

            end

            ADDR_OP8_LAST_B: begin

                read_data_next =
                {
                    24'd0,
                    debug_op8_last_b[7:0]
                };

            end

            ADDR_OP8_LAST_OUTPUT: begin

                read_data_next =
                {
                    24'd0,
                    debug_op8_last_output[7:0]
                };

            end

            ADDR_OP8_WRITE_COUNT: begin

                read_data_next =
                    debug_op8_write_count;

            end

            ADDR_OP8_MINUS128_CNT: begin

                read_data_next =
                    debug_op8_minus128_count;

            end

            ADDR_OP1_LAST_OUTPUT: begin

                read_data_next = {24'd0, debug_op1_last_output[7:0]};

            end

            ADDR_OP1_WRITE_COUNT: begin

                read_data_next = debug_op1_write_count;

            end

            ADDR_OP1_ZP_COUNT: begin

                read_data_next = debug_op1_zp_count;

            end

            ADDR_OP7_LAST_OUTPUT: begin

                read_data_next = {24'd0, debug_op7_last_output[7:0]};

            end

            ADDR_OP7_WRITE_COUNT: begin

                read_data_next = debug_op7_write_count;

            end

            ADDR_OP7_ZP_COUNT: begin

                read_data_next = debug_op7_zp_count;

            end

            ADDR_INPUT_LAST_DATA: begin

                read_data_next = {24'd0, debug_input_last_data[7:0]};

            end

            ADDR_INPUT_WR_COUNT: begin

                read_data_next = debug_input_write_count;

            end

            ADDR_INPUT_ZP_COUNT: begin

                read_data_next = debug_input_zp_count;

            end

            ADDR_INPUT_MIN: begin

                read_data_next = {24'd0, debug_input_min[7:0]};

            end

            ADDR_INPUT_MAX: begin

                read_data_next = {24'd0, debug_input_max[7:0]};

            end

            // =============================================
            // OUTPUT MAP / Undefined
            // =============================================

            default: begin

                // =============================================
                // Preprocessing feature dump
                //
                // 0x200 -> features   0..3
                // 0x204 -> features   4..7
                // ...
                // 0x43C -> features 572..575
                // =============================================

                if (
                    s_axi_araddr >= ADDR_PRE_FEATURE_BASE &&
                    s_axi_araddr <= ADDR_PRE_FEATURE_LAST
                ) begin

                    debug_pre_feature_word_addr =
                        (
                            s_axi_araddr
                            - ADDR_PRE_FEATURE_BASE
                        ) >> 2;

                    read_data_next =
                        debug_pre_feature_word_data;

                end
                else if (
                    s_axi_araddr >= ADDR_OUTPUT_BASE &&
                    s_axi_araddr <= ADDR_OUTPUT_LAST
                ) begin

                    // -----------------------------------------
                    // Output-map word index:
                    //
                    // 0x100 -> 0
                    // 0x104 -> 1
                    // ...
                    // 0x1BC -> 47
                    // -----------------------------------------

                    output_map_word_addr =
                        (
                            s_axi_araddr
                            - ADDR_OUTPUT_BASE
                        ) >> 2;

                    read_data_next =
                        output_map_word_data;

                end
                else begin

                    read_data_next = 32'd0;

                end

            end

        endcase

    end

    // ========================================================
    // AXI Read Address + Read Data Channel
    //
    // Only one outstanding read transaction is supported,
    // which is sufficient for this AXI-Lite control interface.
    // ========================================================

    always @(posedge aclk) begin

        if (!aresetn) begin

            s_axi_arready <= 1'b0;

            s_axi_rvalid  <= 1'b0;
            s_axi_rdata   <= 32'd0;
            s_axi_rresp   <= 2'b00;

        end
        else begin

            // Default ARREADY pulse
            s_axi_arready <= 1'b0;

            // ------------------------------------------------
            // Accept new read request only when no old response
            // is pending.
            // ------------------------------------------------

            if (
                s_axi_arvalid &&
                !s_axi_rvalid
            ) begin

                s_axi_arready <= 1'b1;

                s_axi_rdata <= read_data_next;

                // AXI OKAY
                s_axi_rresp <= 2'b00;

                s_axi_rvalid <= 1'b1;

            end
            else if (
                s_axi_rvalid &&
                s_axi_rready
            ) begin

                s_axi_rvalid <= 1'b0;

            end

        end

    end

endmodule