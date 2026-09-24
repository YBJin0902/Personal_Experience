`ifndef MODEL_PARAMS_VH
`define MODEL_PARAMS_VH

// ============================================================
// Adaptive Zone
// ============================================================

`define GRID_WIDTH      24
`define GRID_HEIGHT      8
`define NUM_ZONES      192

// ============================================================
// CNN
// ============================================================

`define CNN_INPUT_C      3

`define CNN_MAX_C        8

`define CNN_OUTPUT_C     1

// ============================================================
// CNN tensor dimensions
// ============================================================

`define CNN_WIDTH       24
`define CNN_HEIGHT       8

// Maximum feature elements
//
// 8 × 24 × 8
//
`define FEATURE_SIZE  1536

// ============================================================
// Data width
// ============================================================

`define ACT_WIDTH        8
`define WEIGHT_WIDTH     8
`define BIAS_WIDTH      32
`define ACC_WIDTH       32

// ============================================================
// MAC parallelism
// ============================================================

`define MAC_PARALLEL     8

// ============================================================
// Layer IDs
// ============================================================

`define LAYER_BASELINE       0
`define LAYER_CONV1          1
`define LAYER_RES_CONV1      2
`define LAYER_RES_CONV2      3
`define LAYER_RES_ADD        4
`define LAYER_REDUCE         5
`define LAYER_CORRECTION     6
`define LAYER_FINAL_ADD      7
`define LAYER_FINAL_CLAMP    8

`endif