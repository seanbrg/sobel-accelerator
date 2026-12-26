// sobel_core_test.sv
//
// Purpose: self-checking test for rtl/sobel_core.sv. In every clock cycle it
//          compares the outputs with the reference model.
//
// How:     each window sent to the design is also given to the reference
//          model. The expected answer then waits in a delay line that is as
//          long as the pipeline, so it comes out exactly when the design's
//          own answer should. This checks the value AND the latency.
//
// Timing:  inputs change and outputs are checked on the falling clock edge.

`timescale 1ns / 1ps

module sobel_core_test;

    import sobel_reference_pkg::*;

    localparam int CLOCK_PERIOD        = 10;  // nanoseconds
    localparam int PIPELINE_LATENCY    = 3;   // clock cycles
    localparam int RANDOM_WINDOW_COUNT = 5000;

    // Fixed windows. (Not localparams: Icarus 12 cannot handle those here.)
    // The center window of the example in docs/01_sobel_by_hand.md:
    // Gx = 150, Gy = 150, so the result is 300, limited to 255.
    window_t corner_window = {8'd10, 8'd10, 8'd10,
                              8'd10, 8'd60, 8'd60,
                              8'd10, 8'd60, 8'd60};
    // Gx = -40, Gy = -120, result 160.
    window_t negative_window = {8'd50, 8'd45, 8'd40,
                                8'd35, 8'd30, 8'd25,
                                8'd20, 8'd15, 8'd10};
    // Gx = 80, Gy = 0, result 80.
    window_t right_edge_window = {8'd10, 8'd10, 8'd30,
                                  8'd10, 8'd10, 8'd30,
                                  8'd10, 8'd10, 8'd30};
    window_t flat_window = {9{8'd77}};

    logic                   clock = 1'b0;
    logic                   reset;
    logic                   window_valid;
    window_t                window;
    logic                   result_valid;
    logic [PIXEL_WIDTH-1:0] result_pixel;

    // Index 0 is the newest entry; the last index is due at the output now.
    logic expected_valid_delay [0:PIPELINE_LATENCY-1];
    int   expected_pixel_delay [0:PIPELINE_LATENCY-1];

    // The entry due now, as plain signals for GTKWave.
    logic expected_valid;
    int   expected_pixel;

    int error_count  = 0;
    int result_count = 0;
    int random_seed  = 1;

    sobel_core #(
        .PIXEL_WIDTH(PIXEL_WIDTH)
    ) design_under_test (
        .clock       (clock),
        .reset       (reset),
        .window_valid(window_valid),
        .window      (window),
        .result_valid(result_valid),
        .result_pixel(result_pixel)
    );

    always #(CLOCK_PERIOD / 2) clock = ~clock;

    // Drive one clock cycle, then check the outputs.
    task automatic run_cycle(
        input logic    new_reset,
        input logic    new_valid,
        input window_t new_window
    );
        reset        = new_reset;
        window_valid = new_valid;
        window       = new_window;
        @(negedge clock);  // the design has now seen exactly one rising edge

        // Move the delay line one step, just as the pipeline did.
        for (int i = PIPELINE_LATENCY - 1; i > 0; i--) begin
            expected_valid_delay[i] = expected_valid_delay[i-1];
            expected_pixel_delay[i] = expected_pixel_delay[i-1];
        end
        expected_valid_delay[0] = new_valid;
        expected_pixel_delay[0] = sobel_magnitude(new_window);

        // Reset throws away everything that is inside the pipeline.
        if (new_reset) begin
            for (int i = 0; i < PIPELINE_LATENCY; i++) expected_valid_delay[i] = 1'b0;
        end

        expected_valid = expected_valid_delay[PIPELINE_LATENCY-1];
        expected_pixel = expected_pixel_delay[PIPELINE_LATENCY-1];
        check_outputs();
    endtask

    task automatic check_outputs();
        if (result_valid !== expected_valid) begin
            error_count++;
            $display("ERROR at %0t: result_valid: expected %b, got %b",
                     $time, expected_valid, result_valid);
        end else if (expected_valid) begin
            result_count++;
            if (result_pixel !== PIXEL_WIDTH'(expected_pixel)) begin
                error_count++;
                $display("ERROR at %0t: result_pixel: expected %0d, got %0d",
                         $time, expected_pixel, result_pixel);
            end
        end
    endtask

    task automatic run_idle_cycles(input int cycle_count);
        repeat (cycle_count) run_cycle(1'b0, 1'b0, flat_window);
    endtask

    // Extreme windows contain only 0 and 255, which makes large sums, large
    // negative gradients and saturation much more likely.
    function automatic window_t random_window(input logic use_extremes);
        window_t new_window;
        for (int pixel = 0; pixel < 9; pixel++) begin
            new_window[pixel] = 8'($random(random_seed));
            if (use_extremes) begin
                new_window[pixel] = (new_window[pixel] < 8'd128) ? 8'd0 : 8'd255;
            end
        end
        return new_window;
    endfunction

    // A random number from 0 to limit-1.
    function automatic int random_below(input int limit);
        return int'($unsigned($random(random_seed)) % limit);
    endfunction

    initial begin
        $timeformat(-9, 0, " ns", 0);
        $dumpfile("build/sobel_core_test.fst");
        $dumpvars(0, sobel_core_test);

        for (int i = 0; i < PIPELINE_LATENCY; i++) expected_valid_delay[i] = 1'b0;

        run_cycle(1'b1, 1'b0, flat_window);
        run_cycle(1'b1, 1'b0, flat_window);

        $display("%0t: one window travels alone", $time);
        run_cycle(1'b0, 1'b1, corner_window);
        run_idle_cycles(4);

        $display("%0t: three windows, one per cycle", $time);
        run_cycle(1'b0, 1'b1, right_edge_window);
        run_cycle(1'b0, 1'b1, negative_window);
        run_cycle(1'b0, 1'b1, corner_window);
        run_idle_cycles(4);

        $display("%0t: reset while the pipeline is full", $time);
        repeat (3) run_cycle(1'b0, 1'b1, corner_window);
        run_cycle(1'b1, 1'b1, corner_window);
        run_idle_cycles(4);

        $display("%0t: %0d random cycles, seed %0d",
                 $time, RANDOM_WINDOW_COUNT, random_seed);
        repeat (RANDOM_WINDOW_COUNT) begin
            // About 3 of 4 cycles carry a window; 1 of 4 windows is extreme.
            run_cycle(1'b0,
                      random_below(4) != 0,
                      random_window(random_below(4) == 0));
        end
        run_idle_cycles(PIPELINE_LATENCY);

        $display("%0d results checked", result_count);
        if (error_count == 0) begin
            $display("PASS: sobel_core_test");
            $finish;
        end else begin
            $fatal(1, "FAIL: sobel_core_test had %0d error(s)", error_count);
        end
    end

endmodule
