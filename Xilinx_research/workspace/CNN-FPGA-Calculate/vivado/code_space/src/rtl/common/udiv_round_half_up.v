`timescale 1ns / 1ps

module udiv_round_half_up #
(
    parameter integer WIDTH = 80
)
(
    input  wire                 clk,
    input  wire                 resetn,

    input  wire                 start,

    output reg                  busy,
    output reg                  done,

    input  wire [WIDTH-1:0]     numerator,
    input  wire [WIDTH-1:0]     denominator,

    output reg  [WIDTH-1:0]     quotient,
    output reg  [WIDTH-1:0]     remainder,
    output reg  [WIDTH-1:0]     rounded_quotient,

    output reg                  divide_by_zero
);

    localparam integer COUNT_WIDTH =
        $clog2(WIDTH + 1);

    reg [COUNT_WIDTH-1:0]
        bit_count;

    reg [WIDTH-1:0]
        numerator_shift;

    reg [WIDTH-1:0]
        denominator_reg;

    reg [WIDTH-1:0]
        quotient_work;

    reg [WIDTH:0]
        remainder_work;


    // ========================================================================
    // Current iteration
    // ========================================================================

    wire [WIDTH:0]
        denominator_ext;

    assign denominator_ext =
        {
            1'b0,
            denominator_reg
        };


    wire [WIDTH:0]
        trial_remainder;

    assign trial_remainder =
        {
            remainder_work[
                WIDTH-1:0
            ],
            numerator_shift[
                WIDTH-1
            ]
        };


    wire current_subtract;

    assign current_subtract =
        (
            trial_remainder
            >=
            denominator_ext
        );


    wire [WIDTH:0]
        current_remainder;

    assign current_remainder =
        current_subtract
        ?
        (
            trial_remainder
            -
            denominator_ext
        )
        :
        trial_remainder;


    wire [WIDTH-1:0]
        current_quotient;

    assign current_quotient =
        {
            quotient_work[
                WIDTH-2:0
            ],
            current_subtract
        };


    // ========================================================================
    // Final rounding
    // ========================================================================

    wire [WIDTH+1:0]
        current_twice_remainder;

    assign current_twice_remainder =
        {
            1'b0,
            current_remainder
        }
        <<
        1;


    wire [WIDTH+1:0]
        denominator_round_ext;

    assign denominator_round_ext =
        {
            2'b00,
            denominator_reg
        };


    wire round_up;

    assign round_up =
        (
            current_twice_remainder
            >=
            denominator_round_ext
        );


    // ========================================================================
    // Sequential
    // ========================================================================

    always @(posedge clk) begin

        if (!resetn) begin

            busy <=
                1'b0;

            done <=
                1'b0;

            quotient <=
                {WIDTH{1'b0}};

            remainder <=
                {WIDTH{1'b0}};

            rounded_quotient <=
                {WIDTH{1'b0}};

            divide_by_zero <=
                1'b0;

            bit_count <=
                {COUNT_WIDTH{1'b0}};

            numerator_shift <=
                {WIDTH{1'b0}};

            denominator_reg <=
                {WIDTH{1'b0}};

            quotient_work <=
                {WIDTH{1'b0}};

            remainder_work <=
                {(WIDTH+1){1'b0}};

        end
        else begin

            done <=
                1'b0;


            // =================================================================
            // START
            // =================================================================

            if (
                start
                &&
                !busy
            ) begin

                divide_by_zero <=
                    1'b0;

                quotient <=
                    {WIDTH{1'b0}};

                remainder <=
                    {WIDTH{1'b0}};

                rounded_quotient <=
                    {WIDTH{1'b0}};


                if (
                    denominator
                    ==
                    {WIDTH{1'b0}}
                ) begin

                    divide_by_zero <=
                        1'b1;

                    quotient <=
                        {WIDTH{1'b1}};

                    remainder <=
                        numerator;

                    rounded_quotient <=
                        {WIDTH{1'b1}};

                    busy <=
                        1'b0;

                    done <=
                        1'b1;

                end
                else begin

                    busy <=
                        1'b1;

                    bit_count <=
                        WIDTH;

                    numerator_shift <=
                        numerator;

                    denominator_reg <=
                        denominator;

                    quotient_work <=
                        {WIDTH{1'b0}};

                    remainder_work <=
                        {(WIDTH+1){1'b0}};

                end

            end


            // =================================================================
            // DIVIDE
            // =================================================================

            else if (busy) begin

                numerator_shift <=
                    {
                        numerator_shift[
                            WIDTH-2:0
                        ],
                        1'b0
                    };


                // =============================================================
                // Last iteration
                // =============================================================

                if (
                    bit_count
                    ==
                    1
                ) begin

                    busy <=
                        1'b0;

                    bit_count <=
                        {COUNT_WIDTH{1'b0}};

                    quotient <=
                        current_quotient;

                    remainder <=
                        current_remainder[
                            WIDTH-1:0
                        ];

                    if (
                        round_up
                    ) begin

                        rounded_quotient <=
                            current_quotient
                            +
                            {{(WIDTH-1){1'b0}},1'b1};

                    end
                    else begin

                        rounded_quotient <=
                            current_quotient;

                    end

                    done <=
                        1'b1;

                end

                // =============================================================
                // Normal iteration
                // =============================================================

                else begin

                    quotient_work <=
                        current_quotient;

                    remainder_work <=
                        current_remainder;

                    bit_count <=
                        bit_count
                        -
                        1'b1;

                end

            end

        end

    end

endmodule