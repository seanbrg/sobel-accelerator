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

    initial output_ready = 1'b0;

    always @(negedge clock) begin
        output_ready = ($unsigned($random(random_seed)) % 100) < speed_percent;
    end

endmodule
