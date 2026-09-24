`ifndef OP003_CONFIG_VH
`define OP003_CONFIG_VH

// res_conv1
// TFLite OP3

`define OP3_INPUT_H 8
`define OP3_INPUT_W 24
`define OP3_INPUT_C 8

`define OP3_OUTPUT_H 8
`define OP3_OUTPUT_W 24
`define OP3_OUTPUT_C 8

`define OP3_KERNEL_H 3
`define OP3_KERNEL_W 3

`define OP3_INPUT_ZP -128
`define OP3_OUTPUT_ZP -128

`define OP3_ACT_MIN -128
`define OP3_ACT_MAX 127

`define OP3_INPUT_SIZE 1536
`define OP3_OUTPUT_SIZE 1536
`define OP3_WEIGHT_SIZE 576

`define OP3_INPUT_TENSOR 16
`define OP3_WEIGHT_TENSOR 9
`define OP3_BIAS_TENSOR 8
`define OP3_OUTPUT_TENSOR 17

`endif
