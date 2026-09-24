`timescale 1ns / 1ps

module tb_rgb_to_y;

    reg  [7:0] r;
    reg  [7:0] g;
    reg  [7:0] b;

    wire [7:0] y;

    integer pass_count;
    integer fail_count;

    integer expected;

    rgb_to_y dut
    (
        .r(r),
        .g(g),
        .b(b),
        .y(y)
    );


    task check_rgb;

        input [7:0] tr;
        input [7:0] tg;
        input [7:0] tb;

        integer sum;

        begin

            r = tr;
            g = tg;
            b = tb;

            #1;

            // Exact frozen FPGA Golden:
            //
            // (77R + 150G + 29B + 128) >> 8

            sum =
                77 * tr
                +
                150 * tg
                +
                29 * tb
                +
                128;

            expected =
                sum >> 8;

            if (
                y === expected[7:0]
            ) begin

                pass_count =
                    pass_count + 1;

            end
            else begin

                fail_count =
                    fail_count + 1;

                $display(
                    "[FAIL] R=%0d G=%0d B=%0d "
                    "expected=%0d actual=%0d",
                    tr,
                    tg,
                    tb,
                    expected,
                    y
                );

            end

        end

    endtask


    integer i;


    initial begin

        r = 0;
        g = 0;
        b = 0;

        pass_count = 0;
        fail_count = 0;

        $display(
            "============================================================"
        );

        $display(
            "RGB TO Y ROUND-TO-NEAREST TEST"
        );

        $display(
            "============================================================"
        );

        // --------------------------------------------------------------------
        // Basic
        // --------------------------------------------------------------------

        check_rgb(
            8'd0,
            8'd0,
            8'd0
        );

        check_rgb(
            8'd255,
            8'd255,
            8'd255
        );

        check_rgb(
            8'd255,
            8'd0,
            8'd0
        );

        check_rgb(
            8'd0,
            8'd255,
            8'd0
        );

        check_rgb(
            8'd0,
            8'd0,
            8'd255
        );

        // --------------------------------------------------------------------
        // Gray
        //
        // Because coefficients sum to 256:
        //
        // RGB=(X,X,X) must give exactly X.
        // --------------------------------------------------------------------

        for (
            i = 0;
            i < 256;
            i = i + 1
        ) begin

            check_rgb(
                i[7:0],
                i[7:0],
                i[7:0]
            );

        end

        // --------------------------------------------------------------------
        // Mixed
        // --------------------------------------------------------------------

        check_rgb(
            8'd10,
            8'd20,
            8'd30
        );

        check_rgb(
            8'd30,
            8'd120,
            8'd200
        );

        check_rgb(
            8'd200,
            8'd50,
            8'd10
        );

        check_rgb(
            8'd123,
            8'd45,
            8'd210
        );

        check_rgb(
            8'd1,
            8'd2,
            8'd3
        );

        check_rgb(
            8'd254,
            8'd253,
            8'd252
        );

        // --------------------------------------------------------------------
        // Result
        // --------------------------------------------------------------------

        $display("");
        $display(
            "============================================================"
        );

        $display(
            "RGB TO Y RESULT"
        );

        $display(
            "============================================================"
        );

        $display(
            "PASS : %0d",
            pass_count
        );

        $display(
            "FAIL : %0d",
            fail_count
        );

        if (
            fail_count == 0
        ) begin

            $display(
                "RESULT: RGB TO Y ROUNDING PASS"
            );

        end
        else begin

            $display(
                "RESULT: RGB TO Y FAILED"
            );

        end

        $display(
            "============================================================"
        );

        $finish;

    end

endmodule