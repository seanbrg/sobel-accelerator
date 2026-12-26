// sobel_accelerator.sv
//
// Purpose: the complete Sobel edge detector. Grayscale pixels go in, edge
//          strengths come out.
//
//   input_pixel --> window_generator --> sobel_core --> output_fifo --> output_pixel
//                          ^                                 |
//                          +---- input_ready: "enough free entries?"
//
// Handshake: on both sides, a pixel moves on a rising edge where valid and
//          ready are both 1. Pixels are sent left to right, top to bottom.
//
// Output:  an image of W x H pixels gives (W-2) x (H-2) results, because the
//          border pixels have no complete 3x3 neighborhood.
//
// Reset:   discards the image in progress. The next pixel accepted after the
//          reset is the top-left pixel of a new image.

module sobel_accelerator #(
    parameter int PIXEL_WIDTH  = 8,
    parameter int IMAGE_WIDTH  = 640,  // at least 3
    parameter int IMAGE_HEIGHT = 480,  // at least 3
    parameter int FIFO_DEPTH   = 16    // at least 6, to run at full speed
) (
    input  logic                   clock,
    input  logic                   reset,         // synchronous, active high

    input  logic                   input_valid,
    output logic                   input_ready,
    input  logic [PIXEL_WIDTH-1:0] input_pixel,

    output logic                   output_valid,
    input  logic                   output_ready,
    output logic [PIXEL_WIDTH-1:0] output_pixel
);

    // ------------------------------------------------------------------
    // Backpressure: when may another pixel come in?
    //
    // The pipeline cannot pause, so every pixel we accept may need a FIFO
    // entry later. Up to 4 results can already be on their way: one in the
    // window generator and one in each of the 3 stages of the Sobel core.
    // The new pixel can add one more. So we only accept a pixel while at
    // least 4 + 1 = 5 entries are free.
    // ------------------------------------------------------------------
    localparam int MAX_RESULTS_IN_FLIGHT = 4;
    localparam int FREE_ENTRIES_NEEDED   = MAX_RESULTS_IN_FLIGHT + 1;
    localparam int COUNT_WIDTH           = $clog2(FIFO_DEPTH + 1);

    localparam logic [COUNT_WIDTH-1:0] HIGHEST_COUNT_TO_ACCEPT =
        COUNT_WIDTH'(FIFO_DEPTH - FREE_ENTRIES_NEEDED);

    logic [COUNT_WIDTH-1:0] fifo_entry_count;
    logic                   pixel_accepted;

    assign input_ready    = !reset && (fifo_entry_count <= HIGHEST_COUNT_TO_ACCEPT);
    assign pixel_accepted = input_valid && input_ready;

    // ------------------------------------------------------------------
    // The three building blocks
    // ------------------------------------------------------------------
    logic                        window_valid;
    /* verilator lint_off ASCRANGE */  // counts upward to match reading order
    logic [0:8][PIXEL_WIDTH-1:0] window;
    /* verilator lint_on ASCRANGE */

    logic                        result_valid;
    logic [PIXEL_WIDTH-1:0]      result_pixel;

    // Nothing in the design reads this: thanks to the rule above, the FIFO
    // always has room when a result arrives. The tests check that it is true.
    /* verilator lint_off UNUSEDSIGNAL */
    logic                        fifo_write_ready;
    /* verilator lint_on UNUSEDSIGNAL */

    window_generator #(
        .PIXEL_WIDTH (PIXEL_WIDTH),
        .IMAGE_WIDTH (IMAGE_WIDTH),
        .IMAGE_HEIGHT(IMAGE_HEIGHT)
    ) window_generator_instance (
        .clock       (clock),
        .reset       (reset),
        .pixel_valid (pixel_accepted),
        .pixel       (input_pixel),
        .window_valid(window_valid),
        .window      (window)
    );

    sobel_core #(
        .PIXEL_WIDTH(PIXEL_WIDTH)
    ) sobel_core_instance (
        .clock       (clock),
        .reset       (reset),
        .window_valid(window_valid),
        .window      (window),
        .result_valid(result_valid),
        .result_pixel(result_pixel)
    );

    output_fifo #(
        .DATA_WIDTH(PIXEL_WIDTH),
        .DEPTH     (FIFO_DEPTH)
    ) output_fifo_instance (
        .clock      (clock),
        .reset      (reset),
        .write_valid(result_valid),
        .write_ready(fifo_write_ready),
        .write_data (result_pixel),
        .read_valid (output_valid),
        .read_ready (output_ready),
        .read_data  (output_pixel),
        .entry_count(fifo_entry_count)
    );

endmodule
