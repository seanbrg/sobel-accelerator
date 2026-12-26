// window_generator_test.sv
//
// Purpose: self-checking test for rtl/window_generator.sv.
//
// How:     the checker module below keeps the whole image in memory. After
//          each pixel it knows whether a window should appear, and it can look
//          up the nine pixels directly. The test at the bottom of this file
//          runs one checker for each of several image sizes.
//
// Timing:  inputs change and outputs are checked on the falling clock edge.

`timescale 1ns / 1ps

module window_generator_checker #(
    parameter int IMAGE_WIDTH  = 5,
    parameter int IMAGE_HEIGHT = 4,
    parameter int FIRST_SEED   = 1
) (
    output logic finished,
    output int   error_count
);

    import sobel_reference_pkg::*;

    localparam int CLOCK_PERIOD       = 10;  // nanoseconds
    localparam int PIXEL_COUNT        = IMAGE_WIDTH * IMAGE_HEIGHT;
    localparam int WINDOWS_PER_IMAGE  = (IMAGE_WIDTH - 2) * (IMAGE_HEIGHT - 2);
    localparam int RANDOM_IMAGE_COUNT = 50;

    logic                   clock = 1'b0;
    logic                   reset;
    logic                   pixel_valid;
    logic [PIXEL_WIDTH-1:0] pixel;
    logic                   window_valid;
    window_t                window;

    logic [PIXEL_WIDTH-1:0] image [0:PIXEL_COUNT-1];
    int                     window_count;
    int                     random_seed = FIRST_SEED;

    window_generator #(
        .PIXEL_WIDTH (PIXEL_WIDTH),
        .IMAGE_WIDTH (IMAGE_WIDTH),
        .IMAGE_HEIGHT(IMAGE_HEIGHT)
    ) design_under_test (
        .clock       (clock),
        .reset       (reset),
        .pixel_valid (pixel_valid),
        .pixel       (pixel),
        .window_valid(window_valid),
        .window      (window)
    );

    always #(CLOCK_PERIOD / 2) clock = ~clock;

    // In the numbered image a pixel's value tells where it came from:
    // 23 is row 2, column 3. That makes the waveform easy to follow.
    task automatic make_numbered_image();
        for (int i = 0; i < PIXEL_COUNT; i++) begin
            image[i] = PIXEL_WIDTH'(10 * (i / IMAGE_WIDTH) + (i % IMAGE_WIDTH));
        end
    endtask

    task automatic make_random_image();
        for (int i = 0; i < PIXEL_COUNT; i++) begin
            image[i] = PIXEL_WIDTH'($random(random_seed));
        end
    endtask

    task automatic report_error(input string message);
        error_count++;
        $display("ERROR at %0t, %0dx%0d image: %s",
                 $time, IMAGE_WIDTH, IMAGE_HEIGHT, message);
    endtask

    // One cycle without a pixel. No window may appear.
    task automatic send_nothing();
        pixel_valid = 1'b0;
        pixel       = PIXEL_WIDTH'($random(random_seed));  // must be ignored
        @(negedge clock);
        if (window_valid !== 1'b0) report_error("window_valid is not 0 after an empty cycle");
    endtask

    // Send one pixel of the image, then check the window that ends there.
    task automatic send_pixel(input int row, input int column);
        logic    expected_valid;
        window_t expected_window;

        pixel_valid = 1'b1;
        pixel       = image[IMAGE_WIDTH * row + column];
        @(negedge clock);

        expected_valid = (row >= 2) && (column >= 2);
        if (window_valid !== expected_valid) begin
            report_error($sformatf("row %0d, column %0d: window_valid: expected %b, got %b",
                                   row, column, expected_valid, window_valid));
        end else if (expected_valid) begin
            window_count++;
            for (int i = 0; i < 9; i++) begin
                expected_window[i] =
                    image[IMAGE_WIDTH * (row - 2 + i / 3) + (column - 2 + i % 3)];
            end
            if (window !== expected_window) begin
                report_error($sformatf("row %0d, column %0d: window: expected %h, got %h",
                                       row, column, expected_window, window));
            end
        end
    endtask

    // With gaps, each pixel is preceded by 0 to 3 empty cycles.
    task automatic send_image(input logic use_gaps);
        window_count = 0;
        for (int row = 0; row < IMAGE_HEIGHT; row++) begin
            for (int column = 0; column < IMAGE_WIDTH; column++) begin
                if (use_gaps) begin
                    repeat ($unsigned($random(random_seed)) % 4) send_nothing();
                end
                send_pixel(row, column);
            end
        end
        if (window_count != WINDOWS_PER_IMAGE) begin
            report_error($sformatf("expected %0d windows, got %0d",
                                   WINDOWS_PER_IMAGE, window_count));
        end
    endtask

    task automatic apply_reset();
        reset       = 1'b1;
        pixel_valid = 1'b0;
        pixel       = '0;
        @(negedge clock);
        if (window_valid !== 1'b0) report_error("window_valid is not 0 after reset");
        reset = 1'b0;
    endtask

    initial begin
        finished    = 1'b0;
        error_count = 0;
        apply_reset();

        // The images follow each other directly, without a reset in between.
        make_numbered_image();
        send_image(1'b0);
        send_image(1'b1);

        for (int i = 0; i < RANDOM_IMAGE_COUNT; i++) begin
            make_random_image();
            send_image(i[0]);  // every second image has gaps
        end

        // Give up an image in its third row. The next one must be correct.
        make_random_image();
        for (int i = 0; i < 2 * IMAGE_WIDTH + 1; i++) begin
            send_pixel(i / IMAGE_WIDTH, i % IMAGE_WIDTH);
        end
        apply_reset();
        make_random_image();
        send_image(1'b0);

        pixel_valid = 1'b0;
        $display("%0dx%0d image: finished with %0d error(s)",
                 IMAGE_WIDTH, IMAGE_HEIGHT, error_count);
        finished = 1'b1;
    end

endmodule


module window_generator_test;

    logic small_finished, smallest_finished, wide_finished, tall_finished;
    int   small_errors,   smallest_errors,   wide_errors,   tall_errors;

    // The saved waveform layout shows this one.
    window_generator_checker #(.IMAGE_WIDTH(5), .IMAGE_HEIGHT(4), .FIRST_SEED(1))
        small_image    (.finished(small_finished),    .error_count(small_errors));

    window_generator_checker #(.IMAGE_WIDTH(3), .IMAGE_HEIGHT(3), .FIRST_SEED(2))
        smallest_image (.finished(smallest_finished), .error_count(smallest_errors));

    window_generator_checker #(.IMAGE_WIDTH(16), .IMAGE_HEIGHT(3), .FIRST_SEED(3))
        wide_image     (.finished(wide_finished),     .error_count(wide_errors));

    window_generator_checker #(.IMAGE_WIDTH(3), .IMAGE_HEIGHT(9), .FIRST_SEED(4))
        tall_image     (.finished(tall_finished),     .error_count(tall_errors));

    int total_errors;

    initial begin
        $timeformat(-9, 0, " ns", 0);
        $dumpfile("build/window_generator_test.fst");
        $dumpvars(0, window_generator_test);

        wait (small_finished === 1'b1 && smallest_finished === 1'b1 &&
              wide_finished  === 1'b1 && tall_finished     === 1'b1);

        total_errors = small_errors + smallest_errors + wide_errors + tall_errors;
        if (total_errors == 0) begin
            $display("PASS: window_generator_test");
            $finish;
        end else begin
            $fatal(1, "FAIL: window_generator_test had %0d error(s)", total_errors);
        end
    end

endmodule
