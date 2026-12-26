// sobel_core.sv
//
// Purpose: calculates one Sobel output pixel from one 3x3 window of pixels.
//
//              output = |Gx| + |Gy|, limited to the largest pixel value
//
// Timing:  a pipeline with 3 stages. A result appears 3 rising clock edges
//          after its window was accepted (latency), but a new window can
//          enter on every clock cycle (throughput).
//
//            stage 1: add up the four sides of the window
//            stage 2: subtract opposite sides to get Gx and Gy
//            stage 3: add the absolute values and limit the result
//
// The pipeline never stops, so there is no "ready" signal here. The top level
// makes sure that there is always room for the results.

module sobel_core #(
    parameter int PIXEL_WIDTH = 8
) (
    input  logic                        clock,
    input  logic                        reset,         // synchronous, active high

    // The nine pixels in reading order: 0 1 2 / 3 4 5 / 6 7 8.
    input  logic                        window_valid,
    // Two lint warnings are switched off on purpose: the range counts upward to
    // match reading order, and the center pixel is not used by Sobel.
    /* verilator lint_off ASCRANGE */
    /* verilator lint_off UNUSEDSIGNAL */
    input  logic [0:8][PIXEL_WIDTH-1:0] window,
    /* verilator lint_on UNUSEDSIGNAL */
    /* verilator lint_on ASCRANGE */

    output logic                        result_valid,
    output logic [PIXEL_WIDTH-1:0]      result_pixel
);

    // One side is at most 4 * 255 = 1020, which needs 2 bits more than a pixel.
    localparam int SUM_WIDTH      = PIXEL_WIDTH + 2;
    // A gradient is -1020 to +1020, which needs one more bit for the sign.
    localparam int GRADIENT_WIDTH = SUM_WIDTH + 1;

    localparam logic [PIXEL_WIDTH-1:0] MAX_PIXEL_VALUE = '1;  // all ones: 255

    // ------------------------------------------------------------------
    // Give each pixel a name. This is only wiring and costs no hardware.
    // The center pixel (window[4]) is missing because its weight is 0 in
    // both kernels.
    // ------------------------------------------------------------------
    logic [PIXEL_WIDTH-1:0] top_left,    top_middle,    top_right;
    logic [PIXEL_WIDTH-1:0] middle_left,                middle_right;
    logic [PIXEL_WIDTH-1:0] bottom_left, bottom_middle, bottom_right;

    assign top_left      = window[0];
    assign top_middle    = window[1];
    assign top_right     = window[2];
    assign middle_left   = window[3];
    assign middle_right  = window[5];
    assign bottom_left   = window[6];
    assign bottom_middle = window[7];
    assign bottom_right  = window[8];

    // first + 2 * middle + last.
    // Doubling is done by adding a 0 bit on the right, so no multiplier is
    // needed. SUM_WIDTH'() widens each value first so that no carry is lost.
    function automatic logic [SUM_WIDTH-1:0] weighted_sum(
        input logic [PIXEL_WIDTH-1:0] first,
        input logic [PIXEL_WIDTH-1:0] middle,
        input logic [PIXEL_WIDTH-1:0] last
    );
        return SUM_WIDTH'(first) + SUM_WIDTH'({middle, 1'b0}) + SUM_WIDTH'(last);
    endfunction

    function automatic logic [GRADIENT_WIDTH-1:0] absolute_value(
        input logic signed [GRADIENT_WIDTH-1:0] value
    );
        return (value < 0) ? -value : value;
    endfunction

    // ------------------------------------------------------------------
    // Stage 1: weighted sum of each side
    // ------------------------------------------------------------------
    logic                 stage1_valid;
    logic [SUM_WIDTH-1:0] left_sum;
    logic [SUM_WIDTH-1:0] right_sum;
    logic [SUM_WIDTH-1:0] top_sum;
    logic [SUM_WIDTH-1:0] bottom_sum;

    always_ff @(posedge clock) begin
        left_sum   <= weighted_sum(top_left,    middle_left,   bottom_left);
        right_sum  <= weighted_sum(top_right,   middle_right,  bottom_right);
        top_sum    <= weighted_sum(top_left,    top_middle,    top_right);
        bottom_sum <= weighted_sum(bottom_left, bottom_middle, bottom_right);
    end

    // ------------------------------------------------------------------
    // Stage 2: the two gradients
    // ------------------------------------------------------------------
    logic                             stage2_valid;
    logic signed [GRADIENT_WIDTH-1:0] gradient_x;
    logic signed [GRADIENT_WIDTH-1:0] gradient_y;

    // The sums are unsigned. Putting a 0 in front makes room for a sign bit,
    // so $signed() cannot mistake a large sum for a negative number.
    always_ff @(posedge clock) begin
        gradient_x <= $signed({1'b0, right_sum})  - $signed({1'b0, left_sum});
        gradient_y <= $signed({1'b0, bottom_sum}) - $signed({1'b0, top_sum});
    end

    // ------------------------------------------------------------------
    // Stage 3: magnitude, limited to the largest pixel value (saturation)
    // ------------------------------------------------------------------
    // For 8-bit pixels the sum is at most 1530, so it fits in 11 bits.
    logic [GRADIENT_WIDTH-1:0] magnitude;

    assign magnitude = absolute_value(gradient_x) + absolute_value(gradient_y);

    always_ff @(posedge clock) begin
        if (magnitude > GRADIENT_WIDTH'(MAX_PIXEL_VALUE)) begin
            result_pixel <= MAX_PIXEL_VALUE;
        end else begin
            result_pixel <= magnitude[PIXEL_WIDTH-1:0];
        end
    end

    // ------------------------------------------------------------------
    // The valid bits travel next to the data, one stage per clock cycle.
    // Only these need a reset: data is ignored while its valid bit is 0.
    // ------------------------------------------------------------------
    always_ff @(posedge clock) begin
        if (reset) begin
            stage1_valid <= 1'b0;
            stage2_valid <= 1'b0;
            result_valid <= 1'b0;
        end else begin
            stage1_valid <= window_valid;
            stage2_valid <= stage1_valid;
            result_valid <= stage2_valid;
        end
    end

endmodule
