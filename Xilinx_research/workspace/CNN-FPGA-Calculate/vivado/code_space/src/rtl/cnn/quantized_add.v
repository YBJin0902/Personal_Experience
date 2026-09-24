`timescale 1ns / 1ps

module quantized_add
(
    // ========================================================
    // Quantized INT8 inputs
    // ========================================================

    input  wire signed [7:0]  input_a,
    input  wire signed [7:0]  input_b,

    // ========================================================
    // Input zero points
    // ========================================================

    input  wire signed [31:0] input_a_zero_point,
    input  wire signed [31:0] input_b_zero_point,

    // ========================================================
    // Input requantization parameters
    // ========================================================

    input  wire signed [31:0] input_a_multiplier,
    input  wire signed [7:0]  input_a_shift,

    input  wire signed [31:0] input_b_multiplier,
    input  wire signed [7:0]  input_b_shift,

    // ========================================================
    // Output requantization parameters
    // ========================================================

    input  wire signed [31:0] output_multiplier,
    input  wire signed [7:0]  output_shift,

    input  wire signed [31:0] output_zero_point,

    // ========================================================
    // Activation Clamp
    // ========================================================

    input  wire signed [31:0] activation_min,
    input  wire signed [31:0] activation_max,

    // ========================================================
    // Output
    // ========================================================

    output reg  signed [7:0]  output_data
);

    // ========================================================
    // Fixed TFLite ADD left shift
    // ========================================================

    localparam integer LEFT_SHIFT = 20;

    // ========================================================
    // Centered input
    // ========================================================

    reg signed [31:0] a_centered;
    reg signed [31:0] b_centered;

    reg signed [31:0] a_shifted;
    reg signed [31:0] b_shifted;

    // ========================================================
    // Scaled inputs
    // ========================================================

    reg signed [31:0] a_scaled;
    reg signed [31:0] b_scaled;

    reg signed [31:0] raw_sum;

    reg signed [31:0] raw_output;

    reg signed [31:0] output_with_zp;

    reg signed [31:0] clamped_output;

    // ========================================================
    // Temporary arithmetic
    // ========================================================

    reg signed [63:0] product_64;
    reg signed [63:0] nudge;

    reg signed [31:0] high_mul_result;

    reg signed [31:0] mask;
    reg signed [31:0] remainder;
    reg signed [31:0] threshold;

    integer left_shift_tmp;
    integer right_shift_tmp;

    reg signed [31:0] shifted_input_tmp;

    // ========================================================
    // Function:
    // MultiplyByQuantizedMultiplier
    //
    // Matches frozen BUILTIN_REF double-rounding behavior.
    // ========================================================

    function signed [31:0] multiply_quantized;

        input signed [31:0] value;
        input signed [31:0] multiplier;
        input signed [7:0]  shift_value;

        reg signed [31:0] local_shifted;

        reg signed [63:0] local_product;
        reg signed [63:0] local_nudge;

        reg signed [31:0] local_high_mul;

        reg signed [31:0] local_mask;
        reg signed [31:0] local_remainder;
        reg signed [31:0] local_threshold;

        reg signed [31:0] local_result;

        integer local_left_shift;
        integer local_right_shift;

        begin

            local_shifted     = value;

            local_product     = 64'sd0;
            local_nudge       = 64'sd0;

            local_high_mul    = 32'sd0;

            local_mask        = 32'sd0;
            local_remainder   = 32'sd0;
            local_threshold   = 32'sd0;

            local_result      = 32'sd0;

            local_left_shift  = 0;
            local_right_shift = 0;

            // ------------------------------------------------
            // Split shift
            // ------------------------------------------------

            if (shift_value > 0) begin

                local_left_shift  = shift_value;
                local_right_shift = 0;

            end
            else begin

                local_left_shift  = 0;
                local_right_shift = -shift_value;

            end

            // ------------------------------------------------
            // Left shift
            // ------------------------------------------------

            local_shifted =
                value <<< local_left_shift;

            // ------------------------------------------------
            // SaturatingRoundingDoublingHighMul
            // ------------------------------------------------

            local_product =
                $signed(local_shifted)
                *
                $signed(multiplier);

            if (local_product >= 0)
                local_nudge =
                    64'sd1073741824;
            else
                local_nudge =
                    -64'sd1073741823;

            // ------------------------------------------------
            // C++ style division:
            // truncate toward zero
            // ------------------------------------------------

            if (
                (local_product + local_nudge)
                >= 0
            ) begin

                local_high_mul =
                    (
                        local_product
                        +
                        local_nudge
                    )
                    >>> 31;

            end
            else begin

                local_high_mul =
                    -(
                        (
                            -(
                                local_product
                                +
                                local_nudge
                            )
                        )
                        >>> 31
                    );

            end

            // ------------------------------------------------
            // RoundingDivideByPOT
            // ------------------------------------------------

            if (local_right_shift == 0) begin

                local_result =
                    local_high_mul;

            end
            else begin

                local_mask =
                    (
                        32'sd1
                        <<<
                        local_right_shift
                    )
                    -
                    32'sd1;

                local_remainder =
                    local_high_mul
                    &
                    local_mask;

                local_threshold =
                    local_mask
                    >>>
                    1;

                if (local_high_mul < 0)
                    local_threshold =
                        local_threshold
                        +
                        32'sd1;

                local_result =
                    (
                        local_high_mul
                        >>>
                        local_right_shift
                    )
                    +
                    (
                        local_remainder
                        >
                        local_threshold
                        ?
                        32'sd1
                        :
                        32'sd0
                    );

            end

            multiply_quantized =
                local_result;

        end

    endfunction

    // ========================================================
    // Main ADD calculation
    // ========================================================

    always @(*) begin

        // ----------------------------------------------------
        // Input zero-point removal
        // ----------------------------------------------------

        a_centered =
            $signed(input_a)
            -
            input_a_zero_point;

        b_centered =
            $signed(input_b)
            -
            input_b_zero_point;

        // ----------------------------------------------------
        // Fixed left shift = 20
        //
        // Maximum centered INT8 difference:
        //
        // 255 × 2^20
        // ≈ 267M
        //
        // Safe inside signed INT32.
        // ----------------------------------------------------

        a_shifted =
            a_centered
            <<< LEFT_SHIFT;

        b_shifted =
            b_centered
            <<< LEFT_SHIFT;

        // ----------------------------------------------------
        // Input A scaling
        // ----------------------------------------------------

        a_scaled =
            multiply_quantized(
                a_shifted,
                input_a_multiplier,
                input_a_shift
            );

        // ----------------------------------------------------
        // Input B scaling
        // ----------------------------------------------------

        b_scaled =
            multiply_quantized(
                b_shifted,
                input_b_multiplier,
                input_b_shift
            );

        // ----------------------------------------------------
        // INT32 ADD
        // ----------------------------------------------------

        raw_sum =
            a_scaled
            +
            b_scaled;

        // ----------------------------------------------------
        // Output requantization
        // ----------------------------------------------------

        raw_output =
            multiply_quantized(
                raw_sum,
                output_multiplier,
                output_shift
            );

        // ----------------------------------------------------
        // Add output zero point
        // ----------------------------------------------------

        output_with_zp =
            raw_output
            +
            output_zero_point;

        // ----------------------------------------------------
        // Activation clamp
        // ----------------------------------------------------

        if (
            output_with_zp
            <
            activation_min
        ) begin

            clamped_output =
                activation_min;

        end
        else if (
            output_with_zp
            >
            activation_max
        ) begin

            clamped_output =
                activation_max;

        end
        else begin

            clamped_output =
                output_with_zp;

        end

        // ----------------------------------------------------
        // INT8 output
        // ----------------------------------------------------

        output_data =
            clamped_output[7:0];

    end

endmodule