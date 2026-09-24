`timescale 1ns / 1ps

module tb_zone_mapper;

    // ========================================================================
    // Test resolution
    // ========================================================================

    localparam integer IMAGE_W = 47;
    localparam integer IMAGE_H = 15;

    localparam integer TOTAL_PIXELS =
        IMAGE_W * IMAGE_H;

    // ========================================================================
    // Clock / Reset
    // ========================================================================

    reg clk;
    reg resetn;

    initial begin

        clk = 1'b0;

        forever #5 clk = ~clk;

    end

    // ========================================================================
    // Inputs
    // ========================================================================

    reg [15:0] image_width;
    reg [15:0] image_height;

    reg frame_start;
    reg pixel_valid;

    reg [15:0] pixel_x;
    reg [15:0] pixel_y;

    // ========================================================================
    // Outputs
    // ========================================================================

    wire zone_valid;

    wire [4:0] zone_x;
    wire [2:0] zone_y;

    wire [7:0] zone_id;

    // ========================================================================
    // DUT
    // ========================================================================

    zone_mapper
    dut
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
            frame_start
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

        .zone_valid (
            zone_valid
        ),

        .zone_x (
            zone_x
        ),

        .zone_y (
            zone_y
        ),

        .zone_id (
            zone_id
        )
    );

    // ========================================================================
    // Golden calculation
    //
    // Instead of using:
    //
    // zone_x = pixel_x * 24 / W
    //
    // we search exact frozen boundaries.
    //
    // This avoids ambiguity on non-divisible dimensions.
    // ========================================================================

    integer expected_zone_x;
    integer expected_zone_y;
    integer expected_zone_id;

    integer zx;
    integer zy;

    integer x_start;
    integer x_end;

    integer y_start;
    integer y_end;

    integer x;
    integer y;

    integer pass_count;
    integer fail_count;

    integer pixel_count;

    integer zone_hit_count [0:191];

    // ========================================================================
    // Calculate exact Golden zone
    // ========================================================================

    task calculate_golden;

        input integer px;
        input integer py;

        begin

            expected_zone_x = -1;
            expected_zone_y = -1;

            // ------------------------------------------------
            // X
            // ------------------------------------------------

            for (
                zx = 0;
                zx < 24;
                zx = zx + 1
            ) begin

                x_start =
                    (
                        zx
                        *
                        IMAGE_W
                    )
                    /
                    24;

                x_end =
                    (
                        (
                            zx + 1
                        )
                        *
                        IMAGE_W
                    )
                    /
                    24;

                if (
                    px >= x_start
                    &&
                    px < x_end
                )
                    expected_zone_x = zx;

            end

            // ------------------------------------------------
            // Y
            // ------------------------------------------------

            for (
                zy = 0;
                zy < 8;
                zy = zy + 1
            ) begin

                y_start =
                    (
                        zy
                        *
                        IMAGE_H
                    )
                    /
                    8;

                y_end =
                    (
                        (
                            zy + 1
                        )
                        *
                        IMAGE_H
                    )
                    /
                    8;

                if (
                    py >= y_start
                    &&
                    py < y_end
                )
                    expected_zone_y = zy;

            end

            expected_zone_id =
                expected_zone_y
                *
                24
                +
                expected_zone_x;

        end

    endtask


    // ========================================================================
    // Main
    // ========================================================================

    initial begin

        image_width =
            IMAGE_W;

        image_height =
            IMAGE_H;

        frame_start =
            1'b0;

        pixel_valid =
            1'b0;

        pixel_x =
            16'd0;

        pixel_y =
            16'd0;

        resetn =
            1'b0;

        pass_count =
            0;

        fail_count =
            0;

        pixel_count =
            0;

        for (
            zx = 0;
            zx < 192;
            zx = zx + 1
        ) begin

            zone_hit_count[zx] = 0;

        end

        $display(
            "============================================================"
        );

        $display(
            "ZONE MAPPER FULL RASTER TEST"
        );

        $display(
            "Resolution: %0d x %0d",
            IMAGE_W,
            IMAGE_H
        );

        $display(
            "Total pixels: %0d",
            TOTAL_PIXELS
        );

        $display(
            "============================================================"
        );

        // ====================================================
        // Reset
        // ====================================================

        repeat (5)
            @(posedge clk);

        resetn =
            1'b1;

        repeat (2)
            @(posedge clk);

        // ====================================================
        // Frame start
        // ====================================================

        @(negedge clk);

        frame_start =
            1'b1;

        @(negedge clk);

        frame_start =
            1'b0;


        // ====================================================
        // Full raster
        // ====================================================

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

                // --------------------------------------------
                // Drive before active clock edge
                // --------------------------------------------

                @(negedge clk);

                pixel_x =
                    x;

                pixel_y =
                    y;

                pixel_valid =
                    1'b1;

                // --------------------------------------------
                // RTL consumes pixel at next posedge.
                // --------------------------------------------

                @(posedge clk);

                #1;

                calculate_golden(
                    x,
                    y
                );

                pixel_count =
                    pixel_count + 1;

                // --------------------------------------------
                // zone_valid
                // --------------------------------------------

                if (
                    zone_valid !== 1'b1
                ) begin

                    fail_count =
                        fail_count + 1;

                    if (
                        fail_count <= 20
                    )
                        $display(
                            "[FAIL VALID] pixel=(%0d,%0d)",
                            x,
                            y
                        );

                end
                else if (
                    zone_x
                    !==
                    expected_zone_x[4:0]
                    ||
                    zone_y
                    !==
                    expected_zone_y[2:0]
                    ||
                    zone_id
                    !==
                    expected_zone_id[7:0]
                ) begin

                    fail_count =
                        fail_count + 1;

                    if (
                        fail_count <= 30
                    ) begin

                        $display(
                            "[FAIL] "
                            "pixel=(%0d,%0d) "
                            "expected=(zx=%0d zy=%0d id=%0d) "
                            "actual=(zx=%0d zy=%0d id=%0d)",
                            x,
                            y,

                            expected_zone_x,
                            expected_zone_y,
                            expected_zone_id,

                            zone_x,
                            zone_y,
                            zone_id
                        );

                    end

                end
                else begin

                    pass_count =
                        pass_count + 1;

                    zone_hit_count[
                        expected_zone_id
                    ] =
                        zone_hit_count[
                            expected_zone_id
                        ]
                        +
                        1;

                end

            end

        end

        // ====================================================
        // Stop pixel valid
        // ====================================================

        @(negedge clk);

        pixel_valid =
            1'b0;

        // ====================================================
        // Check every zone received at least one pixel.
        //
        // 47x15 >= 24x8, therefore every zone should contain
        // at least one pixel.
        // ====================================================

        for (
            zx = 0;
            zx < 192;
            zx = zx + 1
        ) begin

            if (
                zone_hit_count[zx]
                <=
                0
            ) begin

                fail_count =
                    fail_count + 1;

                $display(
                    "[FAIL EMPTY ZONE] zone=%0d",
                    zx
                );

            end

        end

        // ====================================================
        // Summary
        // ====================================================

        $display("");
        $display(
            "============================================================"
        );

        $display(
            "ZONE MAPPER RESULT"
        );

        $display(
            "============================================================"
        );

        $display(
            "TOTAL PIXELS : %0d",
            TOTAL_PIXELS
        );

        $display(
            "CHECKED      : %0d",
            pixel_count
        );

        $display(
            "PASS         : %0d",
            pass_count
        );

        $display(
            "FAIL         : %0d",
            fail_count
        );

        if (
            fail_count == 0
            &&
            pass_count == TOTAL_PIXELS
        ) begin

            $display("");
            $display(
                "RESULT: FULL RASTER ZONE MAPPING PASS"
            );

        end
        else begin

            $display("");
            $display(
                "RESULT: ZONE MAPPING FAILED"
            );

        end

        $display(
            "============================================================"
        );

        $finish;

    end

endmodule