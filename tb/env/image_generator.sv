// image_generator.sv
//
// Purpose: GENERATOR. Creates the test images. It knows nothing about clocks,
//          handshakes or the design.
//
// Use:     call make_image("checkerboard"), then read the pixels from image[].

`timescale 1ns / 1ps

module image_generator #(
    parameter int IMAGE_WIDTH  = 12,
    parameter int IMAGE_HEIGHT = 10
);

    import sobel_reference_pkg::*;

    localparam int PIXEL_COUNT      = IMAGE_WIDTH * IMAGE_HEIGHT;
    localparam int IMAGE_KIND_COUNT = 9;

    localparam logic [PIXEL_WIDTH-1:0] DARK   = 8'd10;
    localparam logic [PIXEL_WIDTH-1:0] BRIGHT = 8'd60;

    // In reading order: image[IMAGE_WIDTH * row + column].
    logic [PIXEL_WIDTH-1:0] image [0:PIXEL_COUNT-1];

    int random_seed = 1;

    // Lets a test go through all kinds of image with a loop.
    function automatic string image_name(input int index);
        case (index)
            0:       return "flat";
            1:       return "bright_right";
            2:       return "bright_left";
            3:       return "bright_bottom";
            4:       return "bright_top";
            5:       return "checkerboard";
            6:       return "gradient";
            7:       return "extremes";
            8:       return "random";
            default: return "unknown";
        endcase
    endfunction

    function automatic logic is_known_image(input string name);
        for (int i = 0; i < IMAGE_KIND_COUNT; i++) begin
            if (name == image_name(i)) return 1'b1;
        end
        return 1'b0;
    endfunction

    task automatic make_image(input string name);
        for (int row = 0; row < IMAGE_HEIGHT; row++) begin
            for (int column = 0; column < IMAGE_WIDTH; column++) begin
                image[IMAGE_WIDTH * row + column] = make_pixel(name, row, column);
            end
        end
    endtask

    function automatic logic [PIXEL_WIDTH-1:0] make_pixel(
        input string name,
        input int    row,
        input int    column
    );
        logic is_right;
        logic is_bottom;
        is_right  = (column >= IMAGE_WIDTH / 2);
        is_bottom = (row >= IMAGE_HEIGHT / 2);

        if (name == "flat")          return BRIGHT;
        if (name == "bright_right")  return is_right  ? BRIGHT : DARK;
        if (name == "bright_left")   return is_right  ? DARK   : BRIGHT;
        if (name == "bright_bottom") return is_bottom ? BRIGHT : DARK;
        if (name == "bright_top")    return is_bottom ? DARK   : BRIGHT;

        // Squares of 2x2 pixels. Squares of a single pixel would be a useless
        // test: opposite sides of each window are equal, so all results are 0.
        if (name == "checkerboard") begin
            return ((row / 2 + column / 2) % 2 == 0) ? DARK : BRIGHT;
        end

        // Slowly brighter to the right and downward: every result is 64.
        if (name == "gradient") return PIXEL_WIDTH'(3 * column + 5 * row);

        // Only black and white, at random: large sums and saturation.
        if (name == "extremes") return ($random(random_seed) < 0) ? 8'd0 : 8'd255;

        if (name == "random") return PIXEL_WIDTH'($random(random_seed));

        $fatal(1, "image_generator: unknown image \"%s\"", name);
        return '0;
    endfunction

endmodule
