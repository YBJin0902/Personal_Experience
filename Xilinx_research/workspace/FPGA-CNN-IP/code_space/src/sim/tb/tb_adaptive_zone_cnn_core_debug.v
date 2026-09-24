`timescale 1ns / 1ps

module tb_adaptive_zone_cnn_core;

    localparam integer IMAGE_W =
        47;

    localparam integer IMAGE_H =
        15;

    localparam integer PIXELS =
        IMAGE_W * IMAGE_H;

    localparam integer OUTPUTS =
        192;


    // ========================================================================
    // Clock / reset
    // ========================================================================

    reg clk;
    reg resetn;

    initial begin

        clk =
            1'b0;

        forever #5
            clk = ~clk;

    end


    // ========================================================================
    // DUT control
    // ========================================================================

    reg start;

    wire busy;
    wire done;
    wire error;

    wire ready_for_pixels;


    // ========================================================================
    // Pixel input
    // ========================================================================

    reg pixel_valid;

    reg [15:0]
        pixel_x;

    reg [15:0]
        pixel_y;

    reg [7:0]
        pixel_r;

    reg [7:0]
        pixel_g;

    reg [7:0]
        pixel_b;

    reg frame_end;


    // ========================================================================
    // Final CNN output
    // ========================================================================

    wire output_wr_en;

    wire [7:0]
        output_wr_addr;

    wire [7:0]
        output_wr_data;

    wire [31:0]
        total_cycle_count;

    wire [31:0]
        cnn_cycle_count;


    // ========================================================================
    // Test memories
    // ========================================================================

    reg [23:0]
        rgb_mem [0:PIXELS-1];

    reg [7:0]
        golden_output [0:OUTPUTS-1];

    reg [7:0]
        captured_output [0:OUTPUTS-1];


    // ========================================================================
    // DEBUG: preprocessing -> CNN input verification
    // ========================================================================

    localparam integer FEATURES =
        576;

    reg [7:0]
        golden_pre_feature [0:FEATURES-1];

    reg [7:0]
        captured_pre_feature [0:FEATURES-1];

    integer pre_write_count;
    integer pre_capture_pass;
    integer pre_capture_fail;
    integer cnn_ram_pass;
    integer cnn_ram_fail;


    // ========================================================================
    // DUT
    // ========================================================================

    adaptive_zone_cnn_core
    dut
    (
        .clk (
            clk
        ),

        .resetn (
            resetn
        ),

        .start (
            start
        ),

        .image_width (
            IMAGE_W
        ),

        .image_height (
            IMAGE_H
        ),

        .busy (
            busy
        ),

        .done (
            done
        ),

        .error (
            error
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

        .ready_for_pixels (
            ready_for_pixels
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

        .total_cycle_count (
            total_cycle_count
        ),

        .cnn_cycle_count (
            cnn_cycle_count
        )
    );


    // ========================================================================
    // Counters
    // ========================================================================

    integer i;

    integer x;
    integer y;

    integer pixel_index;

    integer output_write_count;

    integer pass_count;
    integer fail_count;


    // ========================================================================
    // Capture CNN output
    // ========================================================================

    always @(posedge clk) begin

        if (
            resetn
            &&
            output_wr_en
        ) begin

            if (
                output_wr_addr
                <
                OUTPUTS
            ) begin

                captured_output[
                    output_wr_addr
                ] <=
                    output_wr_data;

                output_write_count <=
                    output_write_count
                    +
                    1;

            end
            else begin

                fail_count <=
                    fail_count
                    +
                    1;

                $display(
                    "[FAIL] Invalid CNN output address: %0d",
                    output_wr_addr
                );

            end

        end

    end


    // ========================================================================
    // DEBUG: Capture preprocessing feature writes inside adaptive_zone_cnn_core
    // ========================================================================

    always @(posedge clk) begin

        if (
            resetn
            &&
            dut.pre_feature_wr_en
        ) begin

            if (
                dut.pre_feature_wr_addr
                <
                FEATURES
            ) begin

                captured_pre_feature[
                    dut.pre_feature_wr_addr
                ] <=
                    dut.pre_feature_wr_data;

                pre_write_count <=
                    pre_write_count
                    +
                    1;

            end

        end

    end


    // ========================================================================
    // DEBUG: At preprocessing completion, verify:
    //
    //   1. preprocessing output writes == fpga_feature_int8.mem
    //   2. cnn_controller Feature RAM A actually contains all 576 values
    //
    // This runs BEFORE cnn_start reaches the CNN controller.
    // ========================================================================

    initial begin

        pre_capture_pass =
            0;

        pre_capture_fail =
            0;

        cnn_ram_pass =
            0;

        cnn_ram_fail =
            0;

        wait (
            resetn ===
            1'b1
        );

        wait (
            dut.pre_done ===
            1'b1
        );

        #1;

        $display("");
        $display(
            "============================================================"
        );

        $display(
            "DEBUG: PREPROCESSING -> CNN INPUT"
        );

        $display(
            "============================================================"
        );

        $display(
            "Preprocessing writes = %0d",
            pre_write_count
        );

        for (
            i = 0;
            i < FEATURES;
            i = i + 1
        ) begin

            if (
                captured_pre_feature[i]
                ===
                golden_pre_feature[i]
            ) begin

                pre_capture_pass =
                    pre_capture_pass
                    +
                    1;

            end
            else begin

                pre_capture_fail =
                    pre_capture_fail
                    +
                    1;

                if (
                    pre_capture_fail
                    <=
                    10
                ) begin

                    $display(
                        "[PRE OUT FAIL] addr=%0d expected=%02x actual=%02x",
                        i,
                        golden_pre_feature[i],
                        captured_pre_feature[i]
                    );

                end

            end


            if (
                dut.u_cnn_controller.u_feature_ram_a.memory[i]
                ===
                golden_pre_feature[i]
            ) begin

                cnn_ram_pass =
                    cnn_ram_pass
                    +
                    1;

            end
            else begin

                cnn_ram_fail =
                    cnn_ram_fail
                    +
                    1;

                if (
                    cnn_ram_fail
                    <=
                    10
                ) begin

                    $display(
                        "[CNN RAM FAIL] addr=%0d expected=%02x actual=%02x",
                        i,
                        golden_pre_feature[i],
                        dut.u_cnn_controller.u_feature_ram_a.memory[i]
                    );

                end

            end

        end

        $display(
            "PRE OUTPUT : PASS=%0d FAIL=%0d",
            pre_capture_pass,
            pre_capture_fail
        );

        $display(
            "CNN RAM A  : PASS=%0d FAIL=%0d",
            cnn_ram_pass,
            cnn_ram_fail
        );

        $display(
            "============================================================"
        );
        $display("");

    end


    // ========================================================================
    // Main
    // ========================================================================

    initial begin

        resetn =
            1'b0;

        start =
            1'b0;

        pixel_valid =
            1'b0;

        pixel_x =
            16'd0;

        pixel_y =
            16'd0;

        pixel_r =
            8'd0;

        pixel_g =
            8'd0;

        pixel_b =
            8'd0;

        frame_end =
            1'b0;

        pixel_index =
            0;

        output_write_count =
            0;

        pre_write_count =
            0;

        pass_count =
            0;

        fail_count =
            0;


        for (
            i = 0;
            i < OUTPUTS;
            i = i + 1
        ) begin

            captured_output[i] =
                8'd0;

        end


        for (
            i = 0;
            i < FEATURES;
            i = i + 1
        ) begin

            captured_pre_feature[i] =
                8'd0;

        end


        // ====================================================================
        // Load vectors
        // ====================================================================

        $readmemh(
            "rgb888.mem",
            rgb_mem
        );

        $readmemh(
            "final_output_u8.mem",
            golden_output
        );


        $readmemh(
            "fpga_feature_int8.mem",
            golden_pre_feature
        );


        $display(
            "============================================================"
        );

        $display(
            "ADAPTIVE ZONE CNN FULL CORE TEST"
        );

        $display(
            "============================================================"
        );

        $display(
            "Input image : 47 x 15"
        );

        $display(
            "Pixels      : 705"
        );

        $display(
            "CNN output  : 192"
        );

        $display(
            "============================================================"
        );


        // ====================================================================
        // Reset
        // ====================================================================

        repeat (5)
            @(posedge clk);

        resetn =
            1'b1;

        repeat (2)
            @(posedge clk);


        // ====================================================================
        // Start
        // ====================================================================

        @(negedge clk);

        start =
            1'b1;

        @(negedge clk);

        start =
            1'b0;


        // ====================================================================
        // Wait preprocessing ready
        // ====================================================================

        wait (
            ready_for_pixels
            ===
            1'b1
        );


        $display(
            "Core ready for RGB frame."
        );


        // ====================================================================
        // Send frame
        // ====================================================================

        pixel_index =
            0;

        for (
            y = 0;
            y < IMAGE_H;
            y = y + 1
        ) begin

            for (
                x = 0;
                x < IMAGE_W;
                x = x + 1
            ) begin

                @(negedge clk);

                pixel_x =
                    x;

                pixel_y =
                    y;

                pixel_r =
                    rgb_mem[
                        pixel_index
                    ][23:16];

                pixel_g =
                    rgb_mem[
                        pixel_index
                    ][15:8];

                pixel_b =
                    rgb_mem[
                        pixel_index
                    ][7:0];

                pixel_valid =
                    1'b1;

                frame_end =
                    1'b0;

                @(posedge clk);

                pixel_index =
                    pixel_index
                    +
                    1;

            end

        end


        // ====================================================================
        // Stop pixels
        // ====================================================================

        @(negedge clk);

        pixel_valid =
            1'b0;


        // ====================================================================
        // End frame
        // ====================================================================

        frame_end =
            1'b1;

        @(negedge clk);

        frame_end =
            1'b0;


        // ====================================================================
        // Wait complete preprocessing + CNN
        // ====================================================================

        wait (
            done ===
            1'b1
        );

        #1;


        $display(
            "Core DONE."
        );

        $display(
            "Total cycles     = %0d",
            total_cycle_count
        );

        $display(
            "CNN cycles       = %0d",
            cnn_cycle_count
        );

        $display(
            "CNN output writes= %0d",
            output_write_count
        );


        // ====================================================================
        // Error
        // ====================================================================

        if (
            error !==
            1'b0
        ) begin

            fail_count =
                fail_count
                +
                1;

            $display(
                "[FAIL] core error asserted"
            );

        end


        // ====================================================================
        // Compare
        // ====================================================================

        for (
            i = 0;
            i < OUTPUTS;
            i = i + 1
        ) begin

            if (
                captured_output[i]
                ===
                golden_output[i]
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
                        "[FAIL] output=%0d expected=%02x actual=%02x",
                        i,
                        golden_output[i],
                        captured_output[i]
                    );

                end

            end

        end


        // ====================================================================
        // Result
        // ====================================================================

        $display("");
        $display(
            "============================================================"
        );

        $display(
            "FULL CORE RESULT"
        );

        $display(
            "============================================================"
        );

        $display(
            "PIXELS SENT   : %0d",
            pixel_index
        );

        $display(
            "OUTPUT WRITES : %0d",
            output_write_count
        );

        $display(
            "PASS          : %0d",
            pass_count
        );

        $display(
            "FAIL          : %0d",
            fail_count
        );

        $display(
            "TOTAL CYCLES  : %0d",
            total_cycle_count
        );

        $display(
            "CNN CYCLES    : %0d",
            cnn_cycle_count
        );


        if (
            pixel_index == PIXELS
            &&
            output_write_count == OUTPUTS
            &&
            pass_count == OUTPUTS
            &&
            fail_count == 0
        ) begin

            $display("");
            $display(
                "RESULT: FULL RGB -> CNN -> BACKLIGHT BIT-EXACT PASS"
            );

        end
        else begin

            $display("");
            $display(
                "RESULT: FULL CORE FAILED"
            );

        end

        $display(
            "============================================================"
        );

        $finish;

    end


    // ========================================================================
    // Watchdog
    //
    // CNN ≈ 447k cycles
    // preprocessing ≈ 34k cycles
    //
    // Total < 500k cycles.
    // At 10 ns:
    //
    // ≈ 5 ms simulation time.
    // ========================================================================

    initial begin

        #10000000;

        $display(
            "[TIMEOUT] full adaptive zone CNN core"
        );

        $finish;

    end

endmodule