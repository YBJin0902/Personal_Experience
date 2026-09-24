module axis_rgb_receiver
(
    input  wire        aclk,
    input  wire        aresetn,

    input  wire        enable,

    input  wire [31:0] s_axis_tdata,
    input  wire        s_axis_tvalid,
    output wire        s_axis_tready,
    input  wire        s_axis_tlast,

    output reg         pixel_valid,

    output reg  [7:0]  pixel_r,
    output reg  [7:0]  pixel_g,
    output reg  [7:0]  pixel_b,

    output reg         frame_last
);

    // ========================================================
    // AXI4-Stream Ready
    // ========================================================

    assign s_axis_tready = enable;

    // ========================================================
    // AXI Stream Handshake
    //
    // A pixel is transferred only when:
    //
    // TVALID = 1
    // TREADY = 1
    // ========================================================

    wire axis_transfer;

    assign axis_transfer =
        s_axis_tvalid &&
        enable;

    // ========================================================
    // RGB Receiver
    // ========================================================

    always @(posedge aclk) begin

        if (!aresetn) begin

            pixel_valid <= 1'b0;

            pixel_r <= 8'd0;
            pixel_g <= 8'd0;
            pixel_b <= 8'd0;

            frame_last <= 1'b0;

        end
        else begin

            // ------------------------------------------------
            // Default:
            //
            // pixel_valid / frame_last are one-clock pulses.
            // ------------------------------------------------

            pixel_valid <= 1'b0;
            frame_last  <= 1'b0;

            if (axis_transfer) begin

                // --------------------------------------------
                // AXI RGB888
                //
                // TDATA[31:24] = unused
                // TDATA[23:16] = R
                // TDATA[15:8]  = G
                // TDATA[7:0]   = B
                // --------------------------------------------

                pixel_r <= s_axis_tdata[23:16];
                pixel_g <= s_axis_tdata[15:8];
                pixel_b <= s_axis_tdata[7:0];

                pixel_valid <= 1'b1;

                if (s_axis_tlast) begin

                    frame_last <= 1'b1;

                end

            end

        end

    end

endmodule