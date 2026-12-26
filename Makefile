# Sobel accelerator: build and test commands. Run "make" to list them.

# Which unit test "make waves" opens. Override: make waves TEST=other_test
TEST ?= counter_test

# Options of "make test": which scenario to run, and the random seed.
SCENARIO ?= all
SEED     ?= 1

DESIGN_SOURCES := $(wildcard rtl/*.sv) $(wildcard examples/*.sv)
# Packages must be compiled before the files that import them.
TEST_PACKAGES  := $(wildcard tb/env/*_pkg.sv)
ENVIRONMENT    := $(filter-out $(TEST_PACKAGES),$(wildcard tb/env/*.sv)) tb/sobel_tb_top.sv
UNIT_TESTS     := $(basename $(notdir $(wildcard tb/unit/*_test.sv)))

# -g2012 enables SystemVerilog; -Wall turns on compiler warnings. The timescale
# warning is off because design files contain no delays, so they need none.
IVERILOG_FLAGS := -g2012 -Wall -Wno-timescale

.PHONY: help unit waves test test-waves test-scoreboard lint clean
.SECONDARY:

help:
	@echo "make unit                Run every unit test"
	@echo "make waves TEST=<name>   Run one unit test and open it in GTKWave"
	@echo "make test                Run the full test environment, all scenarios"
	@echo "make test SCENARIO=<name> SEED=<number>"
	@echo "make test-waves          Same options as make test, then open GTKWave"
	@echo "make test-scoreboard     Check that a wrong result is really reported"
	@echo "make lint                Check the design files with Verilator"
	@echo "make clean               Delete generated files"
	@echo ""
	@echo "Unit tests: $(UNIT_TESTS)"
	@echo "Scenarios:  all flat bright_right bright_left bright_bottom bright_top"
	@echo "            checkerboard gradient extremes random stalled"

unit: $(addprefix run-,$(UNIT_TESTS))
	@echo "All unit tests passed."

# Step 1: compile one test together with the design files.
build/%.vvp: tb/unit/%.sv $(DESIGN_SOURCES) $(TEST_PACKAGES)
	@mkdir -p build
	iverilog $(IVERILOG_FLAGS) -s $* -o $@ $(TEST_PACKAGES) $(DESIGN_SOURCES) $<

# Step 2: simulate it. "-n" exits instead of prompting; "-fst" selects the
# compact waveform format.
run-%: build/%.vvp
	vvp -n $< -fst

# Step 3: view the signals. A saved layout in waves/ is used if there is one.
# The leading "-" tells make to continue even if the test fails, because a
# failing test is when the waveform is most useful.
waves: build/$(TEST).vvp
	-vvp -n $< -fst
	gtkwave build/$(TEST).fst $(wildcard waves/$(TEST).gtkw)

# ---- The full test environment ----
build/sobel_tb_top.vvp: $(TEST_PACKAGES) $(DESIGN_SOURCES) $(ENVIRONMENT)
	@mkdir -p build
	iverilog $(IVERILOG_FLAGS) -s sobel_tb_top -o $@ $^

RUN_ENVIRONMENT = vvp -n build/sobel_tb_top.vvp -fst +SCENARIO=$(SCENARIO) +SEED=$(SEED)

test: build/sobel_tb_top.vvp
	$(RUN_ENVIRONMENT)

test-waves: build/sobel_tb_top.vvp
	-$(RUN_ENVIRONMENT)
	gtkwave build/sobel_tb_top.fst $(wildcard waves/sobel_tb_top.gtkw)

# One expected value is made wrong on purpose, so here the run MUST fail.
test-scoreboard: build/sobel_tb_top.vvp
	@if $(RUN_ENVIRONMENT) +SPOIL; then \
		echo "FAIL: the scoreboard missed a wrong result"; exit 1; \
	else \
		echo "PASS: the scoreboard reported the wrong result, as it should"; \
	fi

# Each file is linted with itself as the top module.
lint:
	@for file in $(DESIGN_SOURCES); do \
		echo "lint $$file"; \
		verilator --lint-only -Wall -Irtl --top-module $$(basename $$file .sv) $$file || exit 1; \
	done

clean:
	rm -rf build
