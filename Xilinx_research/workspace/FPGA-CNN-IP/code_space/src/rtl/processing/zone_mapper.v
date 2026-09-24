`timescale 1ns / 1ps

// ============================================================================
// Adaptive 24x8 Zone Mapper
//
// Raster input:
//
//   (0,0) (1,0) ... (W-1,0)
//   (0,1) (1,1) ... (W-1,1)
//   ...
//
// Frozen zone definition:
//
//   x_start = floor(zone_x       * W / 24)
//   x_end   = floor((zone_x + 1) * W / 24)
//
//   y_start = floor(zone_y       * H / 8)
//   y_end   = floor((zone_y + 1) * H / 8)
//
// start inclusive
// end   exclusive
//
// Output corresponds to the CURRENT valid pixel.
// ============================================================================

module zone_mapper
(
    // ========================================================================
    // Clock / Reset
    // ========================================================================

    input  wire        clk,
    input  wire        resetn,

    // ========================================================================
    // Image geometry
    // ========================================================================

    input  wire [15:0] image_width,
    input  wire [15:0] image_height,

    // ========================================================================
    // Pixel stream
    // ========================================================================

    input  wire        frame_start,
    input  wire        pixel_valid,

    input  wire [15:0] pixel_x,
    input  wire [15:0] pixel_y,

    // ========================================================================
    // Zone output
    // ========================================================================

    output reg         zone_valid,

    output reg  [4:0]  zone_x,
    output reg  [2:0]  zone_y,

    output reg  [7:0]  zone_id
);

    // ========================================================================
    // Current exclusive boundaries
    //
    // next_x_boundary =
    // floor((zone_x + 1) * W / 24)
    //
    // next_y_boundary =
    // floor((zone_y + 1) * H / 8)
    // ========================================================================

    reg [15:0] next_x_boundary;
    reg [15:0] next_y_boundary;

    // ========================================================================
    // Effective zone for CURRENT pixel
    //
    // These are combinational values.
    //
    // Important:
    // We calculate the effective zone BEFORE registering outputs,
    // avoiding nonblocking-assignment one-cycle ambiguity.
    // ========================================================================

    reg [4:0] current_pixel_zone_x;
    reg [2:0] current_pixel_zone_y;

    reg [15:0] current_pixel_next_x_boundary;
    reg [15:0] current_pixel_next_y_boundary;

    // ========================================================================
    // Temporary multiplication
    //
    // 24 * 65535 fits in 21 bits.
    // 8  * 65535 fits in 19 bits.
    // ========================================================================

    reg [20:0] x_boundary_product;
    reg [18:0] y_boundary_product;

    // ========================================================================
    // Current-pixel zone calculation
    // ========================================================================

    always @(*) begin

        // --------------------------------------------------------------------
        // Start from registered state
        // --------------------------------------------------------------------

        current_pixel_zone_x =
            zone_x;

        current_pixel_zone_y =
            zone_y;

        current_pixel_next_x_boundary =
            next_x_boundary;

        current_pixel_next_y_boundary =
            next_y_boundary;

        x_boundary_product =
            21'd0;

        y_boundary_product =
            19'd0;


        // ====================================================================
        // X axis
        //
        // Every new raster row ALWAYS starts from zone_x = 0.
        //
        // This is the key correction compared with the previous version.
        // ====================================================================

        if (pixel_x == 16'd0) begin

            current_pixel_zone_x =
                5'd0;

            // zone 0 exclusive end:
            //
            // floor(1 * W / 24)

            current_pixel_next_x_boundary =
                image_width / 16'd24;

        end


        // ====================================================================
        // X boundary crossing
        //
        // This handles normal pixels inside a row.
        //
        // For W >= 24, at most one zone transition is required per pixel.
        // ====================================================================

        if (
            pixel_x != 16'd0
            &&
            pixel_x >= current_pixel_next_x_boundary
            &&
            current_pixel_zone_x < 5'd23
        ) begin

            current_pixel_zone_x =
                current_pixel_zone_x + 1'b1;

            // New exclusive end:
            //
            // floor((new_zone_x + 1) * W / 24)

            x_boundary_product =
                (
                    current_pixel_zone_x + 6'd1
                )
                *
                image_width;

            current_pixel_next_x_boundary =
                x_boundary_product / 21'd24;

        end


        // ====================================================================
        // Y boundary crossing
        //
        // Y changes only at a new raster line in our expected stream.
        //
        // Still calculate using pixel_y so mapping remains explicit.
        // ====================================================================

        if (
            pixel_y >= current_pixel_next_y_boundary
            &&
            current_pixel_zone_y < 3'd7
        ) begin

            current_pixel_zone_y =
                current_pixel_zone_y + 1'b1;

            // New exclusive end:
            //
            // floor((new_zone_y + 1) * H / 8)

            y_boundary_product =
                (
                    current_pixel_zone_y + 4'd1
                )
                *
                image_height;

            current_pixel_next_y_boundary =
                y_boundary_product / 19'd8;

        end

    end


    // ========================================================================
    // Sequential output/state update
    // ========================================================================

    always @(posedge clk) begin

        if (!resetn) begin

            zone_valid <=
                1'b0;

            zone_x <=
                5'd0;

            zone_y <=
                3'd0;

            zone_id <=
                8'd0;

            next_x_boundary <=
                16'd0;

            next_y_boundary <=
                16'd0;

        end
        else begin

            // ----------------------------------------------------------------
            // Default
            // ----------------------------------------------------------------

            zone_valid <=
                1'b0;


            // =================================================================
            // Frame initialization
            // =================================================================

            if (frame_start) begin

                zone_x <=
                    5'd0;

                zone_y <=
                    3'd0;

                zone_id <=
                    8'd0;

                next_x_boundary <=
                    image_width / 16'd24;

                next_y_boundary <=
                    image_height / 16'd8;

            end


            // =================================================================
            // Valid pixel
            // =================================================================

            if (pixel_valid) begin

                zone_valid <=
                    1'b1;

                // -------------------------------------------------------------
                // Register zone belonging to CURRENT pixel
                // -------------------------------------------------------------

                zone_x <=
                    current_pixel_zone_x;

                zone_y <=
                    current_pixel_zone_y;

                // -------------------------------------------------------------
                // zone_id =
                //
                // zone_y * 24 + zone_x
                //
                // 24 = 16 + 8
                // -------------------------------------------------------------

                zone_id <=
                    (
                        {
                            1'b0,
                            current_pixel_zone_y,
                            4'b0000
                        }
                    )
                    +
                    (
                        {
                            2'b00,
                            current_pixel_zone_y,
                            3'b000
                        }
                    )
                    +
                    {
                        3'b000,
                        current_pixel_zone_x
                    };

                // -------------------------------------------------------------
                // Save boundaries for following pixel
                // -------------------------------------------------------------

                next_x_boundary <=
                    current_pixel_next_x_boundary;

                next_y_boundary <=
                    current_pixel_next_y_boundary;

            end

        end

    end

endmodule