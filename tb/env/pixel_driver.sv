// pixel_driver.sv
//
// Purpose: DRIVER. Sends pixels into the design with the valid/ready
//          handshake. It does not know what the pixels mean.
//
// Timing:  signals change on the falling clock edge, so they are steady when
//          the design looks at them on the rising edge.

`timescale 1ns / 1ps

module pixel_driver
    import sobel_reference_pkg::*;
(
    input  logic                   clock,
    output logic                   input_valid,
    input  logic                   input_ready,
    output logic [PIXEL_WIDTH-1:0] input_pixel
);

    // Before each pixel, wait a random number of cycles from 0 to largest_gap.
    int largest_gap = 0;
    int random_seed = 1;

    initial begin
        input_valid = 1'b0;
        input_pixel = '0;
    end

    // Returns once the design has accepted the pixel.
    task automatic send_pixel(input logic [PIXEL_WIDTH-1:0] pixel);
        repeat ($unsigned($random(random_seed)) % (largest_gap + 1)) @(negedge clock);

        input_valid = 1'b1;
        input_pixel = pixel;

        // Keep offering the same pixel until a rising edge with ready = 1.
        @(posedge clock);
        while (!input_ready) @(posedge clock);

        @(negedge clock);
        input_valid = 1'b0;
    endtask

endmodule
