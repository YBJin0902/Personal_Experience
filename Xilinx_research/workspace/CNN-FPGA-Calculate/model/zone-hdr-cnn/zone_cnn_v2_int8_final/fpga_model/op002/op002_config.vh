`ifndef OP002_CONFIG_VH
`define OP002_CONFIG_VH

// conv1
// TFLite OP2

`define OP2_INPUT_H 8
`define OP2_INPUT_W 24
`define OP2_INPUT_C 3

`define OP2_OUTPUT_H 8
`define OP2_OUTPUT_W 24
`define OP2_OUTPUT_C 8

`define OP2_KERNEL_H 3
`define OP2_KERNEL_W 3

`define OP2_INPUT_ZP -128
`define OP2_OUTPUT_ZP -128

`define OP2_ACT_MIN -128
`define OP2_ACT_MAX 127

`define OP2_INPUT_SIZE 576
`define OP2_OUTPUT_SIZE 1536
`define OP2_WEIGHT_SIZE 216

`define OP2_INPUT_TENSOR 14
`define OP2_WEIGHT_TENSOR 11
`define OP2_BIAS_TENSOR 10
`define OP2_OUTPUT_TENSOR 16

`endif
