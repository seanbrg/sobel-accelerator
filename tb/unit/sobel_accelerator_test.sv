// sobel_accelerator_test.sv
//
// Purpose: first test of the complete accelerator: whole images go in, and
//          every output pixel is compared with the reference model.
//
// How:     three things run side by side, as in a real system:
//            - the sender (task send_image) offers pixels,
//            - the receiver sets output_ready, with adjustable speed,
//            - the checker compares each output with a list of expected pixels.
//
// Timing:  the sender and receiver change signals on the falling clock edge.
//          The checker looks at them on the rising edge, when pixels move.

`timescale 1ns / 1ps

module sobel_accelerator_test;

    import sobel_reference_pkg::*;

    localparam int CLOCK_PERIOD       = 10;  // nanoseconds
    localparam int IMAGE_WIDTH        = 12;
    localparam int IMAGE_HEIGHT       = 10;
    localparam int FIFO_DEPTH         = 16;
    localparam int PIXEL_COUNT        = IMAGE_WIDTH * IMAGE_HEIGHT;
    localparam int RESULT_COUNT       = (IMAGE_WIDTH - 2) * (IMAGE_HEIGHT - 2);
    localparam int RANDOM_IMAGE_COUNT = 50;
    localparam int TIMEOUT_CYCLES     = 100_000;

    logic                   clock = 1'b0;
    logic                   reset;
    logic                   input_valid;
    logic                   input_ready;
    logic [PIXEL_WIDTH-1:0] input_pixel;
    logic                   output_valid;
    logic                   output_ready = 1'b0;
    logic [PIXEL_WIDTH-1:0] output_pixel;

    logic [PIXEL_WIDTH-1:0] image [0:PIXEL_COUNT-1];
    int                     expected_pixels [$];

    int   receiver_speed_percent = 100;  // chance to be ready in each cycle
    logic print_results          = 1'b0;

    int error_count         = 0;
    int checked_count       = 0;
    int highest_entry_count = 0;
    int random_seed         = 1;  // the same seed repeats the same test

    sobel_accelerator #(
        .PIXEL_WIDTH (PIXEL_WIDTH),
        .IMAGE_WIDTH (IMAGE_WIDTH),
        .IMAGE_HEIGHT(IMAGE_HEIGHT),
        .FIFO_DEPTH  (FIFO_DEPTH)
    ) design_under_test (
        .clock       (clock),
        .reset       (reset),
        .input_valid (input_valid),
        .input_ready (input_ready),
        .input_pixel (input_pixel),
        .output_valid(output_valid),
        .output_ready(output_ready),
        .output_pixel(output_pixel)
    );

    always #(CLOCK_PERIOD / 2) clock = ~clock;

    function automatic int random_below(input int limit);
        return int'($unsigned($random(random_seed)) % limit);
    endfunction

    task automatic report_error(input string message);
        error_count++;
        $display("ERROR at %0t: %s", $time, message);
    endtask

    // ------------------------------------------------------------------
    // Receiver
    // ------------------------------------------------------------------
    always @(negedge clock) begin
        output_ready = (random_below(100) < receiver_speed_percent);
    end

    // ------------------------------------------------------------------
    // Checker
    // ------------------------------------------------------------------
    always @(posedge clock) begin
        if (!reset && output_valid && output_ready) begin
            check_output_pixel();
        end
    end

    task automatic check_output_pixel();
        int expected;
        if (expected_pixels.size() == 0) begin
            report_error($sformatf("unexpected extra output %0d", output_pixel));
        end else begin
            expected = expected_pixels.pop_front();
            if (output_pixel !== PIXEL_WIDTH'(expected)) begin
                report_error($sformatf("output %0d: expected %0d, got %0d",
                                       checked_count, expected, output_pixel));
            end
            if (print_results) begin
                $write("%4d", output_pixel);
                if (checked_count % (IMAGE_WIDTH - 2) == IMAGE_WIDTH - 3) $write("\n");
            end
            checked_count++;
        end
    endtask

    // Looks inside the design: a result must never meet a full FIFO.
    always @(posedge clock) begin
        if (!reset) begin
            if (design_under_test.result_valid && !design_under_test.fifo_write_ready) begin
                report_error("FIFO overflow, a result was lost");
            end
            if (int'(design_under_test.fifo_entry_count) > highest_entry_count) begin
                highest_entry_count = int'(design_under_test.fifo_entry_count);
            end
        end
    end

    // ------------------------------------------------------------------
    // Images
    // ------------------------------------------------------------------
    // Dark (10) with a bright block (60) in the middle.
    task automatic make_block_image();
        for (int row = 0; row < IMAGE_HEIGHT; row++) begin
            for (int column = 0; column < IMAGE_WIDTH; column++) begin
                image[IMAGE_WIDTH * row + column] =
                    (row >= 3 && row <= 6 && column >= 3 && column <= 8) ? 8'd60 : 8'd10;
            end
        end
    endtask

    task automatic make_random_image();
        for (int i = 0; i < PIXEL_COUNT; i++) begin
            image[i] = PIXEL_WIDTH'($random(random_seed));
        end
    endtask

    task automatic print_image();
        for (int i = 0; i < PIXEL_COUNT; i++) begin
            $write("%4d", image[i]);
            if (i % IMAGE_WIDTH == IMAGE_WIDTH - 1) $write("\n");
        end
    endtask

    // Ask the reference model for every result of the current image.
    task automatic add_expected_pixels();
        window_t window;
        for (int top = 0; top < IMAGE_HEIGHT - 2; top++) begin
            for (int left = 0; left < IMAGE_WIDTH - 2; left++) begin
                for (int i = 0; i < 9; i++) begin
                    window[i] = image[IMAGE_WIDTH * (top + i / 3) + (left + i % 3)];
                end
                expected_pixels.push_back(sobel_magnitude(window));
            end
        end
    endtask

    // ------------------------------------------------------------------
    // Sender
    // ------------------------------------------------------------------
    // Before each pixel, wait 0 to largest_gap cycles.
    task automatic send_image(input int largest_gap);
        add_expected_pixels();
        for (int i = 0; i < PIXEL_COUNT; i++) begin
            repeat (random_below(largest_gap + 1)) @(negedge clock);
            input_valid = 1'b1;
            input_pixel = image[i];
            // Keep offering the same pixel until it is accepted.
            @(posedge clock);
            while (!input_ready) @(posedge clock);
            @(negedge clock);
            input_valid = 1'b0;
        end
    endtask

    // Wait for the last results, then watch a little longer for extra ones.
    task automatic wait_until_finished();
        while (expected_pixels.size() > 0) @(negedge clock);
        repeat (20) @(negedge clock);
    endtask

    // ------------------------------------------------------------------
    // The tests
    // ------------------------------------------------------------------
    task automatic test_block_image();
        time start_time;
        int  cycle_count;

        $display("--- Test 1: block image, receiver always ready ---");
        make_block_image();
        $display("Input image:");
        print_image();
        $display("Output image:");
        print_results = 1'b1;
        start_time    = $time;
        send_image(0);
        cycle_count = int'(($time - start_time) / CLOCK_PERIOD);
        wait_until_finished();
        print_results = 1'b0;

        $display("%0d pixels accepted in %0d cycles", PIXEL_COUNT, cycle_count);
        if (cycle_count != PIXEL_COUNT) report_error("not one pixel per cycle");
    endtask

    task automatic test_stalled_receiver();
        $display("--- Test 2: receiver stops completely, then continues ---");
        make_random_image();
        receiver_speed_percent = 0;
        fork
            send_image(0);
            begin
                repeat (100) @(negedge clock);
                if (input_ready !== 1'b0) report_error("input_ready should be 0 by now");
                $display("input_ready = %b with %0d results waiting in the FIFO",
                         input_ready, design_under_test.fifo_entry_count);
                receiver_speed_percent = 100;
            end
        join
        wait_until_finished();
    endtask

    task automatic test_random_images();
        $display("--- Test 3: %0d random images, varying receiver speed ---",
                 RANDOM_IMAGE_COUNT);
        for (int i = 0; i < RANDOM_IMAGE_COUNT; i++) begin
            make_random_image();
            receiver_speed_percent = 10 + random_below(91);  // 10% to 100%
            send_image(i[0] ? 3 : 0);                        // every second one with gaps
        end
        wait_until_finished();
    endtask

    initial begin
        $timeformat(-9, 0, " ns", 0);
        $dumpfile("build/sobel_accelerator_test.fst");
        $dumpvars(0, sobel_accelerator_test);

        reset       = 1'b1;
        input_valid = 1'b0;
        input_pixel = '0;
        repeat (2) @(negedge clock);
        reset = 1'b0;

        test_block_image();
        test_stalled_receiver();
        test_random_images();

        if (checked_count != RESULT_COUNT * (2 + RANDOM_IMAGE_COUNT)) begin
            report_error("wrong total number of results");
        end
        if (highest_entry_count != FIFO_DEPTH) begin
            report_error("the FIFO was never completely full, so the limit was not tested");
        end

        $display("%0d results checked, highest FIFO level %0d of %0d",
                 checked_count, highest_entry_count, FIFO_DEPTH);
        if (error_count == 0) begin
            $display("PASS: sobel_accelerator_test");
            $finish;
        end else begin
            $fatal(1, "FAIL: sobel_accelerator_test had %0d error(s)", error_count);
        end
    end

    // If traffic gets stuck, fail instead of running forever.
    initial begin
        repeat (TIMEOUT_CYCLES) @(posedge clock);
        $fatal(1, "FAIL: sobel_accelerator_test timed out");
    end

endmodule
