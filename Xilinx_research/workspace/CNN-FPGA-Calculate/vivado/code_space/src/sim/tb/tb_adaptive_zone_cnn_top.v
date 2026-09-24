`timescale 1ns / 1ps

module tb_adaptive_zone_cnn_top;

    localparam integer IMAGE_W  = 47;
    localparam integer IMAGE_H  = 15;
    localparam integer PIXELS   = IMAGE_W * IMAGE_H;
    localparam integer OUTPUTS  = 192;

    localparam [11:0] ADDR_CONTROL          = 12'h000;
    localparam [11:0] ADDR_STATUS           = 12'h004;
    localparam [11:0] ADDR_IMAGE_WIDTH      = 12'h008;
    localparam [11:0] ADDR_IMAGE_HEIGHT     = 12'h00C;
    localparam [11:0] ADDR_PIXEL_COUNT      = 12'h010;
    localparam [11:0] ADDR_CNN_CYCLE_COUNT = 12'h014;
    localparam [11:0] ADDR_FRAME_COUNT      = 12'h018;
    localparam [11:0] ADDR_ERROR_CODE       = 12'h01C;
    localparam [11:0] ADDR_OUTPUT_BASE      = 12'h100;

    // ========================================================================
    // Clock / reset
    // ========================================================================

    reg aclk;
    reg aresetn;

    initial begin
        aclk = 1'b0;
        forever #5 aclk = ~aclk;   // 100 MHz
    end


    // ========================================================================
    // AXI4-Stream
    // ========================================================================

    reg  [31:0] s_axis_tdata;
    reg         s_axis_tvalid;
    wire        s_axis_tready;
    reg         s_axis_tlast;


    // ========================================================================
    // AXI4-Lite
    // ========================================================================

    reg  [11:0] s_axi_awaddr;
    reg         s_axi_awvalid;
    wire        s_axi_awready;

    reg  [31:0] s_axi_wdata;
    reg  [3:0]  s_axi_wstrb;
    reg         s_axi_wvalid;
    wire        s_axi_wready;

    wire [1:0]  s_axi_bresp;
    wire        s_axi_bvalid;
    reg         s_axi_bready;

    reg  [11:0] s_axi_araddr;
    reg         s_axi_arvalid;
    wire        s_axi_arready;

    wire [31:0] s_axi_rdata;
    wire [1:0]  s_axi_rresp;
    wire        s_axi_rvalid;
    reg         s_axi_rready;

    wire        interrupt;


    // ========================================================================
    // Test vectors
    // ========================================================================

    reg [23:0] rgb_mem [0:PIXELS-1];
    reg [7:0]  golden_output [0:OUTPUTS-1];
    reg [7:0]  readback_output [0:OUTPUTS-1];


    // ========================================================================
    // DUT
    // ========================================================================

    adaptive_zone_cnn_top dut
    (
        .aclk (
            aclk
        ),

        .aresetn (
            aresetn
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

        .interrupt (
            interrupt
        )
    );


    // ========================================================================
    // Variables
    // ========================================================================

    integer i;
    integer p;
    integer word_idx;
    integer zone_idx;

    integer pass_count;
    integer fail_count;

    reg [31:0] rd_data;
    reg [31:0] status_data;
    reg [31:0] pixel_count_data;
    reg [31:0] cnn_cycle_data;
    reg [31:0] frame_count_data;
    reg [31:0] error_code_data;


    // ========================================================================
    // AXI-Lite write task
    //
    // This slave supports independent AW/W arrival, but the testbench drives
    // them together and waits for both handshakes.
    // ========================================================================

    task axi_write32;
        input [11:0] addr;
        input [31:0] data;

        reg aw_done;
        reg w_done;

        begin

            aw_done = 1'b0;
            w_done  = 1'b0;

            @(negedge aclk);

            s_axi_awaddr  = addr;
            s_axi_awvalid = 1'b1;

            s_axi_wdata   = data;
            s_axi_wstrb   = 4'hF;
            s_axi_wvalid  = 1'b1;

            // ------------------------------------------------------------
            // Wait for AW and W handshakes independently.
            // ------------------------------------------------------------

            while (
                !aw_done
                ||
                !w_done
            ) begin

                @(posedge aclk);
                #1;

                if (
                    s_axi_awvalid
                    &&
                    s_axi_awready
                ) begin

                    aw_done = 1'b1;

                end

                if (
                    s_axi_wvalid
                    &&
                    s_axi_wready
                ) begin

                    w_done = 1'b1;

                end

                @(negedge aclk);

                if (aw_done)
                    s_axi_awvalid = 1'b0;

                if (w_done)
                    s_axi_wvalid = 1'b0;

            end


            // ------------------------------------------------------------
            // Wait write response
            // ------------------------------------------------------------

            while (
                s_axi_bvalid
                !==
                1'b1
            ) begin

                @(posedge aclk);
                #1;

            end

            if (
                s_axi_bresp
                !==
                2'b00
            ) begin

                $display(
                    "[AXI WRITE FAIL] addr=%03x BRESP=%02b",
                    addr,
                    s_axi_bresp
                );

                fail_count = fail_count + 1;

            end

            // BREADY is kept high; allow response to clear.
            @(posedge aclk);
            #1;

        end
    endtask


    // ========================================================================
    // AXI-Lite read task
    // ========================================================================

    task axi_read32;
        input  [11:0] addr;
        output [31:0] data;

        reg ar_done;

        begin

            ar_done = 1'b0;
            data    = 32'd0;

            @(negedge aclk);

            s_axi_araddr  = addr;
            s_axi_arvalid = 1'b1;


            // ------------------------------------------------------------
            // Address handshake
            // ------------------------------------------------------------

            while (!ar_done) begin

                @(posedge aclk);
                #1;

                if (
                    s_axi_arvalid
                    &&
                    s_axi_arready
                ) begin

                    ar_done = 1'b1;

                end

            end


            // The slave produces RVALID/RDATA on the same accepted request
            // edge. Capture it before allowing another clock to clear it.

            if (
                s_axi_rvalid
                !==
                1'b1
            ) begin

                while (
                    s_axi_rvalid
                    !==
                    1'b1
                ) begin

                    @(posedge aclk);
                    #1;

                end

            end

            data = s_axi_rdata;

            if (
                s_axi_rresp
                !==
                2'b00
            ) begin

                $display(
                    "[AXI READ FAIL] addr=%03x RRESP=%02b",
                    addr,
                    s_axi_rresp
                );

                fail_count = fail_count + 1;

            end


            @(negedge aclk);

            s_axi_arvalid = 1'b0;

            // Allow RVALID to clear.
            @(posedge aclk);
            #1;

        end
    endtask


    // ========================================================================
    // AXI4-Stream frame sender
    //
    // One RGB pixel per beat:
    //
    // [31:24] = 0
    // [23:16] = R
    // [15:8]  = G
    // [7:0]   = B
    //
    // TLAST is asserted ONLY on pixel 704 (last pixel of full frame).
    // ========================================================================

    task send_rgb_frame;
        integer axis_accepted;
        integer axis_send_count;

        begin

            axis_send_count =
                0;

            // ------------------------------------------------------------
            // Wait until processing core is actually ready.
            // ------------------------------------------------------------

            wait (
                s_axis_tready ===
                1'b1
            );

            $display(
                "AXIS ready. Sending %0d RGB pixels...",
                PIXELS
            );


            // ------------------------------------------------------------
            // Send exactly PIXELS beats
            // ------------------------------------------------------------

            for (
                p = 0;
                p < PIXELS;
                p = p + 1
            ) begin

                axis_accepted =
                    0;


                // --------------------------------------------------------
                // Drive current beat on falling edge.
                // It will therefore be stable before next rising edge.
                // --------------------------------------------------------

                @(negedge aclk);

                s_axis_tdata =
                {
                    8'h00,
                    rgb_mem[p]
                };

                s_axis_tvalid =
                    1'b1;

                s_axis_tlast =
                    (
                        p == PIXELS - 1
                    );


                // --------------------------------------------------------
                // Wait for EXACTLY ONE handshake.
                //
                // Once a rising edge sees TREADY=1 while TVALID=1,
                // this beat has been transferred.
                // --------------------------------------------------------

                while (
                    axis_accepted == 0
                ) begin

                    @(posedge aclk);

                    if (
                        s_axis_tready ===
                        1'b1
                    ) begin

                        axis_accepted =
                            1;

                        axis_send_count =
                            axis_send_count
                            +
                            1;

                    end

                end


                // --------------------------------------------------------
                // IMPORTANT:
                //
                // Deassert TVALID immediately at the following falling edge.
                //
                // Therefore the same TDATA can NEVER be accepted again on
                // another rising edge.
                // --------------------------------------------------------

                @(negedge aclk);

                s_axis_tvalid =
                    1'b0;

                s_axis_tlast =
                    1'b0;

            end


            // ------------------------------------------------------------
            // Return bus to idle
            // ------------------------------------------------------------

            s_axis_tdata =
                32'd0;


            $display(
                "AXIS frame transfer complete."
            );

            $display(
                "AXIS beats accepted by TB = %0d",
                axis_send_count
            );


            // ------------------------------------------------------------
            // Self-check
            // ------------------------------------------------------------

            if (
                axis_send_count
                !=
                PIXELS
            ) begin

                $display(
                    "[FAIL] AXIS TB accepted beats expected=%0d actual=%0d",
                    PIXELS,
                    axis_send_count
                );

                fail_count =
                    fail_count
                    +
                    1;

            end

        end
   endtask


    // ========================================================================
    // Main
    // ========================================================================

    initial begin

        // --------------------------------------------------------------------
        // Init
        // --------------------------------------------------------------------

        aresetn =
            1'b0;

        s_axis_tdata =
            32'd0;

        s_axis_tvalid =
            1'b0;

        s_axis_tlast =
            1'b0;

        s_axi_awaddr =
            12'd0;

        s_axi_awvalid =
            1'b0;

        s_axi_wdata =
            32'd0;

        s_axi_wstrb =
            4'h0;

        s_axi_wvalid =
            1'b0;

        s_axi_bready =
            1'b1;

        s_axi_araddr =
            12'd0;

        s_axi_arvalid =
            1'b0;

        s_axi_rready =
            1'b1;

        pass_count =
            0;

        fail_count =
            0;

        status_data =
            32'd0;

        pixel_count_data =
            32'd0;

        cnn_cycle_data =
            32'd0;

        frame_count_data =
            32'd0;

        error_code_data =
            32'd0;


        for (
            i = 0;
            i < OUTPUTS;
            i = i + 1
        ) begin

            readback_output[i] =
                8'd0;

        end


        // --------------------------------------------------------------------
        // Load vectors
        // --------------------------------------------------------------------

        $readmemh(
            "rgb888.mem",
            rgb_mem
        );

        $readmemh(
            "final_output_u8.mem",
            golden_output
        );


        $display(
            "============================================================"
        );

        $display(
            "ADAPTIVE ZONE CNN TOP FULL AXI TEST"
        );

        $display(
            "============================================================"
        );

        $display(
            "Resolution : %0d x %0d",
            IMAGE_W,
            IMAGE_H
        );

        $display(
            "Pixels     : %0d",
            PIXELS
        );

        $display(
            "Outputs    : %0d",
            OUTPUTS
        );

        $display(
            "============================================================"
        );


        // --------------------------------------------------------------------
        // Reset
        // --------------------------------------------------------------------

        repeat (10)
            @(posedge aclk);

        @(negedge aclk);

        aresetn =
            1'b1;

        repeat (5)
            @(posedge aclk);


        // ====================================================================
        // AXI-Lite configuration
        // ====================================================================

        $display(
            "Programming IMAGE_WIDTH..."
        );

        axi_write32(
            ADDR_IMAGE_WIDTH,
            IMAGE_W
        );


        $display(
            "Programming IMAGE_HEIGHT..."
        );

        axi_write32(
            ADDR_IMAGE_HEIGHT,
            IMAGE_H
        );


        // Verify configuration readback

        axi_read32(
            ADDR_IMAGE_WIDTH,
            rd_data
        );

        if (
            rd_data[15:0]
            !==
            IMAGE_W
        ) begin

            $display(
                "[FAIL] IMAGE_WIDTH readback expected=%0d actual=%0d",
                IMAGE_W,
                rd_data[15:0]
            );

            fail_count = fail_count + 1;

        end


        axi_read32(
            ADDR_IMAGE_HEIGHT,
            rd_data
        );

        if (
            rd_data[15:0]
            !==
            IMAGE_H
        ) begin

            $display(
                "[FAIL] IMAGE_HEIGHT readback expected=%0d actual=%0d",
                IMAGE_H,
                rd_data[15:0]
            );

            fail_count = fail_count + 1;

        end


        // ====================================================================
        // START
        // ====================================================================

        $display(
            "Issuing CONTROL.START..."
        );

        axi_write32(
            ADDR_CONTROL,
            32'h00000001
        );


        // ====================================================================
        // Send RGB AXIS frame
        // ====================================================================

        send_rgb_frame();


        // ====================================================================
        // Wait for inference completion
        // ====================================================================

        $display(
            "Waiting for interrupt..."
        );

        wait (
            interrupt
            ===
            1'b1
        );

        $display(
            "Interrupt received."
        );

        // Allow status/counters/output RAM to settle.
        repeat (4)
            @(posedge aclk);


        // ====================================================================
        // Read status registers
        // ====================================================================

        axi_read32(
            ADDR_STATUS,
            status_data
        );

        axi_read32(
            ADDR_PIXEL_COUNT,
            pixel_count_data
        );

        axi_read32(
            ADDR_CNN_CYCLE_COUNT,
            cnn_cycle_data
        );

        axi_read32(
            ADDR_FRAME_COUNT,
            frame_count_data
        );

        axi_read32(
            ADDR_ERROR_CODE,
            error_code_data
        );


        $display("");
        $display(
            "AXI-Lite status:"
        );

        $display(
            "STATUS          = 0x%08x",
            status_data
        );

        $display(
            "PIXEL_COUNT     = %0d",
            pixel_count_data
        );

        $display(
            "CNN_CYCLE_COUNT = %0d",
            cnn_cycle_data
        );

        $display(
            "FRAME_COUNT     = %0d",
            frame_count_data
        );

        $display(
            "ERROR_CODE      = 0x%08x",
            error_code_data
        );


        // ====================================================================
        // Status checks
        // ====================================================================

        // STATUS bit0 BUSY should be clear after completion.
        if (
            status_data[0]
            !==
            1'b0
        ) begin

            $display(
                "[FAIL] STATUS.BUSY expected 0 actual %b",
                status_data[0]
            );

            fail_count = fail_count + 1;

        end


        // STATUS bit1 DONE is sticky in Phase 9 v2.
        if (
            status_data[1]
            !==
            1'b1
        ) begin

            $display(
                "[FAIL] STATUS.DONE expected 1 actual %b",
                status_data[1]
            );

            fail_count = fail_count + 1;

        end


        // STATUS bit2 ERROR should be clear.
        if (
            status_data[2]
            !==
            1'b0
        ) begin

            $display(
                "[FAIL] STATUS.ERROR expected 0 actual %b",
                status_data[2]
            );

            fail_count = fail_count + 1;

        end


        if (
            pixel_count_data
            !==
            PIXELS
        ) begin

            $display(
                "[FAIL] PIXEL_COUNT expected=%0d actual=%0d",
                PIXELS,
                pixel_count_data
            );

            fail_count = fail_count + 1;

        end


        if (
            cnn_cycle_data
            !==
            32'd447589
        ) begin

            $display(
                "[FAIL] CNN_CYCLE_COUNT expected=447589 actual=%0d",
                cnn_cycle_data
            );

            fail_count = fail_count + 1;

        end


        if (
            frame_count_data
            !==
            32'd1
        ) begin

            $display(
                "[FAIL] FRAME_COUNT expected=1 actual=%0d",
                frame_count_data
            );

            fail_count = fail_count + 1;

        end


        if (
            error_code_data
            !==
            32'd0
        ) begin

            $display(
                "[FAIL] ERROR_CODE expected=0 actual=0x%08x",
                error_code_data
            );

            fail_count = fail_count + 1;

        end


        // ====================================================================
        // Read complete OUTPUT_MAP through AXI-Lite
        //
        // 48 words x 4 zones = 192 zones
        // ====================================================================

        $display("");
        $display(
            "Reading OUTPUT_MAP through AXI-Lite..."
        );

        for (
            word_idx = 0;
            word_idx < 48;
            word_idx = word_idx + 1
        ) begin

            axi_read32(
                ADDR_OUTPUT_BASE
                +
                word_idx * 4,
                rd_data
            );

            readback_output[
                word_idx * 4 + 0
            ] =
                rd_data[7:0];

            readback_output[
                word_idx * 4 + 1
            ] =
                rd_data[15:8];

            readback_output[
                word_idx * 4 + 2
            ] =
                rd_data[23:16];

            readback_output[
                word_idx * 4 + 3
            ] =
                rd_data[31:24];

        end


        // ====================================================================
        // Compare all 192 zones
        // ====================================================================

        for (
            zone_idx = 0;
            zone_idx < OUTPUTS;
            zone_idx = zone_idx + 1
        ) begin

            if (
                readback_output[zone_idx]
                ===
                golden_output[zone_idx]
            ) begin

                pass_count =
                    pass_count
                    +
                    1;

            end
            else begin

                fail_count =
                    fail_count
                    +
                    1;

                if (
                    fail_count
                    <=
                    30
                ) begin

                    $display(
                        "[FAIL] zone=%0d expected=%02x actual=%02x",
                        zone_idx,
                        golden_output[zone_idx],
                        readback_output[zone_idx]
                    );

                end

            end

        end


        // ====================================================================
        // Final summary
        // ====================================================================

        $display("");
        $display(
            "============================================================"
        );

        $display(
            "FULL AXI TOP RESULT"
        );

        $display(
            "============================================================"
        );

        $display(
            "PIXEL_COUNT     : %0d",
            pixel_count_data
        );

        $display(
            "CNN_CYCLES      : %0d",
            cnn_cycle_data
        );

        $display(
            "FRAME_COUNT     : %0d",
            frame_count_data
        );

        $display(
            "OUTPUT PASS     : %0d",
            pass_count
        );

        $display(
            "TOTAL FAIL      : %0d",
            fail_count
        );


        if (
            pixel_count_data == PIXELS
            &&
            cnn_cycle_data == 32'd447589
            &&
            frame_count_data == 32'd1
            &&
            status_data[0] == 1'b0
            &&
            status_data[1] == 1'b1
            &&
            status_data[2] == 1'b0
            &&
            error_code_data == 32'd0
            &&
            pass_count == OUTPUTS
            &&
            fail_count == 0
        ) begin

            $display("");
            $display(
                "RESULT: FULL AXI-LITE + AXIS + CNN BIT-EXACT PASS"
            );

        end
        else begin

            $display("");
            $display(
                "RESULT: FULL AXI TOP FAILED"
            );

        end

        $display(
            "============================================================"
        );

        $finish;

    end


    // ========================================================================
    // Watchdog
    // ========================================================================

    initial begin

        #15000000;

        $display(
            "[TIMEOUT] tb_adaptive_zone_cnn_top"
        );

        $finish;

    end

endmodule
