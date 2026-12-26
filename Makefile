# Sobel accelerator: build and test commands. Run "make" to list them.

# Which unit test "make waves" opens. Override: make waves TEST=other_test
TEST ?= counter_test

DESIGN_SOURCES := $(wildcard rtl/*.sv) $(wildcard examples/*.sv)
# Packages must be compiled before the files that import them.
TEST_PACKAGES  := $(wildcard tb/env/*_pkg.sv)
UNIT_TESTS     := $(basename $(notdir $(wildcard tb/unit/*_test.sv)))

# -g2012 enables SystemVerilog; -Wall turns on compiler warnings. The timescale
# warning is off because design files contain no delays, so they need none.
IVERILOG_FLAGS := -g2012 -Wall -Wno-timescale

.PHONY: help unit waves lint clean
.SECONDARY:

help:
	@echo "make unit                Run every unit test"
	@echo "make waves TEST=<name>   Run one unit test and open it in GTKWave"
	@echo "make lint                Check the design files with Verilator"
	@echo "make clean               Delete generated files"
	@echo ""
	@echo "Unit tests: $(UNIT_TESTS)"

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

# Each file is linted with itself as the top module.
lint:
	@for file in $(DESIGN_SOURCES); do \
		echo "lint $$file"; \
		verilator --lint-only -Wall -Irtl --top-module $$(basename $$file .sv) $$file || exit 1; \
	done

clean:
	rm -rf build
