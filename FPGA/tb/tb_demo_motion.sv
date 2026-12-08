// Check a full clockwise circuit, including the heading on each corner frame.
module tb_demo_motion;
    timeunit 1ns;
    timeprecision 1ps;
    logic clk_pix = 0, reset_n = 0, vblank_tick = 0;
    logic signed [10:0] car_center_x, car_center_y;
    logic signed [9:0] cos_q8, sin_q8;
    int x = 96, y = 96;

    always #5 clk_pix = !clk_pix;
    demo_motion dut (.*);

    task automatic check_frames(input int count, dx, dy);
        repeat (count) begin
            if (car_center_x !== 11'(x) || car_center_y !== 11'(y) ||
                cos_q8 !== 10'(256 * dx) || sin_q8 !== 10'(256 * dy))
                $fatal(1, "Unexpected pose at (%0d, %0d)", x, y);
            @(negedge clk_pix);
            if (car_center_x !== 11'(x) || car_center_y !== 11'(y))
                $fatal(1, "Position changed between frame ticks");
            vblank_tick = 1;
            @(negedge clk_pix);
            vblank_tick = 0;
            x += 4 * dx;
            y += 4 * dy;
        end
    endtask

    initial begin
        @(negedge clk_pix);
        reset_n = 1;
        repeat (2) begin
            check_frames(112, 1, 0);
            check_frames(72, 0, 1);
            check_frames(112, -1, 0);
            check_frames(72, 0, -1);
        end
        $display("PASS: demo position and Q8 heading on all four straights and corners");
        $finish;
    end
endmodule
