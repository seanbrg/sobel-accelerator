// sobel_assertions.sv
//
// Purpose: ASSERTIONS. Rules that must be true in every clock cycle, whatever
//          the pixels are. The scoreboard checks WHAT comes out; these check
//          HOW the signals behave. R5, R6 and R11 refer to the requirements
//          in docs/verification_plan.md.
//
// Note:    "assert (rule) else ..." runs the else part when the rule is false
//          or unknown (X). Icarus supports this simple form of assertion, but
//          not the "assert property" form, which comes in Milestone 9.

`timescale 1ns / 1ps

module sobel_assertions
    import sobel_reference_pkg::*;
#(
    parameter int FIFO_DEPTH  = 16,
    parameter int COUNT_WIDTH = $clog2(FIFO_DEPTH + 1)
) (
    input logic                   clock,
    input logic                   reset,

    input logic                   input_valid,
    input logic                   input_ready,
    input logic [PIXEL_WIDTH-1:0] input_pixel,

    input logic                   output_valid,
    input logic                   output_ready,
    input logic [PIXEL_WIDTH-1:0] output_pixel,

    // Signals from inside the design
    input logic                   fifo_write_valid,
    input logic                   fifo_write_ready,
    input logic [COUNT_WIDTH-1:0] fifo_entry_count
);

    int error_count = 0;

    // The previous cycle, to check that waiting pixels do not change.
    logic                   input_was_waiting  = 1'b0;
    logic                   output_was_waiting = 1'b0;
    logic [PIXEL_WIDTH-1:0] previous_input_pixel;
    logic [PIXEL_WIDTH-1:0] previous_output_pixel;

    task automatic report_broken_rule(input string rule);
        error_count++;
        $display("ERROR at %0t: assertion: %s", $time, rule);
    endtask

    always @(posedge clock) begin
        if (!reset) begin
            // R5: the FIFO never overflows or underflows.
            if (fifo_write_valid) begin
                assert (fifo_write_ready)
                else report_broken_rule("R5: result arrived at a full FIFO");
            end
            assert (int'(fifo_entry_count) <= FIFO_DEPTH)
            else report_broken_rule("R5: impossible FIFO entry count");
            assert (output_valid === (fifo_entry_count != 0))
            else report_broken_rule("R5: output_valid does not match the FIFO content");

            // R6: a result that waits for the receiver stays as it is.
            if (output_was_waiting) begin
                assert (output_valid)
                else report_broken_rule("R6: output_valid dropped while waiting");
                assert (output_pixel === previous_output_pixel)
                else report_broken_rule("R6: output_pixel changed while waiting");
            end

            // The same rule for the driver: this checks our own testbench.
            if (input_was_waiting) begin
                assert (input_valid && input_pixel === previous_input_pixel)
                else report_broken_rule("driver: input changed while waiting");
            end

            // R11: no unknown values.
            assert (!$isunknown(input_ready))
            else report_broken_rule("R11: input_ready is unknown");
            assert (!$isunknown(output_valid))
            else report_broken_rule("R11: output_valid is unknown");
            if (output_valid) begin
                assert (!$isunknown(output_pixel))
                else report_broken_rule("R11: output_pixel is unknown while valid");
            end
        end

        // Remember this cycle for the next one. After a reset nothing waits.
        input_was_waiting     = !reset && input_valid && !input_ready;
        output_was_waiting    = !reset && output_valid && !output_ready;
        previous_input_pixel  = input_pixel;
        previous_output_pixel = output_pixel;
    end

endmodule
