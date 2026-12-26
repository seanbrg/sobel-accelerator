// sobel_tb_top.sv
//
// Purpose: the top of the test environment. It connects all the parts to the
//          design and runs the scenario that was asked for.
//
//   generator --> driver --> [ DESIGN ] --> receiver
//                        |              |
//                 input monitor   output monitor
//                        |              |
//                        +> scoreboard <+          assertions watch it all
//
// Options (the Makefile passes them on):
//   +SCENARIO=<name>   an image name from image_generator.sv, or "stalled",
//                      or "all" (the default)
//   +SEED=<number>     start value for all random numbers (default 1)
//   +SPOIL             make one expected value wrong, to test the scoreboard

`timescale 1ns / 1ps

module sobel_tb_top;

    import sobel_reference_pkg::*;

    parameter int IMAGE_WIDTH  = 12;
    parameter int IMAGE_HEIGHT = 10;
    parameter int FIFO_DEPTH   = 16;

    localparam int CLOCK_PERIOD   = 10;  // nanoseconds
    localparam int PIXEL_COUNT    = IMAGE_WIDTH * IMAGE_HEIGHT;
    localparam int RESULT_COUNT   = (IMAGE_WIDTH - 2) * (IMAGE_HEIGHT - 2);
    localparam int TIMEOUT_CYCLES = 100_000;

    // ------------------------------------------------------------------
    // Clock, reset and the signals of the design
    // ------------------------------------------------------------------
    logic                   clock = 1'b0;
    logic                   reset = 1'b1;
    logic                   input_valid;
    logic                   input_ready;
    logic [PIXEL_WIDTH-1:0] input_pixel;
    logic                   output_valid;
    logic                   output_ready;
    logic [PIXEL_WIDTH-1:0] output_pixel;

    always #(CLOCK_PERIOD / 2) clock = ~clock;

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

    // ------------------------------------------------------------------
    // The parts of the environment
    // ------------------------------------------------------------------
    image_generator #(
        .IMAGE_WIDTH (IMAGE_WIDTH),
        .IMAGE_HEIGHT(IMAGE_HEIGHT)
    ) generator ();

    pixel_driver driver (
        .clock      (clock),
        .input_valid(input_valid),
        .input_ready(input_ready),
        .input_pixel(input_pixel)
    );

    output_receiver receiver (
        .clock       (clock),
        .output_ready(output_ready)
    );

    logic                   input_seen;
    logic [PIXEL_WIDTH-1:0] seen_input_pixel;
    logic                   output_seen;
    logic [PIXEL_WIDTH-1:0] seen_output_pixel;

    handshake_monitor input_monitor (
        .clock     (clock),
        .reset     (reset),
        .valid     (input_valid),
        .ready     (input_ready),
        .pixel     (input_pixel),
        .pixel_seen(input_seen),
        .seen_pixel(seen_input_pixel)
    );

    handshake_monitor output_monitor (
        .clock     (clock),
        .reset     (reset),
        .valid     (output_valid),
        .ready     (output_ready),
        .pixel     (output_pixel),
        .pixel_seen(output_seen),
        .seen_pixel(seen_output_pixel)
    );

    sobel_scoreboard #(
        .IMAGE_WIDTH (IMAGE_WIDTH),
        .IMAGE_HEIGHT(IMAGE_HEIGHT)
    ) scoreboard (
        .clock       (clock),
        .reset       (reset),
        .input_seen  (input_seen),
        .input_pixel (seen_input_pixel),
        .output_seen (output_seen),
        .output_pixel(seen_output_pixel)
    );

    sobel_assertions #(
        .FIFO_DEPTH(FIFO_DEPTH)
    ) assertions (
        .clock           (clock),
        .reset           (reset),
        .input_valid     (input_valid),
        .input_ready     (input_ready),
        .input_pixel     (input_pixel),
        .output_valid    (output_valid),
        .output_ready    (output_ready),
        .output_pixel    (output_pixel),
        .fifo_write_valid(design_under_test.result_valid),
        .fifo_write_ready(design_under_test.fifo_write_ready),
        .fifo_entry_count(design_under_test.fifo_entry_count)
    );

    // ------------------------------------------------------------------
    // Building blocks for scenarios
    // ------------------------------------------------------------------
    int images_sent      = 0;
    int test_error_count  = 0;  // errors found by this file

    task automatic report_error(input string message);
        test_error_count++;
        $display("ERROR at %0t: test: %s", $time, message);
    endtask

    task automatic apply_reset();
        reset = 1'b1;
        repeat (2) @(negedge clock);
        reset = 1'b0;
    endtask

    // Generator makes the image, driver sends it.
    task automatic send_image(input string image_name);
        generator.make_image(image_name);
        for (int i = 0; i < PIXEL_COUNT; i++) driver.send_pixel(generator.image[i]);
        images_sent++;
    endtask

    // Wait for the last result, then a little longer to notice extra ones.
    task automatic wait_until_finished();
        repeat (5) @(negedge clock);  // let the last pixel reach the scoreboard
        while (scoreboard.waiting_count() > 0) @(negedge clock);
        repeat (20) @(negedge clock);
    endtask

    // ------------------------------------------------------------------
    // Scenarios
    // ------------------------------------------------------------------
    // Send one image to a fast receiver, and again to a slow one with gaps.
    task automatic run_image_scenario(input string image_name);
        $display("scenario %s", image_name);
        receiver.speed_percent = 100;
        driver.largest_gap     = 0;
        send_image(image_name);
        wait_until_finished();

        receiver.speed_percent = 30;
        driver.largest_gap     = 2;
        send_image(image_name);
        wait_until_finished();
    endtask

    // The receiver stops completely for a while in the middle of an image.
    task automatic run_stalled_scenario();
        $display("scenario stalled");
        receiver.speed_percent = 0;
        driver.largest_gap     = 0;
        fork
            send_image("random");
            begin
                repeat (100) @(negedge clock);
                // An image with few results fits into the FIFO completely.
                if (RESULT_COUNT > FIFO_DEPTH && input_ready !== 1'b0) begin
                    report_error("input_ready should be 0 after a long stall");
                end
                receiver.speed_percent = 100;
            end
        join
        wait_until_finished();
    endtask

    task automatic run_scenario(input string scenario);
        if (scenario == "all") begin
            for (int i = 0; i < generator.IMAGE_KIND_COUNT; i++) begin
                run_image_scenario(generator.image_name(i));
            end
            run_stalled_scenario();
        end else if (scenario == "stalled") begin
            run_stalled_scenario();
        end else if (generator.is_known_image(scenario)) begin
            run_image_scenario(scenario);
        end else begin
            $fatal(1, "FAIL: unknown scenario \"%s\"", scenario);
        end
    endtask

    // ------------------------------------------------------------------
    // Main program
    // ------------------------------------------------------------------
    task automatic report_result();
        int total_errors;

        if (scoreboard.accepted_count != images_sent * PIXEL_COUNT) begin
            report_error("wrong number of pixels accepted");
        end
        if (scoreboard.checked_count != images_sent * RESULT_COUNT) begin
            report_error("wrong number of results");
        end

        total_errors = scoreboard.error_count + assertions.error_count + test_error_count;
        $display("%0d images sent, %0d results checked", images_sent, scoreboard.checked_count);
        $display("errors: scoreboard %0d, assertions %0d, test %0d",
                 scoreboard.error_count, assertions.error_count, test_error_count);
        if (total_errors == 0) begin
            $display("PASS");
            $finish;
        end else begin
            $fatal(1, "FAIL: %0d error(s)", total_errors);
        end
    endtask

    string scenario;
    int    seed;

    initial begin
        $timeformat(-9, 0, " ns", 0);
        $dumpfile("build/sobel_tb_top.fst");
        $dumpvars(0, sobel_tb_top);

        if (!$value$plusargs("SCENARIO=%s", scenario)) scenario = "all";
        if (!$value$plusargs("SEED=%d", seed))         seed     = 1;
        $display("image %0dx%0d, scenario %s, seed %0d",
                 IMAGE_WIDTH, IMAGE_HEIGHT, scenario, seed);

        // Each part gets its own sequence of random numbers.
        generator.random_seed = seed;
        driver.random_seed    = seed + 1000;
        receiver.random_seed  = seed + 2000;
        scoreboard.spoil_next_expected_pixel = $test$plusargs("SPOIL") != 0;

        apply_reset();
        run_scenario(scenario);
        report_result();
    end

    // If traffic gets stuck, fail instead of running forever.
    initial begin
        repeat (TIMEOUT_CYCLES) @(posedge clock);
        $fatal(1, "FAIL: timed out, %0d result(s) still missing", scoreboard.waiting_count());
    end

endmodule
