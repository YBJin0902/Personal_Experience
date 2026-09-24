`ifndef OP006_CONFIG_VH
`define OP006_CONFIG_VH

// conv_reduce
// TFLite OP6

`define OP6_INPUT_H 8
`define OP6_INPUT_W 24
`define OP6_INPUT_C 8

`define OP6_OUTPUT_H 8
`define OP6_OUTPUT_W 24
`define OP6_OUTPUT_C 4

`define OP6_KERNEL_H 3
`define OP6_KERNEL_W 3

`define OP6_INPUT_ZP -128
`define OP6_OUTPUT_ZP -128

`define OP6_ACT_MIN -128
`define OP6_ACT_MAX 127

`define OP6_INPUT_SIZE 1536
`define OP6_OUTPUT_SIZE 768
`define OP6_WEIGHT_SIZE 288

`define OP6_INPUT_TENSOR 19
`define OP6_WEIGHT_TENSOR 5
`define OP6_BIAS_TENSOR 4
`define OP6_OUTPUT_TENSOR 20

`endif
