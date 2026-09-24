`timescale 1ns / 1ps

// ============================================================================
// Zone Accumulator
//
// 24 x 8 = 192 zones
//
// For every valid luminance pixel:
//
//   count[zone]  += 1
//   sum_y[zone]  += Y
//   max_y[zone]   = max(max_y[zone], Y)
//   sum_y2[zone] += Y * Y
//
// Statistics width:
//
//   count  : 32-bit
//   sum_y  : 40-bit
//   max_y  : 8-bit
//   sum_y2 : 48-bit
//
// Clear:
//   sequentially clears all 192 zones.
// ============================================================================

module zone_accumulator
(
    // ========================================================================
    // Clock / Reset
    // ========================================================================

    input  wire        clk,
    input  wire        resetn,

    // ========================================================================
    // Clear control
    //
    // Pulse clear_start before a new frame.
    // ========================================================================

    input  wire        clear_start,

    output reg         clear_busy,
    output reg         clear_done,

    // ========================================================================
    // Pixel input
    // ========================================================================

    input  wire        pixel_valid,

    input  wire [7:0]  zone_id,

    input  wire [7:0]  y_value,

    // ========================================================================
    // Statistics read port
    //
    // Combinational read for current verification architecture.
    // ========================================================================

    input  wire [7:0]  stat_rd_addr,

    output wire [31:0] stat_count,
    output wire [39:0] stat_sum_y,
    output wire [7:0]  stat_max_y,
    output wire [47:0] stat_sum_y2
);

    // ========================================================================
    // Constants
    // ========================================================================

    localparam integer NUM_ZONES = 192;

    // ========================================================================
    // Statistics memories
    // ========================================================================

    reg [31:0] count_mem
        [0:NUM_ZONES-1];

    reg [39:0] sum_y_mem
        [0:NUM_ZONES-1];

    reg [7:0] max_y_mem
        [0:NUM_ZONES-1];

    reg [47:0] sum_y2_mem
        [0:NUM_ZONES-1];

    // ========================================================================
    // Clear address
    // ========================================================================

    reg [7:0] clear_addr;

    // ========================================================================
    // Y squared
    //
    // 255 * 255 = 65025
    // fits in 16 bits.
    // ========================================================================

    wire [15:0] y_squared;

    assign y_squared =
        y_value
        *
        y_value;

    // ========================================================================
    // Statistics read
    // ========================================================================

    assign stat_count =
        count_mem[
            stat_rd_addr
        ];

    assign stat_sum_y =
        sum_y_mem[
            stat_rd_addr
        ];

    assign stat_max_y =
        max_y_mem[
            stat_rd_addr
        ];

    assign stat_sum_y2 =
        sum_y2_mem[
            stat_rd_addr
        ];

    // ========================================================================
    // Sequential logic
    // ========================================================================

    always @(posedge clk) begin

        if (!resetn) begin

            clear_busy <=
                1'b0;

            clear_done <=
                1'b0;

            clear_addr <=
                8'd0;

        end
        else begin

            // ----------------------------------------------------------------
            // Default pulse
            // ----------------------------------------------------------------

            clear_done <=
                1'b0;


            // =================================================================
            // Start clearing
            // =================================================================

            if (
                clear_start
                &&
                !clear_busy
            ) begin

                clear_busy <=
                    1'b1;

                clear_addr <=
                    8'd0;

            end


            // =================================================================
            // Sequential clear
            // =================================================================

            if (clear_busy) begin

                count_mem[
                    clear_addr
                ] <=
                    32'd0;

                sum_y_mem[
                    clear_addr
                ] <=
                    40'd0;

                max_y_mem[
                    clear_addr
                ] <=
                    8'd0;

                sum_y2_mem[
                    clear_addr
                ] <=
                    48'd0;


                if (
                    clear_addr
                    ==
                    NUM_ZONES - 1
                ) begin

                    clear_busy <=
                        1'b0;

                    clear_done <=
                        1'b1;

                    clear_addr <=
                        8'd0;

                end
                else begin

                    clear_addr <=
                        clear_addr + 1'b1;

                end

            end


            // =================================================================
            // Pixel accumulation
            //
            // Never accumulate while clear is active.
            // =================================================================

            else if (
                pixel_valid
                &&
                zone_id < NUM_ZONES
            ) begin

                // -------------------------------------------------------------
                // Count
                // -------------------------------------------------------------

                count_mem[
                    zone_id
                ] <=
                    count_mem[
                        zone_id
                    ]
                    +
                    32'd1;


                // -------------------------------------------------------------
                // Sum Y
                // -------------------------------------------------------------

                sum_y_mem[
                    zone_id
                ] <=
                    sum_y_mem[
                        zone_id
                    ]
                    +
                    {
                        32'd0,
                        y_value
                    };


                // -------------------------------------------------------------
                // Max Y
                // -------------------------------------------------------------

                if (
                    y_value
                    >
                    max_y_mem[
                        zone_id
                    ]
                ) begin

                    max_y_mem[
                        zone_id
                    ] <=
                        y_value;

                end


                // -------------------------------------------------------------
                // Sum Y^2
                // -------------------------------------------------------------

                sum_y2_mem[
                    zone_id
                ] <=
                    sum_y2_mem[
                        zone_id
                    ]
                    +
                    {
                        32'd0,
                        y_squared
                    };

            end

        end

    end

endmodule