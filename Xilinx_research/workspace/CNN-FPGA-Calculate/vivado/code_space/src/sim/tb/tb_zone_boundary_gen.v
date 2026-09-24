`timescale 1ns / 1ps

module tb_zone_boundary_gen;

    // ========================================================================
    // Inputs
    // ========================================================================

    reg [15:0] image_width;
    reg [15:0] image_height;

    reg [4:0] zone_x;
    reg [2:0] zone_y;

    // ========================================================================
    // Outputs
    // ========================================================================

    wire [15:0] x_start;
    wire [15:0] x_end;

    wire [15:0] y_start;
    wire [15:0] y_end;

    // ========================================================================
    // DUT
    // ========================================================================

    zone_boundary_gen
    dut
    (
        .image_width (
            image_width
        ),

        .image_height (
            image_height
        ),

        .zone_x (
            zone_x
        ),

        .zone_y (
            zone_y
        ),

        .x_start (
            x_start
        ),

        .x_end (
            x_end
        ),

        .y_start (
            y_start
        ),

        .y_end (
            y_end
        )
    );

    // ========================================================================
    // Counters
    // ========================================================================

    integer pass_count;
    integer fail_count;

    integer zx;
    integer zy;

    integer expected_x_start;
    integer expected_x_end;

    integer expected_y_start;
    integer expected_y_end;

    integer previous_end;

    // ========================================================================
    // Test one zone
    // ========================================================================

    task check_zone;

        input integer width;
        input integer height;

        input integer test_zone_x;
        input integer test_zone_y;

        begin

            image_width =
                width;

            image_height =
                height;

            zone_x =
                test_zone_x;

            zone_y =
                test_zone_y;

            #1;

            // ------------------------------------------------
            // Exact software Golden
            // ------------------------------------------------

            expected_x_start =
                (
                    test_zone_x
                    *
                    width
                )
                /
                24;

            expected_x_end =
                (
                    (
                        test_zone_x
                        +
                        1
                    )
                    *
                    width
                )
                /
                24;

            expected_y_start =
                (
                    test_zone_y
                    *
                    height
                )
                /
                8;

            expected_y_end =
                (
                    (
                        test_zone_y
                        +
                        1
                    )
                    *
                    height
                )
                /
                8;

            // ------------------------------------------------
            // Compare
            // ------------------------------------------------

            if (
                x_start
                ===
                expected_x_start[15:0]
                &&
                x_end
                ===
                expected_x_end[15:0]
                &&
                y_start
                ===
                expected_y_start[15:0]
                &&
                y_end
                ===
                expected_y_end[15:0]
            ) begin

                pass_count =
                    pass_count + 1;

            end
            else begin

                fail_count =
                    fail_count + 1;

                if (
                    fail_count <= 20
                ) begin

                    $display(
                        "[FAIL] "
                        "%0dx%0d "
                        "zone=(%0d,%0d) "
                        "X expected=[%0d,%0d) actual=[%0d,%0d) "
                        "Y expected=[%0d,%0d) actual=[%0d,%0d)",
                        width,
                        height,
                        test_zone_x,
                        test_zone_y,

                        expected_x_start,
                        expected_x_end,
                        x_start,
                        x_end,

                        expected_y_start,
                        expected_y_end,
                        y_start,
                        y_end
                    );

                end

            end

        end

    endtask


    // ========================================================================
    // Test entire 24x8 grid
    // ========================================================================

    task check_full_grid;

        input integer width;
        input integer height;

        begin

            $display(
                "------------------------------------------------------------"
            );

            $display(
                "Testing %0d x %0d",
                width,
                height
            );

            // ------------------------------------------------
            // Check every zone.
            // ------------------------------------------------

            for (
                zy = 0;
                zy < 8;
                zy = zy + 1
            ) begin

                for (
                    zx = 0;
                    zx < 24;
                    zx = zx + 1
                ) begin

                    check_zone(
                        width,
                        height,
                        zx,
                        zy
                    );

                end

            end


            // =================================================
            // X continuity
            //
            // For every column:
            //
            // previous x_end == next x_start
            // =================================================

            previous_end = 0;

            for (
                zx = 0;
                zx < 24;
                zx = zx + 1
            ) begin

                image_width =
                    width;

                image_height =
                    height;

                zone_x =
                    zx;

                zone_y =
                    0;

                #1;

                if (
                    x_start
                    !==
                    previous_end[15:0]
                ) begin

                    fail_count =
                        fail_count + 1;

                    $display(
                        "[FAIL X CONTINUITY] "
                        "W=%0d zone=%0d "
                        "start=%0d previous_end=%0d",
                        width,
                        zx,
                        x_start,
                        previous_end
                    );

                end

                previous_end =
                    x_end;

            end

            if (
                previous_end
                !=
                width
            ) begin

                fail_count =
                    fail_count + 1;

                $display(
                    "[FAIL X FINAL] "
                    "W=%0d final_end=%0d",
                    width,
                    previous_end
                );

            end


            // =================================================
            // Y continuity
            // =================================================

            previous_end = 0;

            for (
                zy = 0;
                zy < 8;
                zy = zy + 1
            ) begin

                image_width =
                    width;

                image_height =
                    height;

                zone_x =
                    0;

                zone_y =
                    zy;

                #1;

                if (
                    y_start
                    !==
                    previous_end[15:0]
                ) begin

                    fail_count =
                        fail_count + 1;

                    $display(
                        "[FAIL Y CONTINUITY] "
                        "H=%0d zone=%0d "
                        "start=%0d previous_end=%0d",
                        height,
                        zy,
                        y_start,
                        previous_end
                    );

                end

                previous_end =
                    y_end;

            end

            if (
                previous_end
                !=
                height
            ) begin

                fail_count =
                    fail_count + 1;

                $display(
                    "[FAIL Y FINAL] "
                    "H=%0d final_end=%0d",
                    height,
                    previous_end
                );

            end


            $display(
                "Completed %0d x %0d",
                width,
                height
            );

        end

    endtask


    // ========================================================================
    // Main
    // ========================================================================

    initial begin

        image_width  = 0;
        image_height = 0;

        zone_x = 0;
        zone_y = 0;

        pass_count = 0;
        fail_count = 0;

        $display(
            "============================================================"
        );

        $display(
            "ADAPTIVE ZONE BOUNDARY TEST"
        );

        $display(
            "============================================================"
        );

        // ====================================================
        // Exact division cases
        // ====================================================

        check_full_grid(
            1920,
            720
        );

        check_full_grid(
            1920,
            1080
        );

        check_full_grid(
            1280,
            720
        );

        // ====================================================
        // Non-divisible cases
        //
        // These are particularly important.
        // ====================================================

        check_full_grid(
            1919,
            1079
        );

        check_full_grid(
            1281,
            721
        );

        check_full_grid(
            1366,
            768
        );

        // ====================================================
        // Small artificial resolution
        //
        // Useful for later waveform debugging.
        //
        // Must still be >= 24x8 so every zone gets >=1 pixel.
        // ====================================================

        check_full_grid(
            47,
            15
        );

        // ====================================================
        // Summary
        // ====================================================

        $display("");
        $display(
            "============================================================"
        );

        $display(
            "ZONE BOUNDARY RESULT"
        );

        $display(
            "============================================================"
        );

        $display(
            "ZONE CHECK PASS : %0d",
            pass_count
        );

        $display(
            "FAIL            : %0d",
            fail_count
        );

        if (
            fail_count == 0
        ) begin

            $display("");
            $display(
                "RESULT: ALL ADAPTIVE BOUNDARIES PASS"
            );

        end
        else begin

            $display("");
            $display(
                "RESULT: BOUNDARY TEST FAILED"
            );

        end

        $display(
            "============================================================"
        );

        $finish;

    end

endmodule