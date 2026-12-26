// line_buffer.sv
//
// Purpose: remembers one row of the image, one memory cell per column.
//
// Timing:  read_pixel shows the stored pixel of the selected column right
//          away, without waiting for a clock edge. A write happens at the
//          rising edge. So when reading and writing the same column in the
//          same cycle, read_pixel gives the OLD pixel, and the new one
//          replaces it at the end of the cycle.
//
// There is no reset: memories normally have none, and the window generator
// never uses a pixel that was not written for the current image.

module line_buffer #(
    parameter int PIXEL_WIDTH  = 8,
    parameter int IMAGE_WIDTH  = 640,
    parameter int COLUMN_WIDTH = $clog2(IMAGE_WIDTH)  // bits to count columns
) (
    input  logic                    clock,
    input  logic [COLUMN_WIDTH-1:0] column,
    input  logic                    write_enable,
    input  logic [PIXEL_WIDTH-1:0]  write_pixel,
    output logic [PIXEL_WIDTH-1:0]  read_pixel
);

    logic [PIXEL_WIDTH-1:0] stored_row [0:IMAGE_WIDTH-1];

    assign read_pixel = stored_row[column];

    always_ff @(posedge clock) begin
        if (write_enable) begin
            stored_row[column] <= write_pixel;
        end
    end

endmodule
