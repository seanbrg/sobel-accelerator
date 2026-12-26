// sobel_reference_pkg.sv
//
// Purpose: the reference model. It calculates the correct Sobel result so
//          that tests can compare the hardware against it.
//
// This is test code, not hardware. It is written as plainly as possible:
// loops, multiplication and 32-bit integers. The RTL will use shifts, narrow
// signals and pipeline stages instead. Because the two are written in
// different ways, the same mistake is unlikely to be made in both.

package sobel_reference_pkg;

    localparam int PIXEL_WIDTH     = 8;
    localparam int MAX_PIXEL_VALUE = 255;

    // A 3x3 block of pixels, numbered in reading order:
    //
    //     0 1 2
    //     3 4 5      window[3 * row + column]
    //     6 7 8
    //
    // It is one list of nine instead of window[row][column] because Icarus 12
    // cannot use loop variables to index a two-dimensional packed array.
    // The range counts upward (0:8) so that {a, b, c, ...} fills the window
    // in reading order too.
    typedef logic [0:8][PIXEL_WIDTH-1:0] window_t;

    // Horizontal kernel:      -1  0  +1
    //                         -2  0  +2
    //                         -1  0  +1
    function automatic int horizontal_weight(input int row, input int column);
        int strength;
        strength = (row == 1) ? 2 : 1;  // the middle row counts double
        case (column)
            0:       return -strength;
            2:       return strength;
            default: return 0;
        endcase
    endfunction

    // Vertical kernel:        -1  -2  -1
    //                          0   0   0
    //                         +1  +2  +1
    function automatic int vertical_weight(input int row, input int column);
        int strength;
        strength = (column == 1) ? 2 : 1;  // the middle column counts double
        case (row)
            0:       return -strength;
            2:       return strength;
            default: return 0;
        endcase
    endfunction

    // Gx: positive when the image gets brighter from left to right.
    function automatic int horizontal_gradient(input window_t window);
        int sum;
        sum = 0;
        for (int row = 0; row < 3; row++) begin
            for (int column = 0; column < 3; column++) begin
                // int'() makes the pixel a signed 32-bit number. Without it,
                // the unsigned pixel would make the whole product unsigned.
                sum += horizontal_weight(row, column) * int'(window[3 * row + column]);
            end
        end
        return sum;
    endfunction

    // Gy: positive when the image gets brighter from top to bottom.
    function automatic int vertical_gradient(input window_t window);
        int sum;
        sum = 0;
        for (int row = 0; row < 3; row++) begin
            for (int column = 0; column < 3; column++) begin
                sum += vertical_weight(row, column) * int'(window[3 * row + column]);
            end
        end
        return sum;
    endfunction

    function automatic int absolute_value(input int value);
        return (value < 0) ? -value : value;
    endfunction

    // The final output pixel: |Gx| + |Gy|, limited to 255.
    function automatic int sobel_magnitude(input window_t window);
        int magnitude;
        magnitude = absolute_value(horizontal_gradient(window))
                  + absolute_value(vertical_gradient(window));
        return (magnitude > MAX_PIXEL_VALUE) ? MAX_PIXEL_VALUE : magnitude;
    endfunction

endpackage
