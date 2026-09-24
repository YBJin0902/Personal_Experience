// ============================================================================
// YBJin CNN .v1
// ============================================================================

`timescale 1ns / 1ps

// ============================================================================
// Module: mac8
//
// 8-way parallel MAC for quantized convolution.
//
// IMPORTANT:
//
// Activation input is NOT raw INT8.
//
// It is:
//      centered_input = input_q - input_zero_point
//
// Range:
//      -255 ~ +255
//
// Therefore activation width = signed 9-bit.
//
// Weight remains signed INT8.
//
// Calculation:
//
//      sum =
//          act0 * weight0
//        + act1 * weight1
//        + ...
//        + act7 * weight7
//
// Output:
//      signed INT32
// ============================================================================

module mac8
(
    // ========================================================================
    // Centered activations
    // ========================================================================

    input wire signed [8:0] in0,
    input wire signed [8:0] in1,
    input wire signed [8:0] in2,
    input wire signed [8:0] in3,
    input wire signed [8:0] in4,
    input wire signed [8:0] in5,
    input wire signed [8:0] in6,
    input wire signed [8:0] in7,

    // ========================================================================
    // INT8 weights
    // ========================================================================

    input wire signed [7:0] weight0,
    input wire signed [7:0] weight1,
    input wire signed [7:0] weight2,
    input wire signed [7:0] weight3,
    input wire signed [7:0] weight4,
    input wire signed [7:0] weight5,
    input wire signed [7:0] weight6,
    input wire signed [7:0] weight7,

    // ========================================================================
    // Output
    // ========================================================================

    output wire signed [31:0] mac_sum
);

    // ========================================================================
    // 9-bit × 8-bit
    //
    // Largest magnitude:
    //
    // 255 × 128
    // =
    // 32640
    //
    // signed 17-bit is sufficient.
    // ========================================================================

    wire signed [16:0] product0;
    wire signed [16:0] product1;
    wire signed [16:0] product2;
    wire signed [16:0] product3;

    wire signed [16:0] product4;
    wire signed [16:0] product5;
    wire signed [16:0] product6;
    wire signed [16:0] product7;

    assign product0 =
        $signed(in0)
        *
        $signed(weight0);

    assign product1 =
        $signed(in1)
        *
        $signed(weight1);

    assign product2 =
        $signed(in2)
        *
        $signed(weight2);

    assign product3 =
        $signed(in3)
        *
        $signed(weight3);

    assign product4 =
        $signed(in4)
        *
        $signed(weight4);

    assign product5 =
        $signed(in5)
        *
        $signed(weight5);

    assign product6 =
        $signed(in6)
        *
        $signed(weight6);

    assign product7 =
        $signed(in7)
        *
        $signed(weight7);

    // ========================================================================
    // Sign extend 17-bit products to INT32
    // ========================================================================

    wire signed [31:0] product0_ext;
    wire signed [31:0] product1_ext;
    wire signed [31:0] product2_ext;
    wire signed [31:0] product3_ext;

    wire signed [31:0] product4_ext;
    wire signed [31:0] product5_ext;
    wire signed [31:0] product6_ext;
    wire signed [31:0] product7_ext;

    assign product0_ext =
        {{15{product0[16]}}, product0};

    assign product1_ext =
        {{15{product1[16]}}, product1};

    assign product2_ext =
        {{15{product2[16]}}, product2};

    assign product3_ext =
        {{15{product3[16]}}, product3};

    assign product4_ext =
        {{15{product4[16]}}, product4};

    assign product5_ext =
        {{15{product5[16]}}, product5};

    assign product6_ext =
        {{15{product6[16]}}, product6};

    assign product7_ext =
        {{15{product7[16]}}, product7};

    // ========================================================================
    // Balanced adder tree
    // ========================================================================

    wire signed [31:0] sum01;
    wire signed [31:0] sum23;
    wire signed [31:0] sum45;
    wire signed [31:0] sum67;

    wire signed [31:0] sum0123;
    wire signed [31:0] sum4567;

    assign sum01 =
        product0_ext
        +
        product1_ext;

    assign sum23 =
        product2_ext
        +
        product3_ext;

    assign sum45 =
        product4_ext
        +
        product5_ext;

    assign sum67 =
        product6_ext
        +
        product7_ext;

    assign sum0123 =
        sum01
        +
        sum23;

    assign sum4567 =
        sum45
        +
        sum67;

    assign mac_sum =
        sum0123
        +
        sum4567;

endmodule