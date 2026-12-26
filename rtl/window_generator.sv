// window_generator.sv
//
// Purpose: turns a stream of single pixels into 3x3 windows.
//
// Pixels arrive left to right, then top to bottom. Two line buffers remember
// the previous two rows, so each new pixel can be joined by the two pixels
// directly above it. These three form a new right-hand column of the window,
// while the older columns move one place to the left:
//
//      top_left     <--  top_middle     <--  top_right     <--  two rows above
//      middle_left  <--  center         <--  middle_right  <--  one row above
//      bottom_left  <--  bottom_middle  <--  bottom_right  <--  new pixel
//
// Timing:  the window appears 1 rising clock edge after its bottom-right
//          pixel was accepted. In cycles without a pixel nothing moves.
//
// Only complete windows are marked valid, so an image of W x H pixels gives
// (W-2) x (H-2) windows. Images can follow each other without a pause.

module window_generator #(
    parameter int PIXEL_WIDTH  = 8,
    parameter int IMAGE_WIDTH  = 640,  // at least 3
    parameter int IMAGE_HEIGHT = 480   // at least 3
) (
    input  logic                        clock,
    input  logic                        reset,         // synchronous, active high

    input  logic                        pixel_valid,
    input  logic [PIXEL_WIDTH-1:0]      pixel,

    // The nine pixels in reading order: 0 1 2 / 3 4 5 / 6 7 8.
    output logic                        window_valid,
    /* verilator lint_off ASCRANGE */  // counts upward to match reading order
    output logic [0:8][PIXEL_WIDTH-1:0] window
    /* verilator lint_on ASCRANGE */
);

    localparam int COLUMN_WIDTH = $clog2(IMAGE_WIDTH);
    localparam int ROW_WIDTH    = $clog2(IMAGE_HEIGHT);

    localparam logic [COLUMN_WIDTH-1:0] LAST_COLUMN = COLUMN_WIDTH'(IMAGE_WIDTH - 1);
    localparam logic [ROW_WIDTH-1:0]    LAST_ROW    = ROW_WIDTH'(IMAGE_HEIGHT - 1);

    // ------------------------------------------------------------------
    // Position of the pixel that is arriving now
    // ------------------------------------------------------------------
    logic [COLUMN_WIDTH-1:0] column;
    logic [ROW_WIDTH-1:0]    row;

    always_ff @(posedge clock) begin
        if (reset) begin
            column <= '0;
            row    <= '0;
        end else if (pixel_valid) begin
            if (column == LAST_COLUMN) begin
                column <= '0;
                // After the last row, start again at 0 for the next image.
                row    <= (row == LAST_ROW) ? '0 : row + 1'b1;
            end else begin
                column <= column + 1'b1;
            end
        end
    end

    // ------------------------------------------------------------------
    // The previous two rows
    // ------------------------------------------------------------------
    logic [PIXEL_WIDTH-1:0] pixel_one_row_above;
    logic [PIXEL_WIDTH-1:0] pixel_two_rows_above;

    line_buffer #(
        .PIXEL_WIDTH(PIXEL_WIDTH),
        .IMAGE_WIDTH(IMAGE_WIDTH)
    ) buffer_one_row_above (
        .clock       (clock),
        .column      (column),
        .write_enable(pixel_valid),
        .write_pixel (pixel),
        .read_pixel  (pixel_one_row_above)
    );

    // The old pixel leaving the first buffer moves on into this one.
    line_buffer #(
        .PIXEL_WIDTH(PIXEL_WIDTH),
        .IMAGE_WIDTH(IMAGE_WIDTH)
    ) buffer_two_rows_above (
        .clock       (clock),
        .column      (column),
        .write_enable(pixel_valid),
        .write_pixel (pixel_one_row_above),
        .read_pixel  (pixel_two_rows_above)
    );

    // ------------------------------------------------------------------
    // The 3x3 window: three shift registers, one per row
    // ------------------------------------------------------------------
    logic [PIXEL_WIDTH-1:0] top_left,    top_middle,    top_right;
    logic [PIXEL_WIDTH-1:0] middle_left, center,        middle_right;
    logic [PIXEL_WIDTH-1:0] bottom_left, bottom_middle, bottom_right;

    always_ff @(posedge clock) begin
        if (pixel_valid) begin
            top_left      <= top_middle;
            top_middle    <= top_right;
            top_right     <= pixel_two_rows_above;

            middle_left   <= center;
            center        <= middle_right;
            middle_right  <= pixel_one_row_above;

            bottom_left   <= bottom_middle;
            bottom_middle <= bottom_right;
            bottom_right  <= pixel;
        end
    end

    assign window = {top_left,    top_middle,    top_right,
                     middle_left, center,        middle_right,
                     bottom_left, bottom_middle, bottom_right};

    // ------------------------------------------------------------------
    // The window is complete once the arriving pixel has two rows above it
    // and two columns to its left. This also hides pixels left over from the
    // previous row or the previous image.
    // ------------------------------------------------------------------
    always_ff @(posedge clock) begin
        if (reset) begin
            window_valid <= 1'b0;
        end else begin
            window_valid <= pixel_valid && (row >= 2) && (column >= 2);
        end
    end

endmodule
