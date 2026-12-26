#!/usr/bin/env python3
"""Run the full test environment many times and summarize the results.

For each image size, this runs:
  - the scenario "all" once (every hand-made image), and
  - the scenario "stress" once per seed (random settings).

It fails if any run fails, or if an interesting case (coverage) was never
reached. For each failed run it prints a command that repeats exactly that run.

Normally started with "make regress".
"""

import argparse
import os
import subprocess
import sys
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

# (width, height): the smallest size, narrow ones, wide ones and larger ones.
IMAGE_SIZES = [(3, 3), (3, 9), (16, 3), (5, 4), (12, 10), (10, 12), (17, 13), (32, 32)]

BUILD_FOLDER = Path("build/regression")
RUN_TIMEOUT_SECONDS = 120


def compile_size(size, source_files):
    """Compile the environment for one image size and return the output file."""
    width, height = size
    compiled_file = BUILD_FOLDER / f"sobel_tb_top_{width}x{height}.vvp"
    subprocess.run(
        ["iverilog", "-g2012", "-Wall", "-Wno-timescale", "-s", "sobel_tb_top",
         f"-Psobel_tb_top.IMAGE_WIDTH={width}",
         f"-Psobel_tb_top.IMAGE_HEIGHT={height}",
         "-o", str(compiled_file), *source_files],
        check=True)
    return compiled_file


def run_test(test):
    """Run one simulation. Returns (test, passed, printed text)."""
    compiled_file, _, scenario, seed = test
    try:
        result = subprocess.run(
            ["vvp", "-n", str(compiled_file),
             f"+SCENARIO={scenario}", f"+SEED={seed}", "+NO_WAVES"],
            capture_output=True, text=True, timeout=RUN_TIMEOUT_SECONDS)
    except subprocess.TimeoutExpired:
        return test, False, "ERROR: the simulator did not finish in time"
    # Ask for both signs of success, so that a crash cannot look like a pass.
    passed = result.returncode == 0 and "PASS" in result.stdout.splitlines()
    return test, passed, result.stdout + result.stderr


def print_failure(test, output):
    """Show how to repeat a failed run, and its first error."""
    _, (width, height), scenario, seed = test
    print(f"\nFAILED: make test SCENARIO={scenario} SEED={seed} WIDTH={width} HEIGHT={height}")
    errors = [line for line in output.splitlines() if line.startswith(("ERROR", "FATAL"))]
    print("  " + (errors[0] if errors else "no error message; the simulator may have crashed"))


def add_coverage(total, output):
    """Add the 'COVERAGE <name> <count>' lines of one run to the total."""
    for line in output.splitlines():
        if line.startswith("COVERAGE "):
            _, name, count = line.split()
            total[name] += int(count)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--seeds", type=int, default=25, help="random runs per image size")
    # Leave one processor core free, so that the computer stays usable.
    parser.add_argument("--jobs", type=int, default=max(1, (os.cpu_count() or 2) - 1),
                        help="how many simulations to run at the same time")
    parser.add_argument("sources", nargs="+", help="SystemVerilog files, packages first")
    options = parser.parse_args()

    BUILD_FOLDER.mkdir(parents=True, exist_ok=True)

    with ThreadPoolExecutor(options.jobs) as workers:
        compiled_files = list(workers.map(
            lambda size: compile_size(size, options.sources), IMAGE_SIZES))

        tests = []
        for size, compiled_file in zip(IMAGE_SIZES, compiled_files):
            tests.append((compiled_file, size, "all", 1))
            for seed in range(1, options.seeds + 1):
                tests.append((compiled_file, size, "stress", seed))

        print(f"Running {len(tests)} tests on {len(IMAGE_SIZES)} image sizes ...")
        results = list(workers.map(run_test, tests))

    failure_count = 0
    coverage = Counter()
    for test, passed, output in results:
        add_coverage(coverage, output)
        if not passed:
            failure_count += 1
            if failure_count <= 10:  # more would only hide the first ones
                print_failure(test, output)

    print("\nHow often each interesting case was reached:")
    for name, count in coverage.items():
        print(f"  {name:<22}{count:>10}{'' if count else '   <-- NEVER REACHED'}")
    missing_count = sum(1 for count in coverage.values() if count == 0)

    print(f"\n{len(tests) - failure_count} of {len(tests)} tests passed, "
          f"{len(coverage) - missing_count} of {len(coverage)} cases reached")
    if failure_count or missing_count or not coverage:
        print("REGRESSION FAILED")
        return 1
    print("REGRESSION PASSED")
    return 0


if __name__ == "__main__":
    sys.exit(main())
