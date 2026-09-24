`timescale 1ns / 1ps

module tb_zone_accumulator;

    // ========================================================================
    // Test image
    // ========================================================================

    localparam integer IMAGE_W =
        47;

    localparam integer IMAGE_H =
        15;

    localparam integer NUM_ZONES =
        192;

    localparam integer TOTAL_PIXELS =
        IMAGE_W * IMAGE_H;

    // ========================================================================
    // Clock / Reset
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

    reg clear_start;

    wire clear_busy;
    wire clear_done;

    // ========================================================================
    // Pixel input
    // ========================================================================

    reg pixel_valid;

    reg [7:0]
        zone_id;

    reg [7:0]
        y_value;

    // ========================================================================
    // Read port
    // ========================================================================

    reg [7:0]
        stat_rd_addr;

    wire [31:0]
        stat_count;

    wire [39:0]
        stat_sum_y;

    wire [7:0]
        stat_max_y;

    wire [47:0]
        stat_sum_y2;

    // ========================================================================
    // DUT
    // ========================================================================

    zone_accumulator
    dut
    (
        .clk (
            clk
        ),

        .resetn (
            resetn
        ),

        .clear_start (
            clear_start
        ),

        .clear_busy (
            clear_busy
        ),

        .clear_done (
            clear_done
        ),

        .pixel_valid (
            pixel_valid
        ),

        .zone_id (
            zone_id
        ),

        .y_value (
            y_value
        ),

        .stat_rd_addr (
            stat_rd_addr
        ),

        .stat_count (
            stat_count
        ),

        .stat_sum_y (
            stat_sum_y
        ),

        .stat_max_y (
            stat_max_y
        ),

        .stat_sum_y2 (
            stat_sum_y2
        )
    );


    // ========================================================================
    // Golden memories
    // ========================================================================

    reg [31:0]
        golden_count [0:NUM_ZONES-1];

    reg [39:0]
        golden_sum_y [0:NUM_ZONES-1];

    reg [7:0]
        golden_max_y [0:NUM_ZONES-1];

    reg [47:0]
        golden_sum_y2 [0:NUM_ZONES-1];


    // ========================================================================
    // Variables
    // ========================================================================

    integer i;

    integer x;
    integer y;

    integer zx;
    integer zy;

    integer expected_zone_x;
    integer expected_zone_y;
    integer expected_zone_id;

    integer x_start;
    integer x_end;

    integer y_start;
    integer y_end;

    integer current_y;

    integer pass_count;
    integer fail_count;

    integer count_pass;
    integer sum_pass;
    integer max_pass;
    integer sum2_pass;

    integer pixel_count;


    // ========================================================================
    // Golden zone calculation
    // ========================================================================

    task calculate_zone;

        input integer px;
        input integer py;

        begin

            expected_zone_x =
                -1;

            expected_zone_y =
                -1;


            // ================================================================
            // X
            // ================================================================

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
                ) begin

                    expected_zone_x =
                        zx;

                end

            end


            // ================================================================
            // Y
            // ================================================================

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
                ) begin

                    expected_zone_y =
                        zy;

                end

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

        // ====================================================
        // Initial
        // ====================================================

        resetn =
            1'b0;

        clear_start =
            1'b0;

        pixel_valid =
            1'b0;

        zone_id =
            8'd0;

        y_value =
            8'd0;

        stat_rd_addr =
            8'd0;


        pass_count =
            0;

        fail_count =
            0;

        count_pass =
            0;

        sum_pass =
            0;

        max_pass =
            0;

        sum2_pass =
            0;

        pixel_count =
            0;


        // ====================================================
        // Clear Golden
        // ====================================================

        for (
            i = 0;
            i < NUM_ZONES;
            i = i + 1
        ) begin

            golden_count[i] =
                32'd0;

            golden_sum_y[i] =
                40'd0;

            golden_max_y[i] =
                8'd0;

            golden_sum_y2[i] =
                48'd0;

        end


        // ====================================================
        // Header
        // ====================================================

        $display("");
        $display(
            "============================================================"
        );

        $display(
            "ZONE ACCUMULATOR TEST"
        );

        $display(
            "============================================================"
        );

        $display(
            "Image       : %0d x %0d",
            IMAGE_W,
            IMAGE_H
        );

        $display(
            "Total pixel : %0d",
            TOTAL_PIXELS
        );

        $display(
            "Zones       : %0d",
            NUM_ZONES
        );

        $display(
            "Y pattern   : x + 3*y"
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
        // Clear accumulator
        // ====================================================

        $display(
            "Clearing 192 zone accumulators..."
        );

        @(negedge clk);

        clear_start =
            1'b1;

        @(negedge clk);

        clear_start =
            1'b0;


        // Wait until clear begins.

        wait (
            clear_busy === 1'b1
        );


        // Wait until complete.

        wait (
            clear_done === 1'b1
        );

        $display(
            "Accumulator clear complete."
        );


        // ====================================================
        // Give one idle cycle
        // ====================================================

        @(negedge clk);


        // ====================================================
        // Send complete 47x15 raster
        // ====================================================

        $display(
            "Sending raster pixels..."
        );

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

                // ------------------------------------------------------------
                // Calculate exact zone
                // ------------------------------------------------------------

                calculate_zone(
                    x,
                    y
                );


                // ------------------------------------------------------------
                // Pixel Y pattern
                // ------------------------------------------------------------

                current_y =
                    x
                    +
                    3 * y;


                // ------------------------------------------------------------
                // Build Golden
                // ------------------------------------------------------------

                golden_count[
                    expected_zone_id
                ] =
                    golden_count[
                        expected_zone_id
                    ]
                    +
                    1;


                golden_sum_y[
                    expected_zone_id
                ] =
                    golden_sum_y[
                        expected_zone_id
                    ]
                    +
                    current_y;


                if (
                    current_y
                    >
                    golden_max_y[
                        expected_zone_id
                    ]
                ) begin

                    golden_max_y[
                        expected_zone_id
                    ] =
                        current_y;

                end


                golden_sum_y2[
                    expected_zone_id
                ] =
                    golden_sum_y2[
                        expected_zone_id
                    ]
                    +
                    (
                        current_y
                        *
                        current_y
                    );


                // ------------------------------------------------------------
                // Drive DUT
                //
                // Drive before active clock edge.
                // ------------------------------------------------------------

                @(negedge clk);

                pixel_valid =
                    1'b1;

                zone_id =
                    expected_zone_id;

                y_value =
                    current_y;


                // DUT consumes at following posedge.

                @(posedge clk);

                pixel_count =
                    pixel_count + 1;

            end

        end


        // ====================================================
        // Stop input
        // ====================================================

        @(negedge clk);

        pixel_valid =
            1'b0;

        zone_id =
            8'd0;

        y_value =
            8'd0;


        repeat (2)
            @(posedge clk);


        $display(
            "Raster accumulation complete."
        );

        $display(
            "Pixels consumed = %0d",
            pixel_count
        );


        // ====================================================
        // Compare all 192 zones
        // ====================================================

        $display(
            "------------------------------------------------------------"
        );

        $display(
            "Comparing zone statistics..."
        );


        for (
            i = 0;
            i < NUM_ZONES;
            i = i + 1
        ) begin

            stat_rd_addr =
                i;

            #1;


            // ================================================================
            // COUNT
            // ================================================================

            if (
                stat_count
                ===
                golden_count[i]
            ) begin

                count_pass =
                    count_pass + 1;

            end
            else begin

                fail_count =
                    fail_count + 1;

                if (
                    fail_count <= 30
                ) begin

                    $display(
                        "[COUNT FAIL] "
                        "zone=%0d "
                        "expected=%0d "
                        "actual=%0d",
                        i,
                        golden_count[i],
                        stat_count
                    );

                end

            end


            // ================================================================
            // SUM Y
            // ================================================================

            if (
                stat_sum_y
                ===
                golden_sum_y[i]
            ) begin

                sum_pass =
                    sum_pass + 1;

            end
            else begin

                fail_count =
                    fail_count + 1;

                if (
                    fail_count <= 30
                ) begin

                    $display(
                        "[SUM FAIL] "
                        "zone=%0d "
                        "expected=%0d "
                        "actual=%0d",
                        i,
                        golden_sum_y[i],
                        stat_sum_y
                    );

                end

            end


            // ================================================================
            // MAX Y
            // ================================================================

            if (
                stat_max_y
                ===
                golden_max_y[i]
            ) begin

                max_pass =
                    max_pass + 1;

            end
            else begin

                fail_count =
                    fail_count + 1;

                if (
                    fail_count <= 30
                ) begin

                    $display(
                        "[MAX FAIL] "
                        "zone=%0d "
                        "expected=%0d "
                        "actual=%0d",
                        i,
                        golden_max_y[i],
                        stat_max_y
                    );

                end

            end


            // ================================================================
            // SUM Y^2
            // ================================================================

            if (
                stat_sum_y2
                ===
                golden_sum_y2[i]
            ) begin

                sum2_pass =
                    sum2_pass + 1;

            end
            else begin

                fail_count =
                    fail_count + 1;

                if (
                    fail_count <= 30
                ) begin

                    $display(
                        "[SUM2 FAIL] "
                        "zone=%0d "
                        "expected=%0d "
                        "actual=%0d",
                        i,
                        golden_sum_y2[i],
                        stat_sum_y2
                    );

                end

            end

        end


        // ====================================================
        // Overall pass count
        // ====================================================

        pass_count =
            count_pass
            +
            sum_pass
            +
            max_pass
            +
            sum2_pass;


        // ====================================================
        // Summary
        // ====================================================

        $display("");
        $display(
            "============================================================"
        );

        $display(
            "ZONE ACCUMULATOR RESULT"
        );

        $display(
            "============================================================"
        );

        $display(
            "COUNT : %0d / 192",
            count_pass
        );

        $display(
            "SUM   : %0d / 192",
            sum_pass
        );

        $display(
            "MAX   : %0d / 192",
            max_pass
        );

        $display(
            "SUM2  : %0d / 192",
            sum2_pass
        );

        $display(
            "------------------------------------------------------------"
        );

        $display(
            "TOTAL CHECKS : 768"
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
            count_pass == 192
            &&
            sum_pass == 192
            &&
            max_pass == 192
            &&
            sum2_pass == 192
            &&
            fail_count == 0
        ) begin

            $display("");
            $display(
                "RESULT: ZONE ACCUMULATOR BIT-EXACT PASS"
            );

        end
        else begin

            $display("");
            $display(
                "RESULT: ZONE ACCUMULATOR FAILED"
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

        #100000;

        $display(
            "[TIMEOUT] ZONE ACCUMULATOR"
        );

        $finish;

    end

endmodule