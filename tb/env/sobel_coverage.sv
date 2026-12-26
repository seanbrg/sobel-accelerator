// sobel_coverage.sv
//
// Purpose: COVERAGE. Counts how often each interesting case happened. Random
//          tests prove nothing about a case they never reached, so the
//          regression fails if one of these counters is 0 over all its runs.
//
//          The cases come from the list in docs/verification_plan.md. This
//          module only watches; it never decides whether a result is right.

`timescale 1ns / 1ps

module sobel_coverage
    import sobel_reference_pkg::*;
#(
    parameter int FIFO_DEPTH = 16
) (
    input logic                   clock,
    input logic                   reset,

    input logic                   input_valid,
    input logic                   input_ready,
    input logic                   output_valid,
    input logic                   output_ready,
    input logic [PIXEL_WIDTH-1:0] output_pixel,

    // Signals from inside the design
    input logic                   fifo_write_valid,
    input int                     fifo_entry_count,
    input logic                   gradients_valid,
    input int                     gradient_x,
    input int                     gradient_y,
    input logic                   at_image_start  // next pixel is the top-left one
);

    int fifo_empty           = 0;
    int fifo_full            = 0;
    int fifo_write_and_read  = 0;
    int sender_waiting       = 0;
    int receiver_not_ready   = 0;
    int result_zero          = 0;
    int result_between       = 0;
    int result_maximum       = 0;
    int gradient_x_positive  = 0;
    int gradient_x_negative  = 0;
    int gradient_y_positive  = 0;
    int gradient_y_negative  = 0;
    int images_back_to_back  = 0;
    int reset_in_mid_image   = 0;

    logic pixel_accepted_before = 1'b0;  // in the previous cycle

    always @(posedge clock) begin
        if (reset) begin
            // At the very beginning at_image_start is unknown, which does not
            // count, because === only accepts a real 0.
            if (at_image_start === 1'b0) reset_in_mid_image++;
        end else begin
            if (fifo_entry_count == 0)            fifo_empty++;
            if (fifo_entry_count == FIFO_DEPTH)   fifo_full++;
            if (fifo_write_valid && output_valid && output_ready) fifo_write_and_read++;

            if (input_valid && !input_ready)      sender_waiting++;
            if (output_valid && !output_ready)    receiver_not_ready++;

            if (output_valid && output_ready) begin
                if (output_pixel == 0)                    result_zero++;
                else if (output_pixel == MAX_PIXEL_VALUE) result_maximum++;
                else                                      result_between++;
            end

            if (gradients_valid) begin
                if (gradient_x > 0) gradient_x_positive++;
                if (gradient_x < 0) gradient_x_negative++;
                if (gradient_y > 0) gradient_y_positive++;
                if (gradient_y < 0) gradient_y_negative++;
            end

            // The first pixel of an image, directly after the last pixel of
            // the one before.
            if (input_valid && input_ready && at_image_start && pixel_accepted_before) begin
                images_back_to_back++;
            end
        end
        pixel_accepted_before = !reset && input_valid && input_ready;
    end

    // scripts/run_regression.py reads these lines and adds them up.
    task automatic report();
        $display("COVERAGE fifo_empty %0d",          fifo_empty);
        $display("COVERAGE fifo_full %0d",           fifo_full);
        $display("COVERAGE fifo_write_and_read %0d", fifo_write_and_read);
        $display("COVERAGE sender_waiting %0d",      sender_waiting);
        $display("COVERAGE receiver_not_ready %0d",  receiver_not_ready);
        $display("COVERAGE result_zero %0d",         result_zero);
        $display("COVERAGE result_between %0d",      result_between);
        $display("COVERAGE result_maximum %0d",      result_maximum);
        $display("COVERAGE gradient_x_positive %0d", gradient_x_positive);
        $display("COVERAGE gradient_x_negative %0d", gradient_x_negative);
        $display("COVERAGE gradient_y_positive %0d", gradient_y_positive);
        $display("COVERAGE gradient_y_negative %0d", gradient_y_negative);
        $display("COVERAGE images_back_to_back %0d", images_back_to_back);
        $display("COVERAGE reset_in_mid_image %0d",  reset_in_mid_image);
    endtask

endmodule
