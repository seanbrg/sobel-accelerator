// line_buffer_test.sv
//
// Purpose: self-checking test for rtl/line_buffer.sv. The important point is
//          that reading a column while writing it gives the old pixel.
//
// Timing:  inputs change on the falling clock edge. read_pixel is checked just
//          before the next rising edge, while the old pixel is still stored.

`timescale 1ns / 1ps

module line_buffer_test;

    localparam int CLOCK_PERIOD = 10;  // nanoseconds
    localparam int PIXEL_WIDTH  = 8;
    localparam int IMAGE_WIDTH  = 5;
    localparam int COLUMN_WIDTH = $clog2(IMAGE_WIDTH);

    logic                    clock = 1'b0;
    logic [COLUMN_WIDTH-1:0] column;
    logic                    write_enable;
    logic [PIXEL_WIDTH-1:0]  write_pixel;
    logic [PIXEL_WIDTH-1:0]  read_pixel;

    int error_count = 0;

    line_buffer #(
        .PIXEL_WIDTH(PIXEL_WIDTH),
        .IMAGE_WIDTH(IMAGE_WIDTH)
    ) design_under_test (
        .clock       (clock),
        .column      (column),
        .write_enable(write_enable),
        .write_pixel (write_pixel),
        .read_pixel  (read_pixel)
    );

    always #(CLOCK_PERIOD / 2) clock = ~clock;

    // Visit every column once. The pixels of a row are first_pixel,
    // first_pixel + 1, and so on.
    task automatic visit_row(
        input logic  new_write_enable,
        input int    first_new_pixel,
        input logic  check_old_pixels,
        input int    first_old_pixel,
        input string name
    );
        for (int i = 0; i < IMAGE_WIDTH; i++) begin
            column       = COLUMN_WIDTH'(i);
            write_enable = new_write_enable;
            write_pixel  = PIXEL_WIDTH'(first_new_pixel + i);
            #(CLOCK_PERIOD / 2 - 1);  // 1 ns before the rising edge
            if (check_old_pixels && read_pixel !== PIXEL_WIDTH'(first_old_pixel + i)) begin
                error_count++;
                $display("ERROR at %0t: %s, column %0d: expected %0d, got %0d",
                         $time, name, i, first_old_pixel + i, read_pixel);
            end
            @(negedge clock);
        end
        $display("%0t: finished: %s", $time, name);
    endtask

    initial begin
        $timeformat(-9, 0, " ns", 0);
        $dumpfile("build/line_buffer_test.fst");
        $dumpvars(0, line_buffer_test);

        //        write  new  check  old
        visit_row(1'b1,  10,  1'b0,  0,  "write the first row");
        visit_row(1'b1,  20,  1'b1,  10, "write a second row, read the first");
        visit_row(1'b0,  99,  1'b1,  20, "writing disabled, read the second");
        visit_row(1'b0,  99,  1'b1,  20, "the second row is still there");

        if (error_count == 0) begin
            $display("PASS: line_buffer_test");
            $finish;
        end else begin
            $fatal(1, "FAIL: line_buffer_test had %0d error(s)", error_count);
        end
    end

endmodule
