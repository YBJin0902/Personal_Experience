`timescale 1ns / 1ps

// ============================================================================
// RGB888 -> Y8
//
// Frozen FPGA luminance formula:
//
//   Y8 = round(
//          (77*R + 150*G + 29*B) / 256
//        )
//
// Since all values are non-negative:
//
//   Y8 =
//       (77*R + 150*G + 29*B + 128) >> 8
//
// Coefficients:
//
//   77 / 256 = 0.30078125
//  150 / 256 = 0.58593750
//   29 / 256 = 0.11328125
//
//   77 + 150 + 29 = 256
//
// Therefore grayscale R=G=B=X remains exactly:
//
//   Y8 = X
//
// ============================================================================

module rgb_to_y
(
    input  wire [7:0] r,
    input  wire [7:0] g,
    input  wire [7:0] b,

    output wire [7:0] y
);

    // ========================================================================
    // Products
    //
    // Maximum:
    //
    // 150 * 255 = 38250
    //
    // 16 bits is sufficient for each product.
    // ========================================================================

    wire [15:0] r_term;
    wire [15:0] g_term;
    wire [15:0] b_term;

    assign r_term =
        16'd77
        *
        r;

    assign g_term =
        16'd150
        *
        g;

    assign b_term =
        16'd29
        *
        b;

    // ========================================================================
    // Weighted sum
    //
    // Maximum:
    //
    // (77 + 150 + 29) * 255
    // =
    // 256 * 255
    // =
    // 65280
    //
    // After +128:
    //
    // 65408
    //
    // Still fits in 16 bits.
    // ========================================================================

    wire [15:0] weighted_sum;

    assign weighted_sum =
        r_term
        +
        g_term
        +
        b_term;

    // ========================================================================
    // Round-to-nearest before division by 256
    // ========================================================================

    wire [16:0] rounded_sum;

    assign rounded_sum =
        {
            1'b0,
            weighted_sum
        }
        +
        17'd128;

    // ========================================================================
    // Divide by 256
    //
    // Maximum result:
    //
    // (65280 + 128) >> 8
    // =
    // 255
    //
    // No saturation is required.
    // ========================================================================

    assign y =
        rounded_sum[15:8];

endmodule