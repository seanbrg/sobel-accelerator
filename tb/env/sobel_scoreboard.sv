// sobel_scoreboard.sv
//
// Purpose: SCOREBOARD. Decides whether the results are right.
//
//          1. It collects the pixels that the design accepted. As soon as they
//             complete a 3x3 window, it asks the reference model for the
//             answer and puts it at the end of a list.
//          2. It compares each result of the design with the front of the list.
//
//          It finds wrong, extra and missing results, but knows nothing about
//          how long the design takes.

`timescale 1ns / 1ps

module sobel_scoreboard
    import sobel_reference_pkg::*;
#(
    parameter int IMAGE_WIDTH  = 12,
    parameter int IMAGE_HEIGHT = 10
) (
    input logic                   clock,
    input logic                   reset,

    // From the input monitor
    input logic                   input_seen,
    input logic [PIXEL_WIDTH-1:0] input_pixel,

    // From the output monitor
    input logic                   output_seen,
    input logic [PIXEL_WIDTH-1:0] output_pixel
);

    logic [PIXEL_WIDTH-1:0] image [0:IMAGE_WIDTH*IMAGE_HEIGHT-1];
    int                     input_row    = 0;
    int                     input_column = 0;

    int expected_pixels [$];

    int error_count    = 0;
    int accepted_count = 0;  // pixels that went into the design
    int checked_count  = 0;  // results that were compared

    // Used to test the scoreboard itself: when set, the next expected value
    // is made wrong on purpose, so an error MUST be reported.
    logic spoil_next_expected_pixel = 1'b0;

    always @(posedge clock) begin
        if (input_seen === 1'b1)  handle_input_pixel();
        if (output_seen === 1'b1) handle_output_pixel();

        // Reset discards the image in progress and all results still waiting.
        if (reset) begin
            input_row    = 0;
            input_column = 0;
            expected_pixels.delete();
        end
    end

    task automatic handle_input_pixel();
        accepted_count++;
        image[IMAGE_WIDTH * input_row + input_column] = input_pixel;
        if (input_row >= 2 && input_column >= 2) add_expected_pixel();

        input_column++;
        if (input_column == IMAGE_WIDTH) begin
            input_column = 0;
            input_row    = (input_row == IMAGE_HEIGHT - 1) ? 0 : input_row + 1;
        end
    endtask

    // The pixel that just arrived is the bottom-right corner of the window.
    task automatic add_expected_pixel();
        window_t window;
        int      expected;
        for (int i = 0; i < 9; i++) begin
            window[i] = image[IMAGE_WIDTH * (input_row - 2 + i / 3)
                              + (input_column - 2 + i % 3)];
        end
        expected = sobel_magnitude(window);
        if (spoil_next_expected_pixel) begin
            expected = (expected == 0) ? 1 : expected - 1;
            spoil_next_expected_pixel = 1'b0;
        end
        expected_pixels.push_back(expected);
    endtask

    task automatic handle_output_pixel();
        int expected;
        if (expected_pixels.size() == 0) begin
            error_count++;
            $display("ERROR at %0t: scoreboard: extra result %0d, none was expected",
                     $time, output_pixel);
        end else begin
            expected = expected_pixels.pop_front();
            if (output_pixel !== PIXEL_WIDTH'(expected)) begin
                error_count++;
                $display("ERROR at %0t: scoreboard: result %0d: expected %0d, got %0d",
                         $time, checked_count, expected, output_pixel);
            end
            checked_count++;
        end
    endtask

    // Results that the design still has to deliver.
    function automatic int waiting_count();
        return expected_pixels.size();
    endfunction

endmodule
