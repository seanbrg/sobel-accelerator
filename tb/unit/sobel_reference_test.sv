// sobel_reference_test.sv
//
// Purpose: checks the reference model itself. Every later test trusts it, so
//          it has to be right. Two kinds of check are used:
//            1. Values worked out by hand in docs/01_sobel_by_hand.md.
//            2. Rules that must hold for any window, tried on random windows.
//
// Timing:  there is no clock, because the model is plain calculation. The
//          #10 delays only spread the results out so they show up in GTKWave.

`timescale 1ns / 1ps

module sobel_reference_test;

    import sobel_reference_pkg::*;

    localparam int IMAGE_SIZE          = 5;
    localparam int OUTPUT_SIZE         = IMAGE_SIZE - 2;  // borders are dropped
    localparam int RANDOM_WINDOW_COUNT = 1000;

    // A dark image with a bright block in the bottom-right corner.
    // Pixels are listed in reading order: image[IMAGE_SIZE * row + column].
    logic [0:IMAGE_SIZE*IMAGE_SIZE-1][PIXEL_WIDTH-1:0] example_image = {
        8'd10, 8'd10, 8'd10, 8'd10, 8'd10,
        8'd10, 8'd10, 8'd10, 8'd10, 8'd10,
        8'd10, 8'd10, 8'd60, 8'd60, 8'd60,
        8'd10, 8'd10, 8'd60, 8'd60, 8'd60,
        8'd10, 8'd10, 8'd60, 8'd60, 8'd60
    };

    // Worked out by hand in the lesson. The center is 300, limited to 255.
    logic [0:OUTPUT_SIZE*OUTPUT_SIZE-1][PIXEL_WIDTH-1:0] example_result = {
        8'd100, 8'd200, 8'd200,
        8'd200, 8'd255, 8'd200,
        8'd200, 8'd200, 8'd0
    };

    // Module-level signals, so they are visible in GTKWave.
    window_t window;
    int      gradient_x;
    int      gradient_y;
    int      magnitude;

    // The same nine pixels with a name each. The test does not need them; they
    // exist only because the packed window is hard to read in GTKWave.
    wire [PIXEL_WIDTH-1:0] pixel_top_left      = window[0];
    wire [PIXEL_WIDTH-1:0] pixel_top_middle    = window[1];
    wire [PIXEL_WIDTH-1:0] pixel_top_right     = window[2];
    wire [PIXEL_WIDTH-1:0] pixel_middle_left   = window[3];
    wire [PIXEL_WIDTH-1:0] pixel_center        = window[4];
    wire [PIXEL_WIDTH-1:0] pixel_middle_right  = window[5];
    wire [PIXEL_WIDTH-1:0] pixel_bottom_left   = window[6];
    wire [PIXEL_WIDTH-1:0] pixel_bottom_middle = window[7];
    wire [PIXEL_WIDTH-1:0] pixel_bottom_right  = window[8];

    int error_count = 0;
    int random_seed = 1;  // the same seed gives the same windows every run

    task automatic calculate(input window_t new_window);
        window     = new_window;
        gradient_x = horizontal_gradient(new_window);
        gradient_y = vertical_gradient(new_window);
        magnitude  = sobel_magnitude(new_window);
        #10;
    endtask

    task automatic check_value(input int actual, input int expected, input string name);
        if (actual !== expected) begin
            error_count++;
            $display("ERROR at %0t: %s: expected %0d, got %0d",
                     $time, name, expected, actual);
        end
    endtask

    task automatic check_window(
        input window_t new_window,
        input int      expected_gradient_x,
        input int      expected_gradient_y,
        input int      expected_magnitude,
        input string   name
    );
        calculate(new_window);
        check_value(gradient_x, expected_gradient_x, {name, ", Gx"});
        check_value(gradient_y, expected_gradient_y, {name, ", Gy"});
        check_value(magnitude,  expected_magnitude,  {name, ", magnitude"});
        $display("%s: Gx = %0d, Gy = %0d, magnitude = %0d",
                 name, gradient_x, gradient_y, magnitude);
    endtask

    // Slide the 3x3 window over the image, as the hardware will do later.
    task automatic check_example_image();
        window_t image_window;
        for (int top = 0; top < OUTPUT_SIZE; top++) begin
            for (int left = 0; left < OUTPUT_SIZE; left++) begin
                for (int row = 0; row < 3; row++) begin
                    for (int column = 0; column < 3; column++) begin
                        image_window[3 * row + column] =
                            example_image[IMAGE_SIZE * (top + row) + (left + column)];
                    end
                end
                calculate(image_window);
                check_value(magnitude, int'(example_result[OUTPUT_SIZE * top + left]),
                            $sformatf("example output (row %0d, column %0d)", top, left));
                $write("%5d", magnitude);
            end
            $write("\n");
        end
    endtask

    // These rules follow from the definition of the filter, so they can be
    // checked without knowing the correct answer for each random window.
    task automatic check_rules_on_random_windows();
        window_t original;
        window_t inverted;
        window_t transposed;
        int      original_gradient_x;
        int      original_gradient_y;

        repeat (RANDOM_WINDOW_COUNT) begin
            for (int pixel = 0; pixel < 9; pixel++) begin
                original[pixel] = 8'($random(random_seed));
            end
            for (int row = 0; row < 3; row++) begin
                for (int column = 0; column < 3; column++) begin
                    inverted[3 * row + column]   = 8'd255 - original[3 * row + column];
                    transposed[3 * row + column] = original[3 * column + row];
                end
            end

            calculate(original);
            original_gradient_x = gradient_x;
            original_gradient_y = gradient_y;

            // Swapping dark and bright flips the direction of each edge.
            calculate(inverted);
            check_value(gradient_x, -original_gradient_x, "inverted window, Gx");
            check_value(gradient_y, -original_gradient_y, "inverted window, Gy");

            // Swapping rows and columns swaps the two directions.
            calculate(transposed);
            check_value(gradient_x, original_gradient_y, "transposed window, Gx");
            check_value(gradient_y, original_gradient_x, "transposed window, Gy");
        end
    endtask

    initial begin
        $timeformat(-9, 0, " ns", 0);
        $dumpfile("build/sobel_reference_test.fst");
        $dumpvars(0, sobel_reference_test);

        $display("--- Single windows ---");
        check_window({8'd77, 8'd77, 8'd77,
                      8'd77, 8'd77, 8'd77,
                      8'd77, 8'd77, 8'd77}, 0, 0, 0, "flat");
        check_window({8'd10, 8'd10, 8'd30,
                      8'd10, 8'd10, 8'd30,
                      8'd10, 8'd10, 8'd30}, 80, 0, 80, "brighter to the right");
        check_window({8'd30, 8'd10, 8'd10,
                      8'd30, 8'd10, 8'd10,
                      8'd30, 8'd10, 8'd10}, -80, 0, 80, "darker to the right");
        check_window({8'd30, 8'd30, 8'd30,
                      8'd10, 8'd10, 8'd10,
                      8'd10, 8'd10, 8'd10}, 0, -80, 80, "darker to the bottom");
        check_window({8'd0,   8'd0,   8'd0,
                      8'd0,   8'd0,   8'd255,
                      8'd0,   8'd255, 8'd255}, 765, 765, 255, "largest possible sum");
        // Either side of the limit: 254 must pass through, 256 must not.
        check_window({8'd0, 8'd0, 8'd0,
                      8'd0, 8'd0, 8'd127,
                      8'd0, 8'd0, 8'd0}, 254, 0, 254, "just below the limit");
        check_window({8'd0, 8'd0, 8'd0,
                      8'd0, 8'd0, 8'd128,
                      8'd0, 8'd0, 8'd0}, 256, 0, 255, "just above the limit");

        $display("--- 5x5 example image ---");
        check_example_image();

        $display("--- Rules on %0d random windows, seed %0d ---",
                 RANDOM_WINDOW_COUNT, random_seed);
        check_rules_on_random_windows();

        if (error_count == 0) begin
            $display("PASS: sobel_reference_test");
            $finish;
        end else begin
            $fatal(1, "FAIL: sobel_reference_test had %0d error(s)", error_count);
        end
    end

endmodule
