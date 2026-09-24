`ifndef OP001_CONFIG_VH
`define OP001_CONFIG_VH

// baseline
// TFLite OP1

`define OP1_INPUT_H 8
`define OP1_INPUT_W 24
`define OP1_INPUT_C 3

`define OP1_OUTPUT_H 8
`define OP1_OUTPUT_W 24
`define OP1_OUTPUT_C 1

`define OP1_KERNEL_H 1
`define OP1_KERNEL_W 1

`define OP1_INPUT_ZP -128
`define OP1_OUTPUT_ZP -128

`define OP1_ACT_MIN -128
`define OP1_ACT_MAX 127

`define OP1_INPUT_SIZE 576
`define OP1_OUTPUT_SIZE 192
`define OP1_WEIGHT_SIZE 3

`define OP1_INPUT_TENSOR 14
`define OP1_WEIGHT_TENSOR 13
`define OP1_BIAS_TENSOR 12
`define OP1_OUTPUT_TENSOR 15

`endif
