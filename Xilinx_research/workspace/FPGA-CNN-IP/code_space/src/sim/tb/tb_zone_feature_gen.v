`timescale 1ns / 1ps

module tb_zone_feature_gen;

    localparam integer NUM_ZONES =
        192;

    localparam integer FEATURE_SIZE =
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
    // Control
    // ========================================================================

    reg start;

    wire busy;
    wire done;
    wire error;


    // ========================================================================
    // Statistics
    // ========================================================================

    wire [7:0]
        stat_rd_addr;

    reg [31:0]
        stat_count;

    reg [39:0]
        stat_sum_y;

    reg [7:0]
        stat_max_y;

    reg [47:0]
        stat_sum_y2;


    // ========================================================================
    // Feature output
    // ========================================================================

    wire
        feature_wr_en;

    wire [9:0]
        feature_wr_addr;

    wire signed [7:0]
        feature_wr_data;


    // ========================================================================
    // Golden memories
    // ========================================================================

    reg [31:0]
        count_mem [0:NUM_ZONES-1];

    reg [39:0]
        sum_mem [0:NUM_ZONES-1];

    reg [7:0]
        max_mem [0:NUM_ZONES-1];

    reg [47:0]
        sum2_mem [0:NUM_ZONES-1];

    reg [7:0]
        golden_feature [0:FEATURE_SIZE-1];

    reg [7:0]
        captured_feature [0:FEATURE_SIZE-1];


    // ========================================================================
    // Combinational accumulator read model
    // ========================================================================

    always @(*) begin

        if (
            stat_rd_addr
            <
            NUM_ZONES
        ) begin

            stat_count =
                count_mem[
                    stat_rd_addr
                ];

            stat_sum_y =
                sum_mem[
                    stat_rd_addr
                ];

            stat_max_y =
                max_mem[
                    stat_rd_addr
                ];

            stat_sum_y2 =
                sum2_mem[
                    stat_rd_addr
                ];

        end
        else begin

            stat_count =
                32'd0;

            stat_sum_y =
                40'd0;

            stat_max_y =
                8'd0;

            stat_sum_y2 =
                48'd0;

        end

    end


    // ========================================================================
    // DUT
    // ========================================================================

    zone_feature_gen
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

        .busy (
            busy
        ),

        .done (
            done
        ),

        .error (
            error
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
    // Counters
    // ========================================================================

    integer i;

    integer write_count;

    integer pass_count;
    integer fail_count;

    integer cycle_count;


    // ========================================================================
    // Capture output writes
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
                FEATURE_SIZE
            ) begin

                captured_feature[
                    feature_wr_addr
                ] <=
                    feature_wr_data;

                write_count <=
                    write_count
                    +
                    1;

            end
            else begin

                $display(
                    "[FAIL] Invalid feature address %0d",
                    feature_wr_addr
                );

                fail_count <=
                    fail_count
                    +
                    1;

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
                cycle_count
                +
                1;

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
            i < FEATURE_SIZE;
            i = i + 1
        ) begin

            captured_feature[i] =
                8'd0;

        end


        // ====================================================================
        // Load real-image FPGA Golden vectors
        // ====================================================================

        $readmemh(
            "zone_count.mem",
            count_mem
        );

        $readmemh(
            "zone_sum_y.mem",
            sum_mem
        );

        $readmemh(
            "zone_max_y.mem",
            max_mem
        );

        $readmemh(
            "zone_sum_y2.mem",
            sum2_mem
        );

        $readmemh(
            "fpga_feature_int8.mem",
            golden_feature
        );


        $display(
            "============================================================"
        );

        $display(
            "ZONE FEATURE GENERATOR TEST"
        );

        $display(
            "============================================================"
        );

        $display(
            "Zones    : 192"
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
        // Start
        // ====================================================================

        @(negedge clk);

        start =
            1'b1;

        @(negedge clk);

        start =
            1'b0;


        // ====================================================================
        // Wait
        // ====================================================================

        wait (
            done === 1'b1
        );

        #1;


        $display(
            "Feature generator DONE"
        );

        $display(
            "Cycle count   = %0d",
            cycle_count
        );

        $display(
            "Output writes = %0d",
            write_count
        );


        // ====================================================================
        // Error state
        // ====================================================================

        if (
            error !== 1'b0
        ) begin

            $display(
                "[FAIL] feature generator ERROR asserted"
            );

            fail_count =
                fail_count
                +
                1;

        end


        // ====================================================================
        // Compare
        // ====================================================================

        for (
            i = 0;
            i < FEATURE_SIZE;
            i = i + 1
        ) begin

            if (
                captured_feature[i]
                ===
                golden_feature[i]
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
        // Result
        // ====================================================================

        $display("");
        $display(
            "============================================================"
        );

        $display(
            "ZONE FEATURE RESULT"
        );

        $display(
            "============================================================"
        );

        $display(
            "TOTAL FEATURES : 576"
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
            "OUTPUT WRITES  : %0d",
            write_count
        );

        $display(
            "CYCLES         : %0d",
            cycle_count
        );


        if (
            pass_count == FEATURE_SIZE
            &&
            fail_count == 0
            &&
            write_count == FEATURE_SIZE
        ) begin

            $display("");
            $display(
                "RESULT: ZONE FEATURE GENERATOR BIT-EXACT PASS"
            );

        end
        else begin

            $display("");
            $display(
                "RESULT: ZONE FEATURE GENERATOR FAILED"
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

        #2000000;

        $display(
            "[TIMEOUT] zone_feature_gen"
        );

        $finish;

    end

endmodule