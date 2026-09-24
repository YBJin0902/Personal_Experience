`ifndef OP004_CONFIG_VH
`define OP004_CONFIG_VH

// res_conv2
// TFLite OP4

`define OP4_INPUT_H 8
`define OP4_INPUT_W 24
`define OP4_INPUT_C 8

`define OP4_OUTPUT_H 8
`define OP4_OUTPUT_W 24
`define OP4_OUTPUT_C 8

`define OP4_KERNEL_H 3
`define OP4_KERNEL_W 3

`define OP4_INPUT_ZP -128
`define OP4_OUTPUT_ZP 7

`define OP4_ACT_MIN -128
`define OP4_ACT_MAX 127

`define OP4_INPUT_SIZE 1536
`define OP4_OUTPUT_SIZE 1536
`define OP4_WEIGHT_SIZE 576

`define OP4_INPUT_TENSOR 17
`define OP4_WEIGHT_TENSOR 7
`define OP4_BIAS_TENSOR 6
`define OP4_OUTPUT_TENSOR 18

`endif
