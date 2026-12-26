// handshake_monitor.sv
//
// Purpose: MONITOR. Watches one valid/ready connection and reports each pixel
//          that really moved. It only watches; it never drives the design.
//
// The environment has two: one at the input and one at the output.
//
// Timing:  a pixel that moves on one rising edge is reported right after that
//          edge, so the scoreboard sees it on the next one.

`timescale 1ns / 1ps

module handshake_monitor
    import sobel_reference_pkg::*;
(
    input  logic                   clock,
    input  logic                   reset,

    // The connection being watched
    input  logic                   valid,
    input  logic                   ready,
    input  logic [PIXEL_WIDTH-1:0] pixel,

    // The report for the scoreboard
    output logic                   pixel_seen,
    output logic [PIXEL_WIDTH-1:0] seen_pixel
);

    always @(posedge clock) begin
        pixel_seen <= !reset && valid && ready;
        seen_pixel <= pixel;
    end

endmodule
