`timescale 1ns / 1ps

module tb_adaptive_zone_cnn_full;

// ============================================================
// User configuration
// ============================================================

// !!! 修改??  ?  ? 測試 ?  ? 尺?? !!!
parameter integer IMAGE_WIDTH  = 256;
parameter integer IMAGE_HEIGHT = 171;

localparam integer PIXEL_COUNT = IMAGE_WIDTH * IMAGE_HEIGHT;

parameter integer NUM_ZONES    = 192;
parameter integer NUM_WORDS    = 48;

// 50 MHz
parameter real CLK_PERIOD_NS = 20.0;

// AXI-Lite
parameter integer AXI_ADDR_WIDTH = 12;
parameter integer AXI_DATA_WIDTH = 32;


// ============================================================
// Register map
// ============================================================

localparam [11:0] REG_CONTROL         = 12'h000;
localparam [11:0] REG_STATUS          = 12'h004;
localparam [11:0] REG_IMAGE_WIDTH     = 12'h008;
localparam [11:0] REG_IMAGE_HEIGHT    = 12'h00C;
localparam [11:0] REG_PIXEL_COUNT     = 12'h010;
localparam [11:0] REG_CNN_CYCLE_COUNT = 12'h014;
localparam [11:0] REG_FRAME_COUNT     = 12'h018;
localparam [11:0] REG_ERROR_CODE      = 12'h01C;

localparam [11:0] REG_OUTPUT_BASE     = 12'h100;


// CONTROL
localparam [31:0] CTRL_START      = 32'h0000_0001;
localparam [31:0] CTRL_SOFT_RESET = 32'h0000_0002;

// STATUS
localparam integer STATUS_BUSY  = 0;
localparam integer STATUS_DONE  = 1;
localparam integer STATUS_ERROR = 2;


// ============================================================
// Clock / Reset
// ============================================================

reg clk;
reg resetn;

initial begin
    clk = 1'b0;
    forever #(CLK_PERIOD_NS / 2.0) clk = ~clk;
end


// ============================================================
// AXI4-Stream
//
// TDATA[31:24] = 00
// TDATA[23:16] = R
// TDATA[15:8]  = G
// TDATA[7:0]   = B
//
// TLAST = last pixel of whole frame
// ============================================================

reg  [31:0] s_axis_tdata;
reg         s_axis_tvalid;
wire        s_axis_tready;
reg         s_axis_tlast;

// DUT interrupt output
wire        interrupt;


// ============================================================
// AXI4-Lite master signals
// ============================================================

// Write address
reg  [AXI_ADDR_WIDTH-1:0] s_axi_awaddr;
reg                       s_axi_awvalid;
wire                      s_axi_awready;

// Write data
reg  [AXI_DATA_WIDTH-1:0] s_axi_wdata;
reg  [3:0]                s_axi_wstrb;
reg                       s_axi_wvalid;
wire                      s_axi_wready;

// Write response
wire [1:0]                s_axi_bresp;
wire                      s_axi_bvalid;
reg                       s_axi_bready;

// Read address
reg  [AXI_ADDR_WIDTH-1:0] s_axi_araddr;
reg                       s_axi_arvalid;
wire                      s_axi_arready;

// Read data
wire [AXI_DATA_WIDTH-1:0] s_axi_rdata;
wire [1:0]                s_axi_rresp;
wire                      s_axi_rvalid;
reg                       s_axi_rready;


// ============================================================
// Image memory
// ============================================================

reg [31:0] image_mem [0:PIXEL_COUNT-1];


// ============================================================
// Output storage
// ============================================================

reg [7:0] zone_output [0:NUM_ZONES-1];

integer i;
integer word_idx;
integer zone_idx;

integer fd_txt;
integer fd_csv;

// ============================================================
// CNN intermediate OP dump files
// ============================================================

integer fd_op1;
integer fd_op2;
integer fd_op3;
integer fd_op4;
integer fd_op5;
integer fd_op6;
integer fd_op7;
integer fd_op8;

reg [31:0] read_data;
reg [31:0] status_data;

integer timeout_count;


// ============================================================
// DUT
// ============================================================
//
// !!! ? 裡?  ?  ?????  ?  ??要 ?  ?  ?? Packaged IP ?  ??  ? 地?   !!!
//
// 如 ?  ?  ?? top 不是 adaptive_zone_cnn_v1_0??
// ?  ??要 ?? module name / port mapping??
// ============================================================

adaptive_zone_cnn_top dut (

    // --------------------------------------------------------
    // Clock / Reset
    // --------------------------------------------------------

    .aclk               (clk),
    .aresetn            (resetn),

    // --------------------------------------------------------
    // AXI4-Stream RGB input
    // --------------------------------------------------------

    .s_axis_tdata       (s_axis_tdata),
    .s_axis_tvalid      (s_axis_tvalid),
    .s_axis_tready      (s_axis_tready),
    .s_axis_tlast       (s_axis_tlast),

    // --------------------------------------------------------
    // AXI4-Lite
    // --------------------------------------------------------

    .s_axi_awaddr       (s_axi_awaddr),
    .s_axi_awvalid      (s_axi_awvalid),
    .s_axi_awready      (s_axi_awready),

    .s_axi_wdata        (s_axi_wdata),
    .s_axi_wstrb        (s_axi_wstrb),
    .s_axi_wvalid       (s_axi_wvalid),
    .s_axi_wready       (s_axi_wready),

    .s_axi_bresp        (s_axi_bresp),
    .s_axi_bvalid       (s_axi_bvalid),
    .s_axi_bready       (s_axi_bready),

    .s_axi_araddr       (s_axi_araddr),
    .s_axi_arvalid      (s_axi_arvalid),
    .s_axi_arready      (s_axi_arready),

    .s_axi_rdata        (s_axi_rdata),
    .s_axi_rresp        (s_axi_rresp),
    .s_axi_rvalid       (s_axi_rvalid),
    .s_axi_rready       (s_axi_rready),

    .interrupt          (interrupt)

);


// ============================================================
// AXI-Lite Write Task
// ============================================================

task automatic axi_write;
    input [AXI_ADDR_WIDTH-1:0] addr;
    input [31:0] data;

    reg aw_done;
    reg w_done;

    begin

        @(posedge clk);

        s_axi_awaddr  <= addr;
        s_axi_awvalid <= 1'b1;

        s_axi_wdata   <= data;
        s_axi_wstrb   <= 4'hF;
        s_axi_wvalid  <= 1'b1;

        s_axi_bready  <= 1'b1;

        aw_done = 1'b0;
        w_done  = 1'b0;

        // AW ??? W ?  ?  ?? channel
        while (!(aw_done && w_done)) begin

            @(posedge clk);

            if (s_axi_awvalid && s_axi_awready) begin
                s_axi_awvalid <= 1'b0;
                aw_done = 1'b1;
            end

            if (s_axi_wvalid && s_axi_wready) begin
                s_axi_wvalid <= 1'b0;
                w_done = 1'b1;
            end

        end

        // ?? BRESP
        while (!s_axi_bvalid)
            @(posedge clk);

        if (s_axi_bresp != 2'b00) begin
            $display(
                "[AXI WRITE ERROR] addr=0x%03X BRESP=%b",
                addr,
                s_axi_bresp
            );
        end

        @(posedge clk);

        s_axi_bready <= 1'b0;

    end
endtask


// ============================================================
// AXI-Lite Read Task
// ============================================================

task automatic axi_read;
    input  [AXI_ADDR_WIDTH-1:0] addr;
    output [31:0] data;

    begin

        @(posedge clk);

        s_axi_araddr  <= addr;
        s_axi_arvalid <= 1'b1;
        s_axi_rready  <= 1'b1;

        // AR handshake
        while (!(s_axi_arvalid && s_axi_arready))
            @(posedge clk);

        @(posedge clk);

        s_axi_arvalid <= 1'b0;

        // ?? RVALID
        while (!s_axi_rvalid)
            @(posedge clk);

        data = s_axi_rdata;

        if (s_axi_rresp != 2'b00) begin
            $display(
                "[AXI READ ERROR] addr=0x%03X RRESP=%b",
                addr,
                s_axi_rresp
            );
        end

        @(posedge clk);

        s_axi_rready <= 1'b0;

    end
endtask


// ============================================================
// Send one AXI Stream pixel
// ============================================================

task send_axis_pixel;

    input [31:0] pixel;
    input        last_pixel;

    begin

        s_axis_tdata  <= pixel;
        s_axis_tvalid <= 1'b1;
        s_axis_tlast  <= last_pixel;

        // 等?? AXI4-Stream handshake
        @(posedge clk);

        while (!s_axis_tready) begin
            @(posedge clk);
        end

        // 走到?裡?表??
        // TVALID = 1
        // TREADY = 1
        // ? pixel 已?被 DUT ??

        s_axis_tvalid <= 1'b0;
        s_axis_tlast  <= 1'b0;
        s_axis_tdata  <= 32'd0;

        @(posedge clk);

    end

endtask


// ============================================================
// Send complete RGB frame
// ============================================================

task automatic send_frame;

    integer p;

    begin

        $display("");
        $display("============================================================");
        $display("Sending RGB Frame");
        $display("============================================================");
        $display("Resolution  : %0d x %0d",
                 IMAGE_WIDTH,
                 IMAGE_HEIGHT);
        $display("Pixel count : %0d", PIXEL_COUNT);
        $display("");

        for (p = 0; p < PIXEL_COUNT; p = p + 1) begin

            send_axis_pixel(
                image_mem[p],
                (p == PIXEL_COUNT - 1)
            );

            // 顯示? 度
            if ((p % 10000) == 0) begin
                $display(
                    "[AXIS] sent %0d / %0d pixels",
                    p,
                    PIXEL_COUNT
                );
            end

        end

        $display(
            "[AXIS] Frame transfer complete: %0d pixels",
            PIXEL_COUNT
        );

    end

endtask


// ============================================================
// Wait CNN DONE
// ============================================================

task automatic wait_for_done;

    begin

        timeout_count = 0;
        status_data   = 32'd0;

        $display("");
        $display("============================================================");
        $display("Waiting for CNN DONE");
        $display("============================================================");

        while (status_data[STATUS_DONE] == 1'b0) begin

            axi_read(REG_STATUS, status_data);

            if (status_data[STATUS_ERROR]) begin

                $display("");
                $display("!!!!!!!!!!!!!! DUT ERROR !!!!!!!!!!!!!!");

                axi_read(REG_ERROR_CODE, read_data);

                $display(
                    "ERROR_CODE = 0x%08X",
                    read_data
                );

                $finish;

            end

            timeout_count = timeout_count + 1;

            if ((timeout_count % 1000) == 0) begin

                $display(
                    "[STATUS] BUSY=%0d DONE=%0d ERROR=%0d",
                    status_data[STATUS_BUSY],
                    status_data[STATUS_DONE],
                    status_data[STATUS_ERROR]
                );

            end

            // ?  ?? simulation 永 ? 卡??
            if (timeout_count > 1000000) begin

                $display("");
                $display("!!!!!!!!!!!!!! TIMEOUT !!!!!!!!!!!!!!");
                $display(
                    "Last STATUS = 0x%08X",
                    status_data
                );

                $finish;

            end

        end

        $display("");
        $display("[PASS] DONE detected.");
        $display(
            "STATUS = 0x%08X",
            status_data
        );

    end

endtask


// ============================================================
// Read 192 output zones
// ============================================================

task automatic read_output_map;

    reg [31:0] word_data;
    integer w;

    begin

        $display("");
        $display("============================================================");
        $display("Reading 192-zone Output Map");
        $display("============================================================");

        for (w = 0; w < NUM_WORDS; w = w + 1) begin

            axi_read(
                REG_OUTPUT_BASE + (w * 4),
                word_data
            );

            zone_output[w * 4 + 0] = word_data[7:0];
            zone_output[w * 4 + 1] = word_data[15:8];
            zone_output[w * 4 + 2] = word_data[23:16];
            zone_output[w * 4 + 3] = word_data[31:24];

            $display(
                "ADDR 0x%03X : %08X -> Zones %0d~%0d = %0d %0d %0d %0d",
                REG_OUTPUT_BASE + (w * 4),
                word_data,
                w * 4,
                w * 4 + 3,
                word_data[7:0],
                word_data[15:8],
                word_data[23:16],
                word_data[31:24]
            );

        end

    end

endtask


// ============================================================
// Save TXT
//
// Format:
// one zone value per line
// ============================================================

task automatic save_output_txt;

    integer z;

    begin

        fd_txt = $fopen("rtl_output.txt", "w");

        if (fd_txt == 0) begin
            $display("[ERROR] Cannot open rtl_output.txt");
            $finish;
        end

        for (z = 0; z < NUM_ZONES; z = z + 1) begin
            $fwrite(
                fd_txt,
                "%0d\n",
                zone_output[z]
            );
        end

        $fclose(fd_txt);

        $display("");
        $display("[FILE] rtl_output.txt written.");

    end

endtask


// ============================================================
// Save CSV
//
// Columns:
// zone_id,zone_x,zone_y,value,hex
// ============================================================

task automatic save_output_csv;

    integer z;
    integer zx;
    integer zy;

    begin

        fd_csv = $fopen("rtl_output.csv", "w");

        if (fd_csv == 0) begin
            $display("[ERROR] Cannot open rtl_output.csv");
            $finish;
        end

        $fwrite(
            fd_csv,
            "zone_id,zone_x,zone_y,value,hex\n"
        );

        for (z = 0; z < NUM_ZONES; z = z + 1) begin

            zx = z % 24;
            zy = z / 24;

            $fwrite(
                fd_csv,
                "%0d,%0d,%0d,%0d,0x%02X\n",
                z,
                zx,
                zy,
                zone_output[z],
                zone_output[z]
            );

        end

        $fclose(fd_csv);

        $display("[FILE] rtl_output.csv written.");

    end

endtask

// ============================================================
// Print 24 x 8 map
// ============================================================

task automatic print_zone_map;

    integer x;
    integer y;
    integer z;

    begin

        $display("");
        $display("============================================================");
        $display("24 x 8 RTL Backlight Map");
        $display("============================================================");

        for (y = 0; y < 8; y = y + 1) begin

            $write("Row %0d : ", y);

            for (x = 0; x < 24; x = x + 1) begin

                z = y * 24 + x;

                $write(
                    "%3d ",
                    zone_output[z]
                );

            end

            $write("\n");

        end

    end

endtask

task dump_preprocess_features;

    integer fd;
    integer fd_flat_i8;
    integer fd_flat_u8;
    integer z;
    integer addr;

    integer mean_i8;
    integer max_i8;
    integer var_i8;

    integer mean_u8;
    integer max_u8;
    integer var_u8;

    reg signed [7:0] mean_raw;
    reg signed [7:0] max_raw;
    reg signed [7:0] var_raw;

    reg signed [7:0] flat_raw;
    integer flat_i8;
    integer flat_u8;

    begin

        // ----------------------------------------------------
        // The real hierarchy, confirmed from the supplied RTL:
        //
        // dut
        //   `-- u_adaptive_zone_cnn_core
        //         `-- feature_stage_mem[0:575]
        //
        // feature_stage_mem is SIGNED INT8.
        //
        // Layout:
        //   addr = zone_id * 3 + channel
        //   channel 0 = Mean
        //   channel 1 = Max
        //   channel 2 = Variance
        //
        // For comparison:
        //   INT8 value = signed(feature_stage_mem[addr])
        //   UINT8 equivalent = INT8 + 128
        // ----------------------------------------------------

        fd = $fopen(
            "rtl_preprocess_features.csv",
            "w"
        );

        if (fd == 0) begin
            $display(
                "[ERROR] Cannot open rtl_preprocess_features.csv"
            );
            $finish;
        end

        fd_flat_i8 = $fopen(
            "rtl_preprocess_flat_int8.txt",
            "w"
        );

        if (fd_flat_i8 == 0) begin
            $display(
                "[ERROR] Cannot open rtl_preprocess_flat_int8.txt"
            );
            $finish;
        end

        fd_flat_u8 = $fopen(
            "rtl_preprocess_flat_uint8.txt",
            "w"
        );

        if (fd_flat_u8 == 0) begin
            $display(
                "[ERROR] Cannot open rtl_preprocess_flat_uint8.txt"
            );
            $finish;
        end

        $fwrite(
            fd,
            "zone_id,zone_x,zone_y,"
        );

        $fwrite(
            fd,
            "mean_u8,max_u8,variance_u8,"
        );

        $fwrite(
            fd,
            "mean_int8,max_int8,variance_int8,"
        );

        $fwrite(
            fd,
            "mean_hex,max_hex,variance_hex\n"
        );


        // ----------------------------------------------------
        // Zone-oriented CSV
        // ----------------------------------------------------

        for (z = 0; z < 192; z = z + 1) begin

            mean_raw =
                dut.u_adaptive_zone_cnn_core.feature_stage_mem[
                    z * 3 + 0
                ];

            max_raw =
                dut.u_adaptive_zone_cnn_core.feature_stage_mem[
                    z * 3 + 1
                ];

            var_raw =
                dut.u_adaptive_zone_cnn_core.feature_stage_mem[
                    z * 3 + 2
                ];

            mean_i8 = $signed(mean_raw);
            max_i8  = $signed(max_raw);
            var_i8  = $signed(var_raw);

            mean_u8 = mean_i8 + 128;
            max_u8  = max_i8  + 128;
            var_u8  = var_i8  + 128;

            $fwrite(
                fd,
                "%0d,%0d,%0d,",
                z,
                z % 24,
                z / 24
            );

            $fwrite(
                fd,
                "%0d,%0d,%0d,",
                mean_u8,
                max_u8,
                var_u8
            );

            $fwrite(
                fd,
                "%0d,%0d,%0d,",
                mean_i8,
                max_i8,
                var_i8
            );

            $fwrite(
                fd,
                "0x%02X,0x%02X,0x%02X\n",
                mean_raw,
                max_raw,
                var_raw
            );

        end


        // ----------------------------------------------------
        // Flat 576-value files, in the exact order consumed
        // by cnn_controller RAM A.
        // ----------------------------------------------------

        for (addr = 0; addr < 576; addr = addr + 1) begin

            flat_raw =
                dut.u_adaptive_zone_cnn_core.feature_stage_mem[
                    addr
                ];

            flat_i8 = $signed(flat_raw);
            flat_u8 = flat_i8 + 128;

            $fwrite(
                fd_flat_i8,
                "%0d\n",
                flat_i8
            );

            $fwrite(
                fd_flat_u8,
                "%0d\n",
                flat_u8
            );

        end

        $fclose(fd);
        $fclose(fd_flat_i8);
        $fclose(fd_flat_u8);

        $display("");
        $display(
            "[FILE] rtl_preprocess_features.csv written."
        );
        $display(
            "[FILE] rtl_preprocess_flat_int8.txt written."
        );
        $display(
            "[FILE] rtl_preprocess_flat_uint8.txt written."
        );

    end

endtask



// ============================================================
// CNN Intermediate OP Monitor
//
// Confirmed hierarchy:
//
// dut
//  `-- u_adaptive_zone_cnn_core
//       `-- u_cnn_controller
//
// Rather than reading RAM after an OP has already been overwritten,
// this monitor captures the controller's actual write stream at the
// exact cycle each OP writes its output.
//
// Conv OPs:
//   OP1 -> conv output, 192 elements
//   OP2 -> conv output, 1536 elements
//   OP3 -> conv output, 1536 elements
//   OP4 -> conv output, 1536 elements
//   OP6 -> conv output,  768 elements
//   OP7 -> conv output,  192 elements
//
// ADD OPs:
//   OP5 -> add output, 1536 elements
//   OP8 -> add output,  192 elements
//
// CSV format:
//   addr,value_int8,hex
// ============================================================

initial begin

    fd_op1 = $fopen("rtl_op1_int8.csv", "w");
    fd_op2 = $fopen("rtl_op2_int8.csv", "w");
    fd_op3 = $fopen("rtl_op3_int8.csv", "w");
    fd_op4 = $fopen("rtl_op4_int8.csv", "w");
    fd_op5 = $fopen("rtl_op5_int8.csv", "w");
    fd_op6 = $fopen("rtl_op6_int8.csv", "w");
    fd_op7 = $fopen("rtl_op7_int8.csv", "w");
    fd_op8 = $fopen("rtl_op8_int8.csv", "w");

    if (
        fd_op1 == 0 ||
        fd_op2 == 0 ||
        fd_op3 == 0 ||
        fd_op4 == 0 ||
        fd_op5 == 0 ||
        fd_op6 == 0 ||
        fd_op7 == 0 ||
        fd_op8 == 0
    ) begin

        $display(
            "[ERROR] Cannot open one or more RTL OP dump files."
        );

        $finish;

    end

    $fwrite(fd_op1, "addr,value_int8,hex\n");
    $fwrite(fd_op2, "addr,value_int8,hex\n");
    $fwrite(fd_op3, "addr,value_int8,hex\n");
    $fwrite(fd_op4, "addr,value_int8,hex\n");
    $fwrite(fd_op5, "addr,value_int8,hex\n");
    $fwrite(fd_op6, "addr,value_int8,hex\n");
    $fwrite(fd_op7, "addr,value_int8,hex\n");
    $fwrite(fd_op8, "addr,value_int8,hex\n");

end


always @(posedge clk) begin

    if (resetn) begin

        // ----------------------------------------------------
        // Shared Conv Engine outputs
        // ----------------------------------------------------

        if (
            dut.u_adaptive_zone_cnn_core
               .u_cnn_controller
               .conv_output_wr_en
        ) begin

            case (
                dut.u_adaptive_zone_cnn_core
                   .u_cnn_controller
                   .current_conv_op
            )

                4'd1:
                begin
                    $fwrite(
                        fd_op1,
                        "%0d,%0d,0x%02X\n",
                        dut.u_adaptive_zone_cnn_core
                           .u_cnn_controller
                           .conv_output_wr_addr,
                        $signed(
                            dut.u_adaptive_zone_cnn_core
                               .u_cnn_controller
                               .conv_output_wr_data
                        ),
                        dut.u_adaptive_zone_cnn_core
                           .u_cnn_controller
                           .conv_output_wr_data
                    );
                end

                4'd2:
                begin
                    $fwrite(
                        fd_op2,
                        "%0d,%0d,0x%02X\n",
                        dut.u_adaptive_zone_cnn_core
                           .u_cnn_controller
                           .conv_output_wr_addr,
                        $signed(
                            dut.u_adaptive_zone_cnn_core
                               .u_cnn_controller
                               .conv_output_wr_data
                        ),
                        dut.u_adaptive_zone_cnn_core
                           .u_cnn_controller
                           .conv_output_wr_data
                    );
                end

                4'd3:
                begin
                    $fwrite(
                        fd_op3,
                        "%0d,%0d,0x%02X\n",
                        dut.u_adaptive_zone_cnn_core
                           .u_cnn_controller
                           .conv_output_wr_addr,
                        $signed(
                            dut.u_adaptive_zone_cnn_core
                               .u_cnn_controller
                               .conv_output_wr_data
                        ),
                        dut.u_adaptive_zone_cnn_core
                           .u_cnn_controller
                           .conv_output_wr_data
                    );
                end

                4'd4:
                begin
                    $fwrite(
                        fd_op4,
                        "%0d,%0d,0x%02X\n",
                        dut.u_adaptive_zone_cnn_core
                           .u_cnn_controller
                           .conv_output_wr_addr,
                        $signed(
                            dut.u_adaptive_zone_cnn_core
                               .u_cnn_controller
                               .conv_output_wr_data
                        ),
                        dut.u_adaptive_zone_cnn_core
                           .u_cnn_controller
                           .conv_output_wr_data
                    );
                end

                4'd6:
                begin
                    $fwrite(
                        fd_op6,
                        "%0d,%0d,0x%02X\n",
                        dut.u_adaptive_zone_cnn_core
                           .u_cnn_controller
                           .conv_output_wr_addr,
                        $signed(
                            dut.u_adaptive_zone_cnn_core
                               .u_cnn_controller
                               .conv_output_wr_data
                        ),
                        dut.u_adaptive_zone_cnn_core
                           .u_cnn_controller
                           .conv_output_wr_data
                    );
                end

                4'd7:
                begin
                    $fwrite(
                        fd_op7,
                        "%0d,%0d,0x%02X\n",
                        dut.u_adaptive_zone_cnn_core
                           .u_cnn_controller
                           .conv_output_wr_addr,
                        $signed(
                            dut.u_adaptive_zone_cnn_core
                               .u_cnn_controller
                               .conv_output_wr_data
                        ),
                        dut.u_adaptive_zone_cnn_core
                           .u_cnn_controller
                           .conv_output_wr_data
                    );
                end

            endcase

        end


        // ----------------------------------------------------
        // Shared Quantized ADD Engine outputs
        //
        // Controller state values from supplied cnn_controller.v:
        //
        //   S_WAIT_OP5 = 6'd10
        //   S_WAIT_OP8 = 6'd16
        // ----------------------------------------------------

        if (
            dut.u_adaptive_zone_cnn_core
               .u_cnn_controller
               .add_output_wr_en
        ) begin

            if (
                dut.u_adaptive_zone_cnn_core
                   .u_cnn_controller
                   .state == 6'd10
            ) begin

                $fwrite(
                    fd_op5,
                    "%0d,%0d,0x%02X\n",
                    dut.u_adaptive_zone_cnn_core
                       .u_cnn_controller
                       .add_output_wr_addr,
                    $signed(
                        dut.u_adaptive_zone_cnn_core
                           .u_cnn_controller
                           .add_output_wr_data
                    ),
                    dut.u_adaptive_zone_cnn_core
                       .u_cnn_controller
                       .add_output_wr_data
                );

            end
            else if (
                dut.u_adaptive_zone_cnn_core
                   .u_cnn_controller
                   .state == 6'd16
            ) begin

                $fwrite(
                    fd_op8,
                    "%0d,%0d,0x%02X\n",
                    dut.u_adaptive_zone_cnn_core
                       .u_cnn_controller
                       .add_output_wr_addr,
                    $signed(
                        dut.u_adaptive_zone_cnn_core
                           .u_cnn_controller
                           .add_output_wr_data
                    ),
                    dut.u_adaptive_zone_cnn_core
                       .u_cnn_controller
                       .add_output_wr_data
                );

            end

        end

    end

end


task close_op_dump_files;
    begin

        $fclose(fd_op1);
        $fclose(fd_op2);
        $fclose(fd_op3);
        $fclose(fd_op4);
        $fclose(fd_op5);
        $fclose(fd_op6);
        $fclose(fd_op7);
        $fclose(fd_op8);

        $display("");
        $display("[FILE] rtl_op1_int8.csv written (expected 192 rows).");
        $display("[FILE] rtl_op2_int8.csv written (expected 1536 rows).");
        $display("[FILE] rtl_op3_int8.csv written (expected 1536 rows).");
        $display("[FILE] rtl_op4_int8.csv written (expected 1536 rows).");
        $display("[FILE] rtl_op5_int8.csv written (expected 1536 rows).");
        $display("[FILE] rtl_op6_int8.csv written (expected 768 rows).");
        $display("[FILE] rtl_op7_int8.csv written (expected 192 rows).");
        $display("[FILE] rtl_op8_int8.csv written (expected 192 rows).");

    end
endtask


// ============================================================
// Main test
// ============================================================

initial begin

    // --------------------------------------------------------
    // Initial values
    // --------------------------------------------------------

    resetn = 1'b0;

    s_axis_tdata  = 32'd0;
    s_axis_tvalid = 1'b0;
    s_axis_tlast  = 1'b0;

    s_axi_awaddr  = 0;
    s_axi_awvalid = 0;

    s_axi_wdata   = 0;
    s_axi_wstrb   = 0;
    s_axi_wvalid  = 0;

    s_axi_bready  = 0;

    s_axi_araddr  = 0;
    s_axi_arvalid = 0;

    s_axi_rready  = 0;


    // --------------------------------------------------------
    // Load image
    // --------------------------------------------------------

    $display("");
    $display("============================================================");
    $display("Adaptive Zone CNN Full-IP Image Test");
    $display("============================================================");

    $display(
        "Loading image_rgb888.mem (%0d pixels)...",
        PIXEL_COUNT
    );

    $readmemh(
        "image_rgb888.mem",
        image_mem
    );

    $display("[PASS] Image memory loaded.");

    $display("");
    $display("First pixels:");

    for (i = 0; i < 8 && i < PIXEL_COUNT; i = i + 1) begin

        $display(
            "Pixel[%0d] = 0x%08X  R=%0d G=%0d B=%0d",
            i,
            image_mem[i],
            image_mem[i][23:16],
            image_mem[i][15:8],
            image_mem[i][7:0]
        );

    end


    // --------------------------------------------------------
    // Reset
    // --------------------------------------------------------

    repeat (20)
        @(posedge clk);

    resetn <= 1'b1;

    repeat (20)
        @(posedge clk);

    $display("");
    $display("[PASS] Reset released.");


    // --------------------------------------------------------
    // Optional software reset
    // --------------------------------------------------------

    $display("");
    $display("Soft reset...");

    axi_write(
        REG_CONTROL,
        CTRL_SOFT_RESET
    );

    repeat (10)
        @(posedge clk);


    // --------------------------------------------------------
    // Configure image size
    // --------------------------------------------------------

    $display("");
    $display("Configure IMAGE_WIDTH / IMAGE_HEIGHT");

    axi_write(
        REG_IMAGE_WIDTH,
        IMAGE_WIDTH
    );

    axi_write(
        REG_IMAGE_HEIGHT,
        IMAGE_HEIGHT
    );


    // Read back
    axi_read(
        REG_IMAGE_WIDTH,
        read_data
    );

    $display(
        "IMAGE_WIDTH  readback = %0d",
        read_data
    );

    axi_read(
        REG_IMAGE_HEIGHT,
        read_data
    );

    $display(
        "IMAGE_HEIGHT readback = %0d",
        read_data
    );


    // --------------------------------------------------------
    // START
    // --------------------------------------------------------

    $display("");
    $display("Starting Adaptive Zone CNN...");

    axi_write(
        REG_CONTROL,
        CTRL_START
    );

    // ?? core/preprocessing FSM ? 入 PRE_WAIT
    repeat (10)
        @(posedge clk);


    // --------------------------------------------------------
    // Send image
    // --------------------------------------------------------

    send_frame();


    // --------------------------------------------------------
    // Wait CNN
    // --------------------------------------------------------

    wait_for_done();
    
    dump_preprocess_features();

    read_output_map();


    // --------------------------------------------------------
    // Read diagnostics
    // --------------------------------------------------------

    $display("");
    $display("============================================================");
    $display("Diagnostics");
    $display("============================================================");

    axi_read(
        REG_PIXEL_COUNT,
        read_data
    );

    $display(
        "PIXEL_COUNT     = %0d (expected %0d)",
        read_data,
        PIXEL_COUNT
    );

    if (read_data != PIXEL_COUNT) begin
        $display(
            "[WARNING] Pixel count mismatch!"
        );
    end
    else begin
        $display(
            "[PASS] PIXEL_COUNT correct."
        );
    end


    axi_read(
        REG_CNN_CYCLE_COUNT,
        read_data
    );

    $display(
        "CNN_CYCLE_COUNT = %0d",
        read_data
    );


    axi_read(
        REG_FRAME_COUNT,
        read_data
    );

    $display(
        "FRAME_COUNT     = %0d",
        read_data
    );


    axi_read(
        REG_ERROR_CODE,
        read_data
    );

    $display(
        "ERROR_CODE      = 0x%08X",
        read_data
    );


    // --------------------------------------------------------
    // Read 192 zones
    // --------------------------------------------------------

    read_output_map();


    // --------------------------------------------------------
    // Display map
    // --------------------------------------------------------

    print_zone_map();


    // --------------------------------------------------------
    // Save files
    // --------------------------------------------------------

    save_output_txt();
    save_output_csv();


    // --------------------------------------------------------
    // Close intermediate OP dump files
    // --------------------------------------------------------

    close_op_dump_files();


    // --------------------------------------------------------
    // Finish
    // --------------------------------------------------------

    $display("");
    $display("============================================================");
    $display("SIMULATION COMPLETE");
    $display("============================================================");
    $display("Generated:");
    $display("  rtl_preprocess_features.csv");
    $display("  rtl_preprocess_flat_int8.txt");
    $display("  rtl_preprocess_flat_uint8.txt");
    $display("  rtl_op1_int8.csv");
    $display("  rtl_op2_int8.csv");
    $display("  rtl_op3_int8.csv");
    $display("  rtl_op4_int8.csv");
    $display("  rtl_op5_int8.csv");
    $display("  rtl_op6_int8.csv");
    $display("  rtl_op7_int8.csv");
    $display("  rtl_op8_int8.csv");
    $display("  rtl_output.txt");
    $display("  rtl_output.csv");
    $display("");
    $display("Next:");
    $display("  Compare these 192 values with Host-PC output.");
    $display("============================================================");

    repeat (20)
        @(posedge clk);

    $finish;

end


endmodule