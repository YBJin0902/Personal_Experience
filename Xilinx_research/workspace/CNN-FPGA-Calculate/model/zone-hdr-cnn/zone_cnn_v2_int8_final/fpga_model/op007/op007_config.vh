`ifndef OP007_CONFIG_VH
`define OP007_CONFIG_VH

// correction
// TFLite OP7

`define OP7_INPUT_H 8
`define OP7_INPUT_W 24
`define OP7_INPUT_C 4

`define OP7_OUTPUT_H 8
`define OP7_OUTPUT_W 24
`define OP7_OUTPUT_C 1

`define OP7_KERNEL_H 1
`define OP7_KERNEL_W 1

`define OP7_INPUT_ZP -128
`define OP7_OUTPUT_ZP -17

`define OP7_ACT_MIN -128
`define OP7_ACT_MAX 127

`define OP7_INPUT_SIZE 768
`define OP7_OUTPUT_SIZE 192
`define OP7_WEIGHT_SIZE 4

`define OP7_INPUT_TENSOR 20
`define OP7_WEIGHT_TENSOR 3
`define OP7_BIAS_TENSOR 2
`define OP7_OUTPUT_TENSOR 21

`endif
