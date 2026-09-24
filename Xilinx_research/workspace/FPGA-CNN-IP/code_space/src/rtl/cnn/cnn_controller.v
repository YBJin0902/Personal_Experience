`timescale 1ns / 1ps

// Canonical OP8 debug integration set: 2026-09-16
// BUILD_ID  : 0x434E4E0A (CNN10: ASCII "CNN" + version byte 10)
// BUILD_DATE: 0x20260916
// Keep this RTL set together.
// ============================================================================


`include "op001_config.vh"
`include "op002_config.vh"
`include "op003_config.vh"
`include "op004_config.vh"
`include "op005_config.vh"
`include "op006_config.vh"
`include "op007_config.vh"
`include "op008_config.vh"


module cnn_controller
(
    // ========================================================================
    // Clock / Reset
    // ========================================================================

    input  wire        clk,
    input  wire        resetn,

    // ========================================================================
    // Model control
    // ========================================================================

    input  wire        start,

    output reg         busy,
    output reg         done,

    output reg [31:0]  cycle_count,

    // ========================================================================
    // CNN Input Feature Load Port
    //
    // Before start:
    //
    //   addr 0..575
    //   NHWC INT8:
    //
    //   [8][24][3]
    //
    // This will later be driven by FPGA feature generator.
    // ========================================================================

    input  wire        input_wr_en,
    input  wire [10:0] input_wr_addr,
    input  wire signed [7:0]
                       input_wr_data,

    // ========================================================================
    // Final 192-zone output
    // ========================================================================

    output wire        output_wr_en,
    output wire [7:0]  output_wr_addr,
    output wire [7:0]  output_wr_data,

    // ========================================================================
    // OP8 debug outputs
    // ========================================================================

    output reg  signed [7:0] debug_op8_last_a,
    output reg  signed [7:0] debug_op8_last_b,
    output reg  signed [7:0] debug_op8_last_output,
    output reg  [31:0]       debug_op8_write_count,
    output reg  [31:0]       debug_op8_minus128_count,

    output reg  signed [7:0] debug_op1_last_output,
    output reg  [31:0]       debug_op1_write_count,
    output reg  [31:0]       debug_op1_zp_count,

    output reg  signed [7:0] debug_op7_last_output,
    output reg  [31:0]       debug_op7_write_count,
    output reg  [31:0]       debug_op7_zp_count,

    // ========================================================================
    // CNN input-load debug outputs
    // ========================================================================

    output reg  signed [7:0] debug_input_last_data,
    output reg  [31:0]       debug_input_write_count,
    output reg  [31:0]       debug_input_zp_count,
    output reg  signed [7:0] debug_input_min,
    output reg  signed [7:0] debug_input_max
);

    // ========================================================================
    // Controller FSM
    // ========================================================================

    localparam [5:0]

        S_IDLE          = 6'd0,

        S_START_OP1     = 6'd1,
        S_WAIT_OP1      = 6'd2,

        S_START_OP2     = 6'd3,
        S_WAIT_OP2      = 6'd4,

        S_START_OP3     = 6'd5,
        S_WAIT_OP3      = 6'd6,

        S_START_OP4     = 6'd7,
        S_WAIT_OP4      = 6'd8,

        S_START_OP5     = 6'd9,
        S_WAIT_OP5      = 6'd10,

        S_START_OP6     = 6'd11,
        S_WAIT_OP6      = 6'd12,

        S_START_OP7     = 6'd13,
        S_WAIT_OP7      = 6'd14,

        S_START_OP8     = 6'd15,
        S_WAIT_OP8      = 6'd16,

        S_START_FINAL   = 6'd17,
        S_WAIT_FINAL    = 6'd18,

        S_DONE          = 6'd19;

    reg [5:0] state;

    // ========================================================================
    // Current Conv Operator
    //
    // 1 / 2 / 3 / 4 / 6 / 7
    // ========================================================================

    reg [3:0] current_conv_op;

    // ========================================================================
    // Engine start signals
    // ========================================================================

    reg conv_start;
    reg add_start;
    reg final_start;

    // ========================================================================
    // Conv Engine
    // ========================================================================

    wire conv_busy;
    wire conv_done;

    wire [31:0]
        conv_cycle_count;

    wire [10:0]
        conv_input_rd_addr;

    reg signed [7:0]
        conv_input_rd_data;

    wire [10:0]
        conv_weight_rd_addr;

    reg signed [7:0]
        conv_weight_rd_data;

    wire [2:0]
        conv_bias_rd_addr;

    reg signed [31:0]
        conv_bias_rd_data;

    wire [2:0]
        conv_qparam_rd_addr;

    reg signed [31:0]
        conv_qparam_multiplier;

    reg signed [7:0]
        conv_qparam_shift;

    wire conv_output_wr_en;

    wire [10:0]
        conv_output_wr_addr;

    wire signed [7:0]
        conv_output_wr_data;

    // ========================================================================
    // Conv configuration mux
    // ========================================================================

    reg [7:0]
        conv_cfg_height;

    reg [7:0]
        conv_cfg_width;

    reg [3:0]
        conv_cfg_input_channels;

    reg [3:0]
        conv_cfg_output_channels;

    reg [2:0]
        conv_cfg_kernel_h;

    reg [2:0]
        conv_cfg_kernel_w;

    reg signed [7:0]
        conv_cfg_input_zp;

    reg signed [31:0]
        conv_cfg_output_zp;

    reg signed [31:0]
        conv_cfg_act_min;

    reg signed [31:0]
        conv_cfg_act_max;

    // ========================================================================
    // ADD Engine
    // ========================================================================

    wire add_busy;
    wire add_done;

    wire [31:0]
        add_cycle_count;

    reg [10:0]
        add_element_count;

    wire [10:0]
        add_a_rd_addr;

    wire [10:0]
        add_b_rd_addr;

    reg signed [7:0]
        add_a_rd_data;

    reg signed [7:0]
        add_b_rd_data;

    wire add_output_wr_en;

    wire [10:0]
        add_output_wr_addr;

    wire signed [7:0]
        add_output_wr_data;

    // ========================================================================
    // ADD configuration
    // ========================================================================

    reg signed [31:0]
        add_cfg_a_zp;

    reg signed [31:0]
        add_cfg_b_zp;

    reg signed [31:0]
        add_cfg_a_mult;

    reg signed [7:0]
        add_cfg_a_shift;

    reg signed [31:0]
        add_cfg_b_mult;

    reg signed [7:0]
        add_cfg_b_shift;

    reg signed [31:0]
        add_cfg_out_mult;

    reg signed [7:0]
        add_cfg_out_shift;

    reg signed [31:0]
        add_cfg_out_zp;

    reg signed [31:0]
        add_cfg_act_min;

    reg signed [31:0]
        add_cfg_act_max;

    // ========================================================================
    // Final Engine
    // ========================================================================

    wire final_busy;
    wire final_done;

    wire [31:0]
        final_cycle_count;

    wire [7:0]
        final_input_rd_addr;

    reg signed [7:0]
        final_input_rd_data;

    wire final_output_wr_en;

    wire [7:0]
        final_output_wr_addr;

    wire [7:0]
        final_output_wr_data;

    assign output_wr_en =
        final_output_wr_en;

    assign output_wr_addr =
        final_output_wr_addr;

    assign output_wr_data =
        final_output_wr_data;

    // ========================================================================
    //
    // FEATURE RAM A
    //
    // ========================================================================

    reg feature_a_wr_en;

    reg [10:0]
        feature_a_wr_addr;

    reg signed [7:0]
        feature_a_wr_data;

    reg [10:0]
        feature_a_rd_addr;

    wire signed [7:0]
        feature_a_rd_data;

    feature_ram #
    (
        .DEPTH      (1536),
        .ADDR_WIDTH (11)
    )
    u_feature_ram_a
    (
        .clk (
            clk
        ),

        .wr_en (
            feature_a_wr_en
        ),

        .wr_addr (
            feature_a_wr_addr
        ),

        .wr_data (
            feature_a_wr_data
        ),

        .rd_addr (
            feature_a_rd_addr
        ),

        .rd_data (
            feature_a_rd_data
        )
    );

    // ========================================================================
    // FEATURE RAM B
    // ========================================================================

    reg feature_b_wr_en;

    reg [10:0]
        feature_b_wr_addr;

    reg signed [7:0]
        feature_b_wr_data;

    reg [10:0]
        feature_b_rd_addr;

    wire signed [7:0]
        feature_b_rd_data;

    feature_ram #
    (
        .DEPTH      (1536),
        .ADDR_WIDTH (11)
    )
    u_feature_ram_b
    (
        .clk (
            clk
        ),

        .wr_en (
            feature_b_wr_en
        ),

        .wr_addr (
            feature_b_wr_addr
        ),

        .wr_data (
            feature_b_wr_data
        ),

        .rd_addr (
            feature_b_rd_addr
        ),

        .rd_data (
            feature_b_rd_data
        )
    );

    // ========================================================================
    // RESIDUAL RAM
    // ========================================================================

    reg residual_wr_en;

    reg [10:0]
        residual_wr_addr;

    reg signed [7:0]
        residual_wr_data;

    reg [10:0]
        residual_rd_addr;

    wire signed [7:0]
        residual_rd_data;

    feature_ram #
    (
        .DEPTH      (1536),
        .ADDR_WIDTH (11)
    )
    u_residual_ram
    (
        .clk (
            clk
        ),

        .wr_en (
            residual_wr_en
        ),

        .wr_addr (
            residual_wr_addr
        ),

        .wr_data (
            residual_wr_data
        ),

        .rd_addr (
            residual_rd_addr
        ),

        .rd_data (
            residual_rd_data
        )
    );

    // ========================================================================
    // BASELINE RAM
    //
    // Keep 11-bit address interface so ADD engine can directly address it.
    // ========================================================================

    reg baseline_wr_en;

    reg [10:0]
        baseline_wr_addr;

    reg signed [7:0]
        baseline_wr_data;

    reg [10:0]
        baseline_rd_addr;

    wire signed [7:0]
        baseline_rd_data;

    feature_ram #
    (
        .DEPTH      (192),
        .ADDR_WIDTH (11)
    )
    u_baseline_ram
    (
        .clk (
            clk
        ),

        .wr_en (
            baseline_wr_en
        ),

        .wr_addr (
            baseline_wr_addr
        ),

        .wr_data (
            baseline_wr_data
        ),

        .rd_addr (
            baseline_rd_addr
        ),

        .rd_data (
            baseline_rd_data
        )
    );

    // ========================================================================
    //
    // MODEL ROMS
    //
    // Integration version:
    //
    // Keep each Conv's memories independent.
    //
    // After whole-model bit-exact PASS we merge them.
    //
    // ========================================================================


    // ========================================================================
    // OP1
    // ========================================================================

    wire signed [7:0] op1_weight_data;
    wire signed [31:0] op1_bias_data;
    wire signed [31:0] op1_mult_data;
    wire signed [7:0] op1_shift_data;

    weight_rom #
    (
        .DEPTH (
            `OP1_WEIGHT_SIZE
        ),

        .ADDR_WIDTH (
            11
        ),

        .MEM_FILE (
            "op001_weights.mem"
        )
    )
    u_op1_weight
    (
        .addr (
            conv_weight_rd_addr
        ),

        .data (
            op1_weight_data
        )
    );

    bias_rom #
    (
        .DEPTH (
            `OP1_OUTPUT_C
        ),

        .ADDR_WIDTH (
            3
        ),

        .MEM_FILE (
            "op001_bias.mem"
        )
    )
    u_op1_bias
    (
        .addr (
            conv_bias_rd_addr
        ),

        .data (
            op1_bias_data
        )
    );

    qparam_rom #
    (
        .DEPTH (
            `OP1_OUTPUT_C
        ),

        .ADDR_WIDTH (
            3
        ),

        .MULT_FILE (
            "op001_multiplier.mem"
        ),

        .SHIFT_FILE (
            "op001_shift.mem"
        )
    )
    u_op1_qparam
    (
        .addr (
            conv_qparam_rd_addr
        ),

        .multiplier (
            op1_mult_data
        ),

        .shift (
            op1_shift_data
        )
    );


    // ========================================================================
    // OP2
    // ========================================================================

    wire signed [7:0] op2_weight_data;
    wire signed [31:0] op2_bias_data;
    wire signed [31:0] op2_mult_data;
    wire signed [7:0] op2_shift_data;

    weight_rom #
    (
        .DEPTH (
            `OP2_WEIGHT_SIZE
        ),

        .ADDR_WIDTH (
            11
        ),

        .MEM_FILE (
            "op002_weights.mem"
        )
    )
    u_op2_weight
    (
        .addr (
            conv_weight_rd_addr
        ),

        .data (
            op2_weight_data
        )
    );

    bias_rom #
    (
        .DEPTH (
            `OP2_OUTPUT_C
        ),

        .ADDR_WIDTH (
            3
        ),

        .MEM_FILE (
            "op002_bias.mem"
        )
    )
    u_op2_bias
    (
        .addr (
            conv_bias_rd_addr
        ),

        .data (
            op2_bias_data
        )
    );

    qparam_rom #
    (
        .DEPTH (
            `OP2_OUTPUT_C
        ),

        .ADDR_WIDTH (
            3
        ),

        .MULT_FILE (
            "op002_multiplier.mem"
        ),

        .SHIFT_FILE (
            "op002_shift.mem"
        )
    )
    u_op2_qparam
    (
        .addr (
            conv_qparam_rd_addr
        ),

        .multiplier (
            op2_mult_data
        ),

        .shift (
            op2_shift_data
        )
    );


    // ========================================================================
    // OP3
    // ========================================================================

    wire signed [7:0] op3_weight_data;
    wire signed [31:0] op3_bias_data;
    wire signed [31:0] op3_mult_data;
    wire signed [7:0] op3_shift_data;

    weight_rom #
    (
        .DEPTH (
            `OP3_WEIGHT_SIZE
        ),

        .ADDR_WIDTH (
            11
        ),

        .MEM_FILE (
            "op003_weights.mem"
        )
    )
    u_op3_weight
    (
        .addr (
            conv_weight_rd_addr
        ),

        .data (
            op3_weight_data
        )
    );

    bias_rom #
    (
        .DEPTH (
            `OP3_OUTPUT_C
        ),

        .ADDR_WIDTH (
            3
        ),

        .MEM_FILE (
            "op003_bias.mem"
        )
    )
    u_op3_bias
    (
        .addr (
            conv_bias_rd_addr
        ),

        .data (
            op3_bias_data
        )
    );

    qparam_rom #
    (
        .DEPTH (
            `OP3_OUTPUT_C
        ),

        .ADDR_WIDTH (
            3
        ),

        .MULT_FILE (
            "op003_multiplier.mem"
        ),

        .SHIFT_FILE (
            "op003_shift.mem"
        )
    )
    u_op3_qparam
    (
        .addr (
            conv_qparam_rd_addr
        ),

        .multiplier (
            op3_mult_data
        ),

        .shift (
            op3_shift_data
        )
    );


    // ========================================================================
    // OP4
    // ========================================================================

    wire signed [7:0] op4_weight_data;
    wire signed [31:0] op4_bias_data;
    wire signed [31:0] op4_mult_data;
    wire signed [7:0] op4_shift_data;

    weight_rom #
    (
        .DEPTH (
            `OP4_WEIGHT_SIZE
        ),

        .ADDR_WIDTH (
            11
        ),

        .MEM_FILE (
            "op004_weights.mem"
        )
    )
    u_op4_weight
    (
        .addr (
            conv_weight_rd_addr
        ),

        .data (
            op4_weight_data
        )
    );

    bias_rom #
    (
        .DEPTH (
            `OP4_OUTPUT_C
        ),

        .ADDR_WIDTH (
            3
        ),

        .MEM_FILE (
            "op004_bias.mem"
        )
    )
    u_op4_bias
    (
        .addr (
            conv_bias_rd_addr
        ),

        .data (
            op4_bias_data
        )
    );

    qparam_rom #
    (
        .DEPTH (
            `OP4_OUTPUT_C
        ),

        .ADDR_WIDTH (
            3
        ),

        .MULT_FILE (
            "op004_multiplier.mem"
        ),

        .SHIFT_FILE (
            "op004_shift.mem"
        )
    )
    u_op4_qparam
    (
        .addr (
            conv_qparam_rd_addr
        ),

        .multiplier (
            op4_mult_data
        ),

        .shift (
            op4_shift_data
        )
    );


    // ========================================================================
    // OP6
    // ========================================================================

    wire signed [7:0] op6_weight_data;
    wire signed [31:0] op6_bias_data;
    wire signed [31:0] op6_mult_data;
    wire signed [7:0] op6_shift_data;

    weight_rom #
    (
        .DEPTH (
            `OP6_WEIGHT_SIZE
        ),

        .ADDR_WIDTH (
            11
        ),

        .MEM_FILE (
            "op006_weights.mem"
        )
    )
    u_op6_weight
    (
        .addr (
            conv_weight_rd_addr
        ),

        .data (
            op6_weight_data
        )
    );

    bias_rom #
    (
        .DEPTH (
            `OP6_OUTPUT_C
        ),

        .ADDR_WIDTH (
            3
        ),

        .MEM_FILE (
            "op006_bias.mem"
        )
    )
    u_op6_bias
    (
        .addr (
            conv_bias_rd_addr
        ),

        .data (
            op6_bias_data
        )
    );

    qparam_rom #
    (
        .DEPTH (
            `OP6_OUTPUT_C
        ),

        .ADDR_WIDTH (
            3
        ),

        .MULT_FILE (
            "op006_multiplier.mem"
        ),

        .SHIFT_FILE (
            "op006_shift.mem"
        )
    )
    u_op6_qparam
    (
        .addr (
            conv_qparam_rd_addr
        ),

        .multiplier (
            op6_mult_data
        ),

        .shift (
            op6_shift_data
        )
    );


    // ========================================================================
    // OP7
    // ========================================================================

    wire signed [7:0] op7_weight_data;
    wire signed [31:0] op7_bias_data;
    wire signed [31:0] op7_mult_data;
    wire signed [7:0] op7_shift_data;

    weight_rom #
    (
        .DEPTH (
            `OP7_WEIGHT_SIZE
        ),

        .ADDR_WIDTH (
            11
        ),

        .MEM_FILE (
            "op007_weights.mem"
        )
    )
    u_op7_weight
    (
        .addr (
            conv_weight_rd_addr
        ),

        .data (
            op7_weight_data
        )
    );

    bias_rom #
    (
        .DEPTH (
            `OP7_OUTPUT_C
        ),

        .ADDR_WIDTH (
            3
        ),

        .MEM_FILE (
            "op007_bias.mem"
        )
    )
    u_op7_bias
    (
        .addr (
            conv_bias_rd_addr
        ),

        .data (
            op7_bias_data
        )
    );

    qparam_rom #
    (
        .DEPTH (
            `OP7_OUTPUT_C
        ),

        .ADDR_WIDTH (
            3
        ),

        .MULT_FILE (
            "op007_multiplier.mem"
        ),

        .SHIFT_FILE (
            "op007_shift.mem"
        )
    )
    u_op7_qparam
    (
        .addr (
            conv_qparam_rd_addr
        ),

        .multiplier (
            op7_mult_data
        ),

        .shift (
            op7_shift_data
        )
    );


    // ========================================================================
    // Conv ROM Data Mux
    // ========================================================================

    always @(*) begin

        conv_weight_rd_data =
            8'sd0;

        conv_bias_rd_data =
            32'sd0;

        conv_qparam_multiplier =
            32'sd0;

        conv_qparam_shift =
            8'sd0;

        case (current_conv_op)

            4'd1:
            begin
                conv_weight_rd_data =
                    op1_weight_data;

                conv_bias_rd_data =
                    op1_bias_data;

                conv_qparam_multiplier =
                    op1_mult_data;

                conv_qparam_shift =
                    op1_shift_data;
            end

            4'd2:
            begin
                conv_weight_rd_data =
                    op2_weight_data;

                conv_bias_rd_data =
                    op2_bias_data;

                conv_qparam_multiplier =
                    op2_mult_data;

                conv_qparam_shift =
                    op2_shift_data;
            end

            4'd3:
            begin
                conv_weight_rd_data =
                    op3_weight_data;

                conv_bias_rd_data =
                    op3_bias_data;

                conv_qparam_multiplier =
                    op3_mult_data;

                conv_qparam_shift =
                    op3_shift_data;
            end

            4'd4:
            begin
                conv_weight_rd_data =
                    op4_weight_data;

                conv_bias_rd_data =
                    op4_bias_data;

                conv_qparam_multiplier =
                    op4_mult_data;

                conv_qparam_shift =
                    op4_shift_data;
            end

            4'd6:
            begin
                conv_weight_rd_data =
                    op6_weight_data;

                conv_bias_rd_data =
                    op6_bias_data;

                conv_qparam_multiplier =
                    op6_mult_data;

                conv_qparam_shift =
                    op6_shift_data;
            end

            4'd7:
            begin
                conv_weight_rd_data =
                    op7_weight_data;

                conv_bias_rd_data =
                    op7_bias_data;

                conv_qparam_multiplier =
                    op7_mult_data;

                conv_qparam_shift =
                    op7_shift_data;
            end

        endcase

    end


    // ========================================================================
    // Conv Configuration Mux
    // ========================================================================

    always @(*) begin

        conv_cfg_height =
            8'd8;

        conv_cfg_width =
            8'd24;

        conv_cfg_input_channels =
            4'd1;

        conv_cfg_output_channels =
            4'd1;

        conv_cfg_kernel_h =
            3'd1;

        conv_cfg_kernel_w =
            3'd1;

        conv_cfg_input_zp =
            8'sd0;

        conv_cfg_output_zp =
            32'sd0;

        conv_cfg_act_min =
            -32'sd128;

        conv_cfg_act_max =
            32'sd127;


        case (current_conv_op)

            // ------------------------------------------------
            // OP1
            // ------------------------------------------------

            4'd1:
            begin

                conv_cfg_height =
                    `OP1_INPUT_H;

                conv_cfg_width =
                    `OP1_INPUT_W;

                conv_cfg_input_channels =
                    `OP1_INPUT_C;

                conv_cfg_output_channels =
                    `OP1_OUTPUT_C;

                conv_cfg_kernel_h =
                    `OP1_KERNEL_H;

                conv_cfg_kernel_w =
                    `OP1_KERNEL_W;

                conv_cfg_input_zp =
                    `OP1_INPUT_ZP;

                conv_cfg_output_zp =
                    `OP1_OUTPUT_ZP;

                conv_cfg_act_min =
                    `OP1_ACT_MIN;

                conv_cfg_act_max =
                    `OP1_ACT_MAX;

            end


            // ------------------------------------------------
            // OP2
            // ------------------------------------------------

            4'd2:
            begin

                conv_cfg_height =
                    `OP2_INPUT_H;

                conv_cfg_width =
                    `OP2_INPUT_W;

                conv_cfg_input_channels =
                    `OP2_INPUT_C;

                conv_cfg_output_channels =
                    `OP2_OUTPUT_C;

                conv_cfg_kernel_h =
                    `OP2_KERNEL_H;

                conv_cfg_kernel_w =
                    `OP2_KERNEL_W;

                conv_cfg_input_zp =
                    `OP2_INPUT_ZP;

                conv_cfg_output_zp =
                    `OP2_OUTPUT_ZP;

                conv_cfg_act_min =
                    `OP2_ACT_MIN;

                conv_cfg_act_max =
                    `OP2_ACT_MAX;

            end


            // ------------------------------------------------
            // OP3
            // ------------------------------------------------

            4'd3:
            begin

                conv_cfg_height =
                    `OP3_INPUT_H;

                conv_cfg_width =
                    `OP3_INPUT_W;

                conv_cfg_input_channels =
                    `OP3_INPUT_C;

                conv_cfg_output_channels =
                    `OP3_OUTPUT_C;

                conv_cfg_kernel_h =
                    `OP3_KERNEL_H;

                conv_cfg_kernel_w =
                    `OP3_KERNEL_W;

                conv_cfg_input_zp =
                    `OP3_INPUT_ZP;

                conv_cfg_output_zp =
                    `OP3_OUTPUT_ZP;

                conv_cfg_act_min =
                    `OP3_ACT_MIN;

                conv_cfg_act_max =
                    `OP3_ACT_MAX;

            end


            // ------------------------------------------------
            // OP4
            // ------------------------------------------------

            4'd4:
            begin

                conv_cfg_height =
                    `OP4_INPUT_H;

                conv_cfg_width =
                    `OP4_INPUT_W;

                conv_cfg_input_channels =
                    `OP4_INPUT_C;

                conv_cfg_output_channels =
                    `OP4_OUTPUT_C;

                conv_cfg_kernel_h =
                    `OP4_KERNEL_H;

                conv_cfg_kernel_w =
                    `OP4_KERNEL_W;

                conv_cfg_input_zp =
                    `OP4_INPUT_ZP;

                conv_cfg_output_zp =
                    `OP4_OUTPUT_ZP;

                conv_cfg_act_min =
                    `OP4_ACT_MIN;

                conv_cfg_act_max =
                    `OP4_ACT_MAX;

            end


            // ------------------------------------------------
            // OP6
            // ------------------------------------------------

            4'd6:
            begin

                conv_cfg_height =
                    `OP6_INPUT_H;

                conv_cfg_width =
                    `OP6_INPUT_W;

                conv_cfg_input_channels =
                    `OP6_INPUT_C;

                conv_cfg_output_channels =
                    `OP6_OUTPUT_C;

                conv_cfg_kernel_h =
                    `OP6_KERNEL_H;

                conv_cfg_kernel_w =
                    `OP6_KERNEL_W;

                conv_cfg_input_zp =
                    `OP6_INPUT_ZP;

                conv_cfg_output_zp =
                    `OP6_OUTPUT_ZP;

                conv_cfg_act_min =
                    `OP6_ACT_MIN;

                conv_cfg_act_max =
                    `OP6_ACT_MAX;

            end


            // ------------------------------------------------
            // OP7
            // ------------------------------------------------

            4'd7:
            begin

                conv_cfg_height =
                    `OP7_INPUT_H;

                conv_cfg_width =
                    `OP7_INPUT_W;

                conv_cfg_input_channels =
                    `OP7_INPUT_C;

                conv_cfg_output_channels =
                    `OP7_OUTPUT_C;

                conv_cfg_kernel_h =
                    `OP7_KERNEL_H;

                conv_cfg_kernel_w =
                    `OP7_KERNEL_W;

                conv_cfg_input_zp =
                    `OP7_INPUT_ZP;

                conv_cfg_output_zp =
                    `OP7_OUTPUT_ZP;

                conv_cfg_act_min =
                    `OP7_ACT_MIN;

                conv_cfg_act_max =
                    `OP7_ACT_MAX;

            end

        endcase

    end


    // ========================================================================
    // Shared Conv Engine
    // ========================================================================

    conv_engine
    u_conv_engine
    (
        .clk (
            clk
        ),

        .resetn (
            resetn
        ),

        .start (
            conv_start
        ),

        .busy (
            conv_busy
        ),

        .done (
            conv_done
        ),

        .cycle_count (
            conv_cycle_count
        ),

        .cfg_height (
            conv_cfg_height
        ),

        .cfg_width (
            conv_cfg_width
        ),

        .cfg_input_channels (
            conv_cfg_input_channels
        ),

        .cfg_output_channels (
            conv_cfg_output_channels
        ),

        .cfg_kernel_h (
            conv_cfg_kernel_h
        ),

        .cfg_kernel_w (
            conv_cfg_kernel_w
        ),

        .cfg_input_zero_point (
            conv_cfg_input_zp
        ),

        .cfg_output_zero_point (
            conv_cfg_output_zp
        ),

        .cfg_activation_min (
            conv_cfg_act_min
        ),

        .cfg_activation_max (
            conv_cfg_act_max
        ),

        .input_rd_addr (
            conv_input_rd_addr
        ),

        .input_rd_data (
            conv_input_rd_data
        ),

        .weight_rd_addr (
            conv_weight_rd_addr
        ),

        .weight_rd_data (
            conv_weight_rd_data
        ),

        .bias_rd_addr (
            conv_bias_rd_addr
        ),

        .bias_rd_data (
            conv_bias_rd_data
        ),

        .qparam_rd_addr (
            conv_qparam_rd_addr
        ),

        .qparam_multiplier (
            conv_qparam_multiplier
        ),

        .qparam_shift (
            conv_qparam_shift
        ),

        .output_wr_en (
            conv_output_wr_en
        ),

        .output_wr_addr (
            conv_output_wr_addr
        ),

        .output_wr_data (
            conv_output_wr_data
        )
    );


    // ========================================================================
    // ADD Configuration
    //
    // OP5 / OP8
    // ========================================================================

    always @(*) begin

        add_element_count =
            11'd0;

        add_cfg_a_zp =
            32'sd0;

        add_cfg_b_zp =
            32'sd0;

        add_cfg_a_mult =
            32'sd0;

        add_cfg_a_shift =
            8'sd0;

        add_cfg_b_mult =
            32'sd0;

        add_cfg_b_shift =
            8'sd0;

        add_cfg_out_mult =
            32'sd0;

        add_cfg_out_shift =
            8'sd0;

        add_cfg_out_zp =
            32'sd0;

        add_cfg_act_min =
            -32'sd128;

        add_cfg_act_max =
            32'sd127;


        if (
            state == S_START_OP5
            ||
            state == S_WAIT_OP5
        ) begin

            add_element_count =
                `OP5_ELEMENTS;

            add_cfg_a_zp =
                `OP5_A_ZP;

            add_cfg_b_zp =
                `OP5_B_ZP;

            add_cfg_a_mult =
                `OP5_A_MULT;

            add_cfg_a_shift =
                `OP5_A_SHIFT;

            add_cfg_b_mult =
                `OP5_B_MULT;

            add_cfg_b_shift =
                `OP5_B_SHIFT;

            add_cfg_out_mult =
                `OP5_OUT_MULT;

            add_cfg_out_shift =
                `OP5_OUT_SHIFT;

            add_cfg_out_zp =
                `OP5_OUT_ZP;

            add_cfg_act_min =
                `OP5_ACT_MIN;

            add_cfg_act_max =
                `OP5_ACT_MAX;

        end
        else if (
            state == S_START_OP8
            ||
            state == S_WAIT_OP8
        ) begin

            add_element_count =
                `OP8_ELEMENTS;

            add_cfg_a_zp =
                `OP8_A_ZP;

            add_cfg_b_zp =
                `OP8_B_ZP;

            add_cfg_a_mult =
                `OP8_A_MULT;

            add_cfg_a_shift =
                `OP8_A_SHIFT;

            add_cfg_b_mult =
                `OP8_B_MULT;

            add_cfg_b_shift =
                `OP8_B_SHIFT;

            add_cfg_out_mult =
                `OP8_OUT_MULT;

            add_cfg_out_shift =
                `OP8_OUT_SHIFT;

            add_cfg_out_zp =
                `OP8_OUT_ZP;

            add_cfg_act_min =
                `OP8_ACT_MIN;

            add_cfg_act_max =
                `OP8_ACT_MAX;

        end

    end


    // ========================================================================
    // ADD Engine
    // ========================================================================

    quantized_add_engine
    u_add_engine
    (
        .clk (
            clk
        ),

        .resetn (
            resetn
        ),

        .start (
            add_start
        ),

        .element_count (
            add_element_count
        ),

        .busy (
            add_busy
        ),

        .done (
            add_done
        ),

        .cycle_count (
            add_cycle_count
        ),

        .cfg_a_zero_point (
            add_cfg_a_zp
        ),

        .cfg_b_zero_point (
            add_cfg_b_zp
        ),

        .cfg_a_multiplier (
            add_cfg_a_mult
        ),

        .cfg_a_shift (
            add_cfg_a_shift
        ),

        .cfg_b_multiplier (
            add_cfg_b_mult
        ),

        .cfg_b_shift (
            add_cfg_b_shift
        ),

        .cfg_output_multiplier (
            add_cfg_out_mult
        ),

        .cfg_output_shift (
            add_cfg_out_shift
        ),

        .cfg_output_zero_point (
            add_cfg_out_zp
        ),

        .cfg_activation_min (
            add_cfg_act_min
        ),

        .cfg_activation_max (
            add_cfg_act_max
        ),

        .a_rd_addr (
            add_a_rd_addr
        ),

        .a_rd_data (
            add_a_rd_data
        ),

        .b_rd_addr (
            add_b_rd_addr
        ),

        .b_rd_data (
            add_b_rd_data
        ),

        .output_wr_en (
            add_output_wr_en
        ),

        .output_wr_addr (
            add_output_wr_addr
        ),

        .output_wr_data (
            add_output_wr_data
        )
    );


    // ========================================================================
    // Final Output Engine
    // ========================================================================

    final_output_engine
    u_final_engine
    (
        .clk (
            clk
        ),

        .resetn (
            resetn
        ),

        .start (
            final_start
        ),

        .busy (
            final_busy
        ),

        .done (
            final_done
        ),

        .cycle_count (
            final_cycle_count
        ),

        .input_rd_addr (
            final_input_rd_addr
        ),

        .input_rd_data (
            final_input_rd_data
        ),

        .output_wr_en (
            final_output_wr_en
        ),

        .output_wr_addr (
            final_output_wr_addr
        ),

        .output_wr_data (
            final_output_wr_data
        )
    );


    // ========================================================================
    //
    // RAM READ ROUTING
    //
    // ========================================================================

    always @(*) begin

        feature_a_rd_addr =
            11'd0;

        feature_b_rd_addr =
            11'd0;

        residual_rd_addr =
            11'd0;

        baseline_rd_addr =
            11'd0;

        conv_input_rd_data =
            8'sd0;

        add_a_rd_data =
            8'sd0;

        add_b_rd_data =
            8'sd0;

        final_input_rd_data =
            8'sd0;


        // ====================================================
        // Conv Input Routing
        // ====================================================

        case (current_conv_op)

            // OP1 reads original A
            4'd1:
            begin

                feature_a_rd_addr =
                    conv_input_rd_addr;

                conv_input_rd_data =
                    feature_a_rd_data;

            end

            // OP2 reads original A
            4'd2:
            begin

                feature_a_rd_addr =
                    conv_input_rd_addr;

                conv_input_rd_data =
                    feature_a_rd_data;

            end

            // OP3 reads B
            4'd3:
            begin

                feature_b_rd_addr =
                    conv_input_rd_addr;

                conv_input_rd_data =
                    feature_b_rd_data;

            end

            // OP4 reads A
            4'd4:
            begin

                feature_a_rd_addr =
                    conv_input_rd_addr;

                conv_input_rd_data =
                    feature_a_rd_data;

            end

            // OP6 reads A
            4'd6:
            begin

                feature_a_rd_addr =
                    conv_input_rd_addr;

                conv_input_rd_data =
                    feature_a_rd_data;

            end

            // OP7 reads B
            4'd7:
            begin

                feature_b_rd_addr =
                    conv_input_rd_addr;

                conv_input_rd_data =
                    feature_b_rd_data;

            end

        endcase


        // ====================================================
        // OP5 ADD
        //
        // A = OP2 residual
        // B = OP4 output
        // ====================================================

        if (
            state == S_START_OP5
            ||
            state == S_WAIT_OP5
        ) begin

            residual_rd_addr =
                add_a_rd_addr;

            feature_b_rd_addr =
                add_b_rd_addr;

            add_a_rd_data =
                residual_rd_data;

            add_b_rd_data =
                feature_b_rd_data;

        end


        // ====================================================
        // OP8 ADD
        //
        // A = baseline
        // B = OP7 correction stored in Feature A
        // ====================================================

        if (
            state == S_START_OP8
            ||
            state == S_WAIT_OP8
        ) begin

            baseline_rd_addr =
                add_a_rd_addr;

            feature_a_rd_addr =
                add_b_rd_addr;

            add_a_rd_data =
                baseline_rd_data;

            add_b_rd_data =
                feature_a_rd_data;

        end


        // ====================================================
        // Final Engine
        //
        // OP8 output is stored in Feature B [0..191].
        // ====================================================

        if (
            state == S_START_FINAL
            ||
            state == S_WAIT_FINAL
        ) begin

            feature_b_rd_addr =
                {
                    3'd0,
                    final_input_rd_addr
                };

            final_input_rd_data =
                feature_b_rd_data;

        end

    end


    // ========================================================================
    //
    // RAM WRITE ROUTING
    //
    // ========================================================================

    always @(*) begin

        // ====================================================
        // Defaults
        // ====================================================

        feature_a_wr_en =
            1'b0;

        feature_a_wr_addr =
            11'd0;

        feature_a_wr_data =
            8'sd0;


        feature_b_wr_en =
            1'b0;

        feature_b_wr_addr =
            11'd0;

        feature_b_wr_data =
            8'sd0;


        residual_wr_en =
            1'b0;

        residual_wr_addr =
            11'd0;

        residual_wr_data =
            8'sd0;


        baseline_wr_en =
            1'b0;

        baseline_wr_addr =
            11'd0;

        baseline_wr_data =
            8'sd0;


        // ====================================================
        // External input load
        //
        // Only allow while controller idle.
        // ====================================================

        if (
            state == S_IDLE
            &&
            !busy
            &&
            input_wr_en
        ) begin

            feature_a_wr_en =
                1'b1;

            feature_a_wr_addr =
                input_wr_addr;

            feature_a_wr_data =
                input_wr_data;

        end


        // ====================================================
        // OP1 output -> Baseline RAM
        // ====================================================

        if (
            current_conv_op == 4'd1
            &&
            conv_output_wr_en
        ) begin

            baseline_wr_en =
                1'b1;

            baseline_wr_addr =
                conv_output_wr_addr;

            baseline_wr_data =
                conv_output_wr_data;

        end


        // ====================================================
        // OP2 output
        //
        // Feature B + Residual simultaneously
        // ====================================================

        if (
            current_conv_op == 4'd2
            &&
            conv_output_wr_en
        ) begin

            feature_b_wr_en =
                1'b1;

            feature_b_wr_addr =
                conv_output_wr_addr;

            feature_b_wr_data =
                conv_output_wr_data;


            residual_wr_en =
                1'b1;

            residual_wr_addr =
                conv_output_wr_addr;

            residual_wr_data =
                conv_output_wr_data;

        end


        // ====================================================
        // OP3 output -> Feature A
        // ====================================================

        if (
            current_conv_op == 4'd3
            &&
            conv_output_wr_en
        ) begin

            feature_a_wr_en =
                1'b1;

            feature_a_wr_addr =
                conv_output_wr_addr;

            feature_a_wr_data =
                conv_output_wr_data;

        end


        // ====================================================
        // OP4 output -> Feature B
        // ====================================================

        if (
            current_conv_op == 4'd4
            &&
            conv_output_wr_en
        ) begin

            feature_b_wr_en =
                1'b1;

            feature_b_wr_addr =
                conv_output_wr_addr;

            feature_b_wr_data =
                conv_output_wr_data;

        end


        // ====================================================
        // OP5 ADD output -> Feature A
        // ====================================================

        if (
            (
                state == S_START_OP5
                ||
                state == S_WAIT_OP5
            )
            &&
            add_output_wr_en
        ) begin

            feature_a_wr_en =
                1'b1;

            feature_a_wr_addr =
                add_output_wr_addr;

            feature_a_wr_data =
                add_output_wr_data;

        end


        // ====================================================
        // OP6 output -> Feature B
        // ====================================================

        if (
            current_conv_op == 4'd6
            &&
            conv_output_wr_en
        ) begin

            feature_b_wr_en =
                1'b1;

            feature_b_wr_addr =
                conv_output_wr_addr;

            feature_b_wr_data =
                conv_output_wr_data;

        end


        // ====================================================
        // OP7 output -> Feature A first 192 bytes
        // ====================================================

        if (
            current_conv_op == 4'd7
            &&
            conv_output_wr_en
        ) begin

            feature_a_wr_en =
                1'b1;

            feature_a_wr_addr =
                conv_output_wr_addr;

            feature_a_wr_data =
                conv_output_wr_data;

        end


        // ====================================================
        // OP8 ADD output -> Feature B first 192 bytes
        // ====================================================

        if (
            (
                state == S_START_OP8
                ||
                state == S_WAIT_OP8
            )
            &&
            add_output_wr_en
        ) begin

            feature_b_wr_en =
                1'b1;

            feature_b_wr_addr =
                add_output_wr_addr;

            feature_b_wr_data =
                add_output_wr_data;

        end

    end



    // ========================================================================
    // CNN Input-Load Debug Capture
    //
    // Observe the exact 576 INT8 samples written into Feature A while
    // cnn_controller is IDLE, before OP1 starts.
    // ========================================================================

    always @(posedge clk) begin

        if (!resetn) begin

            debug_input_last_data <=
                8'sd0;

            debug_input_write_count <=
                32'd0;

            debug_input_zp_count <=
                32'd0;

            debug_input_min <=
                8'sd127;

            debug_input_max <=
                -8'sd128;

        end
        else begin

            if (
                state == S_IDLE
                &&
                !busy
                &&
                input_wr_en
            ) begin

                if (
                    debug_input_write_count
                    ==
                    32'd0
                ) begin

                    debug_input_min <=
                        input_wr_data;

                    debug_input_max <=
                        input_wr_data;

                end
                else begin

                    if (
                        input_wr_data
                        <=
                        debug_input_min
                    ) begin

                        debug_input_min <=
                            input_wr_data;

                    end

                    if (
                        input_wr_data
                        >=
                        debug_input_max
                    ) begin

                        debug_input_max <=
                            input_wr_data;

                    end

                end

                debug_input_last_data <=
                    input_wr_data;

                debug_input_write_count <=
                    debug_input_write_count
                    +
                    1'b1;

                if (
                    input_wr_data
                    ==
                    `OP1_INPUT_ZP
                ) begin

                    debug_input_zp_count <=
                        debug_input_zp_count
                        +
                        1'b1;

                end

            end

            // Clear only when a new CNN execution actually begins.
            if (
                state == S_START_OP1
            ) begin

                // Keep captured values readable during/after inference.
                // No clear here by design.
            end

        end

    end


    // ========================================================================
    // OP1 / OP7 Debug Capture
    // ========================================================================

    always @(posedge clk) begin

        if (!resetn) begin

            debug_op1_last_output <=
                8'sd0;

            debug_op1_write_count <=
                32'd0;

            debug_op1_zp_count <=
                32'd0;

            debug_op7_last_output <=
                8'sd0;

            debug_op7_write_count <=
                32'd0;

            debug_op7_zp_count <=
                32'd0;

        end
        else begin

            if (state == S_START_OP1) begin

                debug_op1_last_output <=
                    8'sd0;

                debug_op1_write_count <=
                    32'd0;

                debug_op1_zp_count <=
                    32'd0;

            end
            else if (
                current_conv_op == 4'd1
                &&
                conv_output_wr_en
            ) begin

                debug_op1_last_output <=
                    conv_output_wr_data;

                debug_op1_write_count <=
                    debug_op1_write_count
                    +
                    1'b1;

                if (
                    conv_output_wr_data
                    ==
                    `OP1_OUTPUT_ZP
                ) begin

                    debug_op1_zp_count <=
                        debug_op1_zp_count
                        +
                        1'b1;

                end

            end


            if (state == S_START_OP7) begin

                debug_op7_last_output <=
                    8'sd0;

                debug_op7_write_count <=
                    32'd0;

                debug_op7_zp_count <=
                    32'd0;

            end
            else if (
                current_conv_op == 4'd7
                &&
                conv_output_wr_en
            ) begin

                debug_op7_last_output <=
                    conv_output_wr_data;

                debug_op7_write_count <=
                    debug_op7_write_count
                    +
                    1'b1;

                if (
                    conv_output_wr_data
                    ==
                    `OP7_OUTPUT_ZP
                ) begin

                    debug_op7_zp_count <=
                        debug_op7_zp_count
                        +
                        1'b1;

                end

            end

        end

    end


    // ========================================================================
    // OP8 Debug Capture
    //
    // Capture the exact values on the OP8 add-engine write event.
    // add_output_wr_data is the INT8 value written into Feature B.
    // ========================================================================

    always @(posedge clk) begin

        if (!resetn) begin

            debug_op8_last_a <=
                8'sd0;

            debug_op8_last_b <=
                8'sd0;

            debug_op8_last_output <=
                8'sd0;

            debug_op8_write_count <=
                32'd0;

            debug_op8_minus128_count <=
                32'd0;

        end
        else begin

            if (state == S_START_OP8) begin

                debug_op8_last_a <=
                    8'sd0;

                debug_op8_last_b <=
                    8'sd0;

                debug_op8_last_output <=
                    8'sd0;

                debug_op8_write_count <=
                    32'd0;

                debug_op8_minus128_count <=
                    32'd0;

            end
            else if (
                state == S_WAIT_OP8
                &&
                add_output_wr_en
            ) begin

                debug_op8_last_a <=
                    add_a_rd_data;

                debug_op8_last_b <=
                    add_b_rd_data;

                debug_op8_last_output <=
                    add_output_wr_data;

                debug_op8_write_count <=
                    debug_op8_write_count
                    +
                    1'b1;

                if (
                    add_output_wr_data
                    ==
                    -8'sd128
                ) begin

                    debug_op8_minus128_count <=
                        debug_op8_minus128_count
                        +
                        1'b1;

                end

            end

        end

    end


    // ========================================================================
    //
    // CONTROLLER FSM
    //
    // ========================================================================

    always @(posedge clk) begin

        if (!resetn) begin

            state <=
                S_IDLE;

            current_conv_op <=
                4'd0;

            busy <=
                1'b0;

            done <=
                1'b0;

            cycle_count <=
                32'd0;

            conv_start <=
                1'b0;

            add_start <=
                1'b0;

            final_start <=
                1'b0;

        end
        else begin

            // =================================================
            // One-cycle pulses
            // =================================================

            done <=
                1'b0;

            conv_start <=
                1'b0;

            add_start <=
                1'b0;

            final_start <=
                1'b0;


            // =================================================
            // Total CNN cycle counter
            // =================================================

            if (busy) begin

                cycle_count <=
                    cycle_count + 1'b1;

            end


            case (state)

                // =================================================
                // IDLE
                // =================================================

                S_IDLE:
                begin

                    busy <=
                        1'b0;

                    current_conv_op <=
                        4'd0;

                    if (start) begin

                        busy <=
                            1'b1;

                        cycle_count <=
                            32'd0;

                        state <=
                            S_START_OP1;

                    end

                end


                // =================================================
                // OP1
                // =================================================

                S_START_OP1:
                begin

                    current_conv_op <=
                        4'd1;

                    conv_start <=
                        1'b1;

                    state <=
                        S_WAIT_OP1;

                end


                S_WAIT_OP1:
                begin

                    if (conv_done) begin

                        state <=
                            S_START_OP2;

                    end

                end


                // =================================================
                // OP2
                // =================================================

                S_START_OP2:
                begin

                    current_conv_op <=
                        4'd2;

                    conv_start <=
                        1'b1;

                    state <=
                        S_WAIT_OP2;

                end


                S_WAIT_OP2:
                begin

                    if (conv_done) begin

                        state <=
                            S_START_OP3;

                    end

                end


                // =================================================
                // OP3
                // =================================================

                S_START_OP3:
                begin

                    current_conv_op <=
                        4'd3;

                    conv_start <=
                        1'b1;

                    state <=
                        S_WAIT_OP3;

                end


                S_WAIT_OP3:
                begin

                    if (conv_done) begin

                        state <=
                            S_START_OP4;

                    end

                end


                // =================================================
                // OP4
                // =================================================

                S_START_OP4:
                begin

                    current_conv_op <=
                        4'd4;

                    conv_start <=
                        1'b1;

                    state <=
                        S_WAIT_OP4;

                end


                S_WAIT_OP4:
                begin

                    if (conv_done) begin

                        current_conv_op <=
                            4'd0;

                        state <=
                            S_START_OP5;

                    end

                end


                // =================================================
                // OP5
                // =================================================

                S_START_OP5:
                begin

                    add_start <=
                        1'b1;

                    state <=
                        S_WAIT_OP5;

                end


                S_WAIT_OP5:
                begin

                    if (add_done) begin

                        state <=
                            S_START_OP6;

                    end

                end


                // =================================================
                // OP6
                // =================================================

                S_START_OP6:
                begin

                    current_conv_op <=
                        4'd6;

                    conv_start <=
                        1'b1;

                    state <=
                        S_WAIT_OP6;

                end


                S_WAIT_OP6:
                begin

                    if (conv_done) begin

                        state <=
                            S_START_OP7;

                    end

                end


                // =================================================
                // OP7
                // =================================================

                S_START_OP7:
                begin

                    current_conv_op <=
                        4'd7;

                    conv_start <=
                        1'b1;

                    state <=
                        S_WAIT_OP7;

                end


                S_WAIT_OP7:
                begin

                    if (conv_done) begin

                        current_conv_op <=
                            4'd0;

                        state <=
                            S_START_OP8;

                    end

                end


                // =================================================
                // OP8
                // =================================================

                S_START_OP8:
                begin

                    add_start <=
                        1'b1;

                    state <=
                        S_WAIT_OP8;

                end


                S_WAIT_OP8:
                begin

                    if (add_done) begin

                        state <=
                            S_START_FINAL;

                    end

                end


                // =================================================
                // FINAL
                // =================================================

                S_START_FINAL:
                begin

                    final_start <=
                        1'b1;

                    state <=
                        S_WAIT_FINAL;

                end


                S_WAIT_FINAL:
                begin

                    if (final_done) begin

                        state <=
                            S_DONE;

                    end

                end


                // =================================================
                // DONE
                // =================================================

                S_DONE:
                begin

                    busy <=
                        1'b0;

                    done <=
                        1'b1;

                    state <=
                        S_IDLE;

                end


                // =================================================
                // DEFAULT
                // =================================================

                default:
                begin

                    busy <=
                        1'b0;

                    state <=
                        S_IDLE;

                end

            endcase

        end

    end

endmodule