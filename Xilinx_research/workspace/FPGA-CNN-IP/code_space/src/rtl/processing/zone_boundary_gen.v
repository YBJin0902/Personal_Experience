`timescale 1ns / 1ps

// ============================================================================
// Adaptive 24x8 Zone Boundary Generator
//
// Frozen mapping:
//
//   x_start = floor(zone_x       * image_width  / 24)
//   x_end   = floor((zone_x + 1) * image_width  / 24)
//
//   y_start = floor(zone_y       * image_height / 8)
//   y_end   = floor((zone_y + 1) * image_height / 8)
//
// Boundary convention:
//
//   start = inclusive
//   end   = exclusive
//
// Valid pixel:
//
//   x_start <= pixel_x < x_end
//   y_start <= pixel_y < y_end
//
// Grid:
//
//   24 columns × 8 rows = 192 zones
//
// Supported coordinate width in this version:
//   16-bit image dimensions
// ============================================================================

module zone_boundary_gen
(
    // ========================================================================
    // Image size
    // ========================================================================

    input wire [15:0] image_width,
    input wire [15:0] image_height,

    // ========================================================================
    // Zone coordinate
    // ========================================================================

    input wire [4:0] zone_x,   // 0 ~ 23
    input wire [2:0] zone_y,   // 0 ~ 7

    // ========================================================================
    // Boundary
    // ========================================================================

    output wire [15:0] x_start,
    output wire [15:0] x_end,

    output wire [15:0] y_start,
    output wire [15:0] y_end
);

    // ========================================================================
    // Intermediate multiplication
    //
    // Maximum:
    //
    // 24 × 65535 = 1,572,840
    //
    // fits inside 21 bits.
    //
    // 8 × 65535 = 524,280
    //
    // fits inside 19 bits.
    // ========================================================================

    wire [20:0] x_start_product;
    wire [20:0] x_end_product;

    wire [18:0] y_start_product;
    wire [18:0] y_end_product;

    // ========================================================================
    // Explicitly widen zone index before multiplication
    //
    // Avoid Verilog expression-width surprises.
    // ========================================================================

    wire [5:0] zone_x_ext;
    wire [5:0] zone_x_next;

    wire [3:0] zone_y_ext;
    wire [3:0] zone_y_next;

    assign zone_x_ext =
        {1'b0, zone_x};

    assign zone_x_next =
        {1'b0, zone_x}
        +
        6'd1;

    assign zone_y_ext =
        {1'b0, zone_y};

    assign zone_y_next =
        {1'b0, zone_y}
        +
        4'd1;

    // ========================================================================
    // Products
    // ========================================================================

    assign x_start_product =
        zone_x_ext
        *
        image_width;

    assign x_end_product =
        zone_x_next
        *
        image_width;

    assign y_start_product =
        zone_y_ext
        *
        image_height;

    assign y_end_product =
        zone_y_next
        *
        image_height;

    // ========================================================================
    // Exact floor division
    //
    // Both operands are unsigned integers.
    //
    // Verilog integer division therefore naturally performs:
    //
    // floor(product / divisor)
    //
    // which exactly matches our Python Golden definition.
    //
    // Divisors are compile-time constants:
    //
    //   24
    //   8
    //
    // /8 will synthesize as a shift.
    //
    // /24 can be optimized by synthesis because divisor is constant.
    // ========================================================================

    assign x_start =
        x_start_product / 21'd24;

    assign x_end =
        x_end_product / 21'd24;

    assign y_start =
        y_start_product / 19'd8;

    assign y_end =
        y_end_product / 19'd8;

endmodule