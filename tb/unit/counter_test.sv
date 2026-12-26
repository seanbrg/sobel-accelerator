// counter_test.sv
//
// Purpose: self-checking test for examples/counter.sv.
//          "Self-checking" means the test decides PASS or FAIL by itself;
//          nobody has to inspect the waveform to know the result.
//
// Timing:  the design samples its inputs on the RISING clock edge, so this
//          test changes inputs and checks outputs on the FALLING edge. That
//          keeps signals steady around the rising edge and avoids races.

`timescale 1ns / 1ps

module counter_test;

    localparam int COUNT_WIDTH  = 4;
    localparam int CLOCK_PERIOD = 10;  // nanoseconds

    logic                   clock = 1'b0;
    logic                   reset;
    logic                   count_enable;
    logic [COUNT_WIDTH-1:0] count_value;

    int error_count = 0;

    counter #(
        .COUNT_WIDTH(COUNT_WIDTH)
    ) design_under_test (
        .clock       (clock),
        .reset       (reset),
        .count_enable(count_enable),
        .count_value (count_value)
    );

    always #(CLOCK_PERIOD / 2) clock = ~clock;

    // Each falling edge we wait for has exactly one rising edge before it,
    // so this lets the design run for the given number of clock cycles.
    task automatic wait_cycles(input int cycle_count);
        repeat (cycle_count) @(negedge clock);
    endtask

    // Uses !== instead of != so that an unknown value (X) counts as a
    // mismatch. With !=, comparing against X gives X, and the "if" would
    // silently treat that as "no error".
    task automatic check_count(
        input logic [COUNT_WIDTH-1:0] expected_value,
        input string                  check_name
    );
        if (count_value !== expected_value) begin
            error_count++;
            $display("ERROR at %0t: %s: expected %0d, got %0d",
                     $time, check_name, expected_value, count_value);
        end else begin
            $display("ok    at %0t: %s: count_value = %0d",
                     $time, check_name, count_value);
        end
    endtask

    initial begin
        // Make %0t print times in nanoseconds (10^-9), with no decimals.
        $timeformat(-9, 0, " ns", 0);

        // Record every signal in this module and below for GTKWave.
        $dumpfile("build/counter_test.fst");
        $dumpvars(0, counter_test);

        reset        = 1'b1;
        count_enable = 1'b0;
        wait_cycles(2);
        check_count(4'd0, "reset clears the counter");

        reset        = 1'b0;
        count_enable = 1'b1;
        wait_cycles(5);
        check_count(4'd5, "counts once per enabled cycle");

        count_enable = 1'b0;
        wait_cycles(3);
        check_count(4'd5, "holds its value when disabled");

        count_enable = 1'b1;
        wait_cycles(10);
        check_count(4'd15, "reaches its maximum value");

        wait_cycles(1);
        check_count(4'd0, "wraps from maximum to zero");

        wait_cycles(3);
        reset = 1'b1;
        wait_cycles(1);
        check_count(4'd0, "reset wins over enable");

        if (error_count == 0) begin
            $display("PASS: counter_test");
            $finish;
        end else begin
            // $fatal makes the simulator exit with a nonzero code, which is
            // how "make" finds out that the test failed.
            $fatal(1, "FAIL: counter_test had %0d error(s)", error_count);
        end
    end

endmodule
