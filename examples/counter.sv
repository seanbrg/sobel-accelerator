// counter.sv
//
// Purpose: a tiny warm-up design used to try out the simulation tools.
//          It is not part of the Sobel accelerator.
//
// Timing:  count_value is a register. It changes just after a rising clock
//          edge, based on the inputs that were present at that edge.

module counter #(
    parameter int COUNT_WIDTH = 4
) (
    input  logic                   clock,
    input  logic                   reset,         // synchronous, active high
    input  logic                   count_enable,
    output logic [COUNT_WIDTH-1:0] count_value
);

    // Reset is checked first, so it wins if both inputs are high.
    // When neither is high, nothing is assigned and the register holds.
    // After its largest value the counter wraps to 0, because the extra
    // carry bit does not fit in COUNT_WIDTH bits.
    always_ff @(posedge clock) begin
        if (reset) begin
            count_value <= '0;
        end else if (count_enable) begin
            count_value <= count_value + 2'd2;
        end
    end

endmodule
