`timescale 1ns / 1ps

module requantize
(
    input  wire signed [31:0] accumulator,

    input  wire signed [31:0] multiplier,

    // TFLite shift
    // negative value = right shift
    // positive value = left shift
    input  wire signed [7:0]  shift,

    input  wire signed [31:0] output_zero_point,

    // activation range after requantization
    input  wire signed [31:0] activation_min,
    input  wire signed [31:0] activation_max,

    output reg  signed [7:0]  output_data
);

    // ========================================================
    // Internal
    // ========================================================

    reg signed [31:0] shifted_input;

    reg signed [63:0] product_64;
    reg signed [63:0] nudge;

    reg signed [31:0] high_mul_result;

    reg signed [31:0] rounded_result;

    reg signed [31:0] with_zero_point;

    reg signed [31:0] clamped_result;

    integer left_shift;
    integer right_shift;

    reg signed [31:0] mask;
    reg signed [31:0] remainder;
    reg signed [31:0] threshold;

    // ========================================================
    // Combinational implementation
    // ========================================================

    always @(*) begin

        // ----------------------------------------------------
        // Defaults
        // ----------------------------------------------------

        shifted_input   = accumulator;

        product_64      = 64'sd0;
        nudge           = 64'sd0;

        high_mul_result = 32'sd0;

        rounded_result  = 32'sd0;

        with_zero_point = 32'sd0;

        clamped_result  = 32'sd0;

        left_shift      = 0;
        right_shift     = 0;

        mask            = 32'sd0;
        remainder       = 32'sd0;
        threshold       = 32'sd0;

        // ====================================================
        // Step 1
        // Split TFLite shift
        //
        // shift > 0:
        //     left shift before high multiply
        //
        // shift < 0:
        //     right shift after high multiply
        // ====================================================

        if (shift > 0) begin

            left_shift  = shift;
            right_shift = 0;

        end
        else begin

            left_shift  = 0;
            right_shift = -shift;

        end

        // ====================================================
        // Step 2
        // Apply left shift
        // ====================================================

        shifted_input =
            accumulator <<< left_shift;

        // ====================================================
        // Step 3
        // SaturatingRoundingDoublingHighMul
        //
        // ab = a * b
        //
        // nudge:
        //
        // if ab >= 0
        //      +2^30
        //
        // else
        //      1 - 2^30
        //
        // result =
        //      (ab + nudge) / 2^31
        //
        // IMPORTANT:
        // TFLite / C++ integer division truncates toward zero.
        // ====================================================

        product_64 =
            $signed(shifted_input)
            *
            $signed(multiplier);

        if (product_64 >= 0) begin

            nudge =
                64'sd1073741824;

        end
        else begin

            nudge =
                -64'sd1073741823;

        end

        // ----------------------------------------------------
        // Division by 2^31
        //
        // Cannot blindly use >>>31 for negative values because
        // arithmetic shift rounds toward -infinity, while C++
        // signed division truncates toward zero.
        // ----------------------------------------------------

        if ((product_64 + nudge) >= 0) begin

            high_mul_result =
                (product_64 + nudge)
                >>> 31;

        end
        else begin

            high_mul_result =
                -(
                    (
                        -(product_64 + nudge)
                    )
                    >>> 31
                );

        end

        // ====================================================
        // Step 4
        // RoundingDivideByPOT
        // ====================================================

        if (right_shift == 0) begin

            rounded_result =
                high_mul_result;

        end
        else begin

            mask =
                (32'sd1 <<< right_shift)
                - 32'sd1;

            remainder =
                high_mul_result
                &
                mask;

            threshold =
                (mask >>> 1);

            if (high_mul_result < 0)
                threshold =
                    threshold + 32'sd1;

            rounded_result =
                (
                    high_mul_result
                    >>> right_shift
                )
                +
                (
                    remainder > threshold
                    ? 32'sd1
                    : 32'sd0
                );

        end

        // ====================================================
        // Step 5
        // Add output zero point
        // ====================================================

        with_zero_point =
            rounded_result
            +
            output_zero_point;

        // ====================================================
        // Step 6
        // Activation Clamp
        // ====================================================

        if (
            with_zero_point
            <
            activation_min
        ) begin

            clamped_result =
                activation_min;

        end
        else if (
            with_zero_point
            >
            activation_max
        ) begin

            clamped_result =
                activation_max;

        end
        else begin

            clamped_result =
                with_zero_point;

        end

        // ====================================================
        // Step 7
        // INT8 output
        // ====================================================

        output_data =
            clamped_result[7:0];

    end

endmodule