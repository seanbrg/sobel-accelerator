// output_fifo_test.sv
//
// Purpose: self-checking test for rtl/output_fifo.sv.
//
// How:     a SystemVerilog queue ("model") does the same job as the FIFO in
//          the simplest possible way: push at the back, pop at the front. In
//          every cycle the FIFO must agree with it. The test at the bottom of
//          this file runs one checker for each of several FIFO depths.
//
// Timing:  inputs change on the falling clock edge. Outputs are checked 1 ns
//          later, which is before the rising edge that moves the data.

`timescale 1ns / 1ps

module output_fifo_checker #(
    parameter int DEPTH      = 4,
    parameter int FIRST_SEED = 1
) (
    output logic finished,
    output int   error_count
);

    localparam int CLOCK_PERIOD = 10;  // nanoseconds
    localparam int DATA_WIDTH   = 8;
    localparam int COUNT_WIDTH  = $clog2(DEPTH + 1);

    logic                   clock = 1'b0;
    logic                   reset;
    logic                   write_valid;
    logic                   write_ready;
    logic [DATA_WIDTH-1:0]  write_data;
    logic                   read_valid;
    logic                   read_ready;
    logic [DATA_WIDTH-1:0]  read_data;
    logic [COUNT_WIDTH-1:0] entry_count;

    logic [DATA_WIDTH-1:0] model [$];
    int                    random_seed = FIRST_SEED;

    // How often each interesting case was seen. A case that never happened
    // was not tested, so the test fails if one of these stays 0.
    int refused_write_count       = 0;  // write attempted while full
    int refused_read_count        = 0;  // read attempted while empty
    int write_and_read_count      = 0;  // both in the same cycle
    int full_write_and_read_count = 0;  // both attempted while full

    output_fifo #(
        .DATA_WIDTH(DATA_WIDTH),
        .DEPTH     (DEPTH)
    ) design_under_test (
        .clock      (clock),
        .reset      (reset),
        .write_valid(write_valid),
        .write_ready(write_ready),
        .write_data (write_data),
        .read_valid (read_valid),
        .read_ready (read_ready),
        .read_data  (read_data),
        .entry_count(entry_count)
    );

    always #(CLOCK_PERIOD / 2) clock = ~clock;

    task automatic check_value(input int actual, input int expected, input string name);
        if (actual !== expected) begin
            error_count++;
            $display("ERROR at %0t, depth %0d: %s: expected %0d, got %0d",
                     $time, DEPTH, name, expected, actual);
        end
    endtask

    // One clock cycle: set the inputs, check the outputs, update the model.
    task automatic run_cycle(
        input logic                  new_write_valid,
        input logic [DATA_WIDTH-1:0] new_write_data,
        input logic                  new_read_ready
    );
        logic is_full;
        logic is_empty;

        write_valid = new_write_valid;
        write_data  = new_write_data;
        read_ready  = new_read_ready;
        #1;

        is_full  = (model.size() == DEPTH);
        is_empty = (model.size() == 0);

        check_value(int'(write_ready), int'(!is_full),  "write_ready");
        check_value(int'(read_valid),  int'(!is_empty), "read_valid");
        check_value(int'(entry_count), model.size(),    "entry_count");
        if (!is_empty) check_value(int'(read_data), int'(model[0]), "read_data");

        if (write_valid && is_full)                            refused_write_count++;
        if (read_ready && is_empty)                            refused_read_count++;
        if (write_valid && read_ready && is_full)              full_write_and_read_count++;
        if (write_valid && read_ready && !is_full && !is_empty) write_and_read_count++;

        // is_full and is_empty were stored first, so a write and a read in the
        // same cycle do not influence each other.
        if (read_ready && !is_empty) void'(model.pop_front());
        if (write_valid && !is_full) model.push_back(write_data);

        @(negedge clock);
    endtask

    task automatic apply_reset();
        reset       = 1'b1;
        write_valid = 1'b0;
        write_data  = '0;
        read_ready  = 1'b0;
        @(negedge clock);
        reset = 1'b0;
        model.delete();
    endtask

    function automatic logic random_chance(input int percent);
        return ($unsigned($random(random_seed)) % 100) < percent;
    endfunction

    task automatic run_random_cycles(
        input int cycle_count,
        input int write_percent,
        input int read_percent
    );
        repeat (cycle_count) begin
            run_cycle(random_chance(write_percent),
                      DATA_WIDTH'($random(random_seed)),
                      random_chance(read_percent));
        end
    endtask

    initial begin
        finished    = 1'b0;
        error_count = 0;
        apply_reset();

        // Fill the FIFO with 10, 20, 30, ... and then try one write too many.
        for (int i = 1; i <= DEPTH; i++) run_cycle(1'b1, DATA_WIDTH'(10 * i), 1'b0);
        run_cycle(1'b1, 8'd255, 1'b0);

        // Empty it again and then try one read too many.
        repeat (DEPTH + 1) run_cycle(1'b0, 8'd0, 1'b1);

        run_random_cycles(1000, 50, 50);   // balanced
        run_random_cycles(1000, 90, 30);   // mostly full: slow receiver
        run_random_cycles(1000, 30, 90);   // mostly empty: fast receiver
        run_random_cycles(1000, 100, 100); // both sides always active

        // Reset while values are waiting: they must be gone afterwards.
        run_random_cycles(DEPTH, 100, 0);
        apply_reset();
        run_random_cycles(1000, 50, 50);

        if (refused_write_count == 0 || refused_read_count == 0 ||
            write_and_read_count == 0 || full_write_and_read_count == 0) begin
            error_count++;
            $display("ERROR: depth %0d: an interesting case was never reached", DEPTH);
        end

        $display("depth %0d: finished with %0d error(s)", DEPTH, error_count);
        $display("    write while full: %0d, read while empty: %0d",
                 refused_write_count, refused_read_count);
        $display("    write and read together: %0d, the same while full: %0d",
                 write_and_read_count, full_write_and_read_count);
        finished = 1'b1;
    end

endmodule


module output_fifo_test;

    logic small_finished, odd_finished, real_finished;
    int   small_errors,   odd_errors,   real_errors;
    int   total_errors;

    // The saved waveform layout shows this one.
    output_fifo_checker #(.DEPTH(4), .FIRST_SEED(1))
        small_fifo (.finished(small_finished), .error_count(small_errors));

    // Not a power of two: the pointers must not simply overflow.
    output_fifo_checker #(.DEPTH(5), .FIRST_SEED(2))
        odd_fifo   (.finished(odd_finished),   .error_count(odd_errors));

    // The size used in the accelerator.
    output_fifo_checker #(.DEPTH(16), .FIRST_SEED(3))
        real_fifo  (.finished(real_finished),  .error_count(real_errors));

    initial begin
        $timeformat(-9, 0, " ns", 0);
        $dumpfile("build/output_fifo_test.fst");
        $dumpvars(0, output_fifo_test);

        wait (small_finished === 1'b1 && odd_finished === 1'b1 && real_finished === 1'b1);

        total_errors = small_errors + odd_errors + real_errors;
        if (total_errors == 0) begin
            $display("PASS: output_fifo_test");
            $finish;
        end else begin
            $fatal(1, "FAIL: output_fifo_test had %0d error(s)", total_errors);
        end
    end

endmodule
