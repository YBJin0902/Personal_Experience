`timescale 1ns / 1ps

module tb_preprocessing_pipeline;

    localparam integer IMAGE_W =
        47;

    localparam integer IMAGE_H =
        15;

    localparam integer PIXELS =
        IMAGE_W * IMAGE_H;

    localparam integer FEATURES =
        576;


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
    wire ready_for_pixels;
    wire done;
    wire error;


    // ========================================================================
    // Pixel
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
    // Feature
    // ========================================================================

    wire
        feature_wr_en;

    wire [9:0]
        feature_wr_addr;

    wire signed [7:0]
        feature_wr_data;


    // ========================================================================
    // Memories
    // ========================================================================

    reg [23:0]
        rgb_mem [0:PIXELS-1];

    reg [7:0]
        golden_feature [0:FEATURES-1];

    reg [7:0]
        captured_feature [0:FEATURES-1];


    // ========================================================================
    // DUT
    // ========================================================================

    preprocessing_pipeline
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

        .ready_for_pixels (
            ready_for_pixels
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
    // Variables
    // ========================================================================

    integer i;

    integer x;
    integer y;

    integer pixel_index;

    integer write_count;

    integer pass_count;
    integer fail_count;

    integer cycle_count;


    // ========================================================================
    // Capture feature writes
    // ========================================================================

    always @(posedge clk) begin

        if (
            resetn
            &&
            feature_wr_en
        ) begin

            if (
                feature_wr_addr
                <
                FEATURES
            ) begin

                captured_feature[
                    feature_wr_addr
                ] <=
                    feature_wr_data;

                write_count <=
                    write_count + 1;

            end
            else begin

                fail_count <=
                    fail_count + 1;

                $display(
                    "[FAIL] Feature address out of range: %0d",
                    feature_wr_addr
                );

            end

        end

    end


    // ========================================================================
    // Cycle counter
    // ========================================================================

    always @(posedge clk) begin

        if (!resetn) begin

            cycle_count <=
                0;

        end
        else if (busy) begin

            cycle_count <=
                cycle_count + 1;

        end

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

        write_count =
            0;

        pass_count =
            0;

        fail_count =
            0;

        cycle_count =
            0;


        for (
            i = 0;
            i < FEATURES;
            i = i + 1
        ) begin

            captured_feature[i] =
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
            "fpga_feature_int8.mem",
            golden_feature
        );


        $display(
            "============================================================"
        );

        $display(
            "PREPROCESSING END-TO-END TEST"
        );

        $display(
            "============================================================"
        );

        $display(
            "Image    : 47 x 15"
        );

        $display(
            "Pixels   : 705"
        );

        $display(
            "Features : 576"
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
        // Start preprocessing
        // ====================================================================

        @(negedge clk);

        start =
            1'b1;

        @(negedge clk);

        start =
            1'b0;


        // Wait until accumulator clear + mapper init complete.

        wait (
            ready_for_pixels
            ===
            1'b1
        );


        $display(
            "Pipeline ready for RGB pixels."
        );


        // ====================================================================
        // Send raster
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


                // ------------------------------------------------------------
                // Last pixel
                //
                // Do NOT assert frame_end simultaneously with last pixel.
                //
                // Present final pixel first.
                // ------------------------------------------------------------

                @(posedge clk);

                pixel_index =
                    pixel_index + 1;

            end

        end


        // ====================================================================
        // Stop pixel stream
        // ====================================================================

        @(negedge clk);

        pixel_valid =
            1'b0;


        // ====================================================================
        // Frame end
        //
        // Signal after final pixel has already been accepted.
        // ====================================================================

        frame_end =
            1'b1;

        @(negedge clk);

        frame_end =
            1'b0;


        // ====================================================================
        // Wait for feature generation
        // ====================================================================

        wait (
            done === 1'b1
        );

        #1;


        $display(
            "Pipeline DONE."
        );

        $display(
            "Cycles        : %0d",
            cycle_count
        );

        $display(
            "Feature writes: %0d",
            write_count
        );


        // ====================================================================
        // Error
        // ====================================================================

        if (
            error !== 1'b0
        ) begin

            fail_count =
                fail_count + 1;

            $display(
                "[FAIL] pipeline error asserted"
            );

        end


        // ====================================================================
        // Compare all 576 features
        // ====================================================================

        for (
            i = 0;
            i < FEATURES;
            i = i + 1
        ) begin

            if (
                captured_feature[i]
                ===
                golden_feature[i]
            ) begin

                pass_count =
                    pass_count + 1;

            end
            else begin

                fail_count =
                    fail_count + 1;

                if (
                    fail_count <= 30
                ) begin

                    $display(
                        "[FAIL] addr=%0d "
                        "expected=%02x "
                        "actual=%02x",
                        i,
                        golden_feature[i],
                        captured_feature[i]
                    );

                end

            end

        end


        // ====================================================================
        // Summary
        // ====================================================================

        $display("");
        $display(
            "============================================================"
        );

        $display(
            "PREPROCESSING E2E RESULT"
        );

        $display(
            "============================================================"
        );

        $display(
            "PIXELS SENT    : %0d",
            pixel_index
        );

        $display(
            "FEATURE WRITES : %0d",
            write_count
        );

        $display(
            "PASS           : %0d",
            pass_count
        );

        $display(
            "FAIL           : %0d",
            fail_count
        );

        $display(
            "CYCLES         : %0d",
            cycle_count
        );


        if (
            pixel_index == PIXELS
            &&
            write_count == FEATURES
            &&
            pass_count == FEATURES
            &&
            fail_count == 0
        ) begin

            $display("");
            $display(
                "RESULT: PREPROCESSING END-TO-END BIT-EXACT PASS"
            );

        end
        else begin

            $display("");
            $display(
                "RESULT: PREPROCESSING END-TO-END FAILED"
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

        #5000000;

        $display(
            "[TIMEOUT] preprocessing pipeline"
        );

        $finish;

    end

endmodule