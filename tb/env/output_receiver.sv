// output_receiver.sv
//
// Purpose: RECEIVER. Decides when the design may hand over a result, by
//          driving output_ready. This is what creates backpressure. It does
//          not look at the results; that is the monitor's job.

`timescale 1ns / 1ps

module output_receiver (
    input  logic clock,
    output logic output_ready
);

    // Chance to be ready in each cycle: 100 = always, 0 = completely stopped.
    int speed_percent = 100;
    int random_seed   = 1;

    // Long stalls: in 1 of 100 cycles, stop for 1 to longest_stall cycles.
    // 0 switches this off.
    int longest_stall     = 0;
    int stall_cycles_left = 0;

    // A random number from 0 to limit-1.
    function automatic int random_below(input int limit);
        return int'($unsigned($random(random_seed)) % limit);
    endfunction

    initial output_ready = 1'b0;

    always @(negedge clock) begin
        if (stall_cycles_left > 0) begin
            stall_cycles_left--;
            output_ready = 1'b0;
        end else begin
            output_ready = random_below(100) < speed_percent;
            if (longest_stall > 0 && random_below(100) == 0) begin
                stall_cycles_left = 1 + random_below(longest_stall);
            end
        end
    end

endmodule
