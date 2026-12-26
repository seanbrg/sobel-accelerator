// output_fifo.sv
//
// Purpose: a waiting line for results. FIFO means "first in, first out":
//          values leave in the same order in which they came in. It holds
//          results while the receiver is busy.
//
// Handshake: a value is written on a rising edge where write_valid and
//          write_ready are both 1. A value is read on a rising edge where
//          read_valid and read_ready are both 1.
//
// Timing:  the oldest value is always visible on read_data while read_valid
//          is 1. A value written into an empty FIFO is visible 1 rising edge
//          later.

module output_fifo #(
    parameter int DATA_WIDTH  = 8,
    parameter int DEPTH       = 16,                // number of entries, at least 2
    parameter int COUNT_WIDTH = $clog2(DEPTH + 1)  // bits to count 0 to DEPTH
) (
    input  logic                   clock,
    input  logic                   reset,        // synchronous, active high

    input  logic                   write_valid,
    output logic                   write_ready,  // 0 when the FIFO is full
    input  logic [DATA_WIDTH-1:0]  write_data,

    output logic                   read_valid,   // 0 when the FIFO is empty
    input  logic                   read_ready,
    output logic [DATA_WIDTH-1:0]  read_data,

    output logic [COUNT_WIDTH-1:0] entry_count   // entries in use right now
);

    localparam int POINTER_WIDTH = $clog2(DEPTH);
    localparam logic [POINTER_WIDTH-1:0] LAST_ENTRY = POINTER_WIDTH'(DEPTH - 1);

    logic [DATA_WIDTH-1:0]    entries [0:DEPTH-1];
    logic [POINTER_WIDTH-1:0] write_pointer;  // where the next value goes
    logic [POINTER_WIDTH-1:0] read_pointer;   // where the oldest value is

    logic write_happens;
    logic read_happens;

    assign write_ready   = (entry_count != COUNT_WIDTH'(DEPTH));
    assign read_valid    = (entry_count != 0);
    assign write_happens = write_valid && write_ready;
    assign read_happens  = read_valid && read_ready;

    assign read_data = entries[read_pointer];

    // The entries are used in a circle: after the last one comes entry 0.
    function automatic logic [POINTER_WIDTH-1:0] next_pointer(
        input logic [POINTER_WIDTH-1:0] pointer
    );
        return (pointer == LAST_ENTRY) ? '0 : pointer + 1'b1;
    endfunction

    // The memory needs no reset: an entry is only read after it was written.
    always_ff @(posedge clock) begin
        if (write_happens) begin
            entries[write_pointer] <= write_data;
        end
    end

    always_ff @(posedge clock) begin
        if (reset) begin
            write_pointer <= '0;
            read_pointer  <= '0;
            entry_count   <= '0;
        end else begin
            if (write_happens) write_pointer <= next_pointer(write_pointer);
            if (read_happens)  read_pointer  <= next_pointer(read_pointer);

            // With a write and a read together, the count stays the same.
            if (write_happens && !read_happens) begin
                entry_count <= entry_count + 1'b1;
            end else if (read_happens && !write_happens) begin
                entry_count <= entry_count - 1'b1;
            end
        end
    end

endmodule
