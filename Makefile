# ====================================================
# Bluespec System Verilog Simplified Project Makefile 
# ====================================================

TOPFILE      = basic.bsv
TOPMODULE    = mkViterbi_tb
BSVINCDIR    = .:%/Libraries
BSCDEFINES   = RV64
VERILOGDIR   = verilog/
BUILDDIRBASE = intermediate/
BUILDDIR     = $(BUILDDIRBASE)/$(TESTNAME)
TESTSDIR     = test-cases/
TESTNAME    ?= 
TESTDIR      = $(TESTSDIR)/$(TESTNAME)
N_PREFIX     = N_
A_PREFIX     = A_
B_PREFIX     = B_
I_PREFIX     = input_
O_PREFIX     = output_
OUT_PREFIX   = eval_output_
TESTFILEEXT  = .dat
TEST_OUTDIR  = test-out/
COMPARE_SCRIPT = test-compare.py
TESTGEN_SCRIPT = generate_testcase.py

GEN_N        ?= 3
GEN_M        ?= 2
GEN_SEED     ?= 42
GEN_SEQS     ?= 3
GEN_MINLEN   ?= 1
GEN_MAXLEN   ?= 31

# test inputs
N_FILE := $(firstword $(wildcard $(TESTDIR)/$(N_PREFIX)*$(TESTFILEEXT)))
A_FILE := $(firstword $(wildcard $(TESTDIR)/$(A_PREFIX)*$(TESTFILEEXT)))
B_FILE := $(firstword $(wildcard $(TESTDIR)/$(B_PREFIX)*$(TESTFILEEXT)))
I_FILE := $(firstword $(wildcard $(TESTDIR)/$(I_PREFIX)*$(TESTFILEEXT)))
O_FILE := $(firstword $(wildcard $(TESTDIR)/$(O_PREFIX)*$(TESTFILEEXT)))

# test output
OUT_FILE := $(TEST_OUTDIR)/$(OUT_PREFIX)$(TESTNAME)$(TESTFILEEXT)

.PHONY: all generate_verilog b_sim test clean testall gentest gentest-help gentest-suite

all: generate_verilog

generate_verilog:
	@mkdir -p $(VERILOGDIR) $(BUILDDIR)
	@bsc -u -verilog -elab \
		-D N_FILENAME=\"$(N_FILE)\" \
		-D A_FILENAME=\"$(A_FILE)\" \
		-D B_FILENAME=\"$(B_FILE)\" \
		-D I_FILENAME=\"$(I_FILE)\" \
		-D O_FILENAME=\"$(OUT_FILE)\" \
		-vdir $(VERILOGDIR) -bdir $(BUILDDIR) -info-dir $(BUILDDIR) \
		+RTS -K4000M -RTS \
		-check-assert -keep-fires -opt-undetermined-vals \
		-remove-false-rules -remove-empty-rules -remove-starved-rules \
		-remove-dollar -unspecified-to X \
		-show-schedule -show-module-use \
		-suppress-warnings G0010:T0054:G0020:G0024:G0023:G0096:G0036:G0117:G0015 \
		-D $(BSCDEFINES) -p $(BSVINCDIR) $(TOPFILE)

b_sim:
	@mkdir -p $(BUILDDIR) $(TEST_OUTDIR)
	@bsc -u -sim -elab \
		-D N_FILENAME=\"$(N_FILE)\" \
		-D A_FILENAME=\"$(A_FILE)\" \
		-D B_FILENAME=\"$(B_FILE)\" \
		-D I_FILENAME=\"$(I_FILE)\" \
		-D O_FILENAME=\"$(OUT_FILE)\" \
		-simdir $(BUILDDIR) -bdir $(BUILDDIR) -info-dir $(BUILDDIR) \
		-suppress-warnings G0010:T0054:G0020:G0024:G0023:G0096:G0036:G0117:G0015 \
		-g $(TOPMODULE) $(TOPFILE)
	@bsc -e $(TOPMODULE) -sim \
		-o $(BUILDDIR)/$(TOPMODULE)_bsim \
		-simdir $(BUILDDIR) -bdir $(BUILDDIR) -info-dir $(BUILDDIR)
	@$(BUILDDIR)/$(TOPMODULE)_bsim -V

test:
	@make b_sim TESTNAME=$(TESTNAME) --no-print-directory
	@python3 $(TESTSDIR)/$(COMPARE_SCRIPT) $(O_FILE) $(OUT_FILE) $(TESTNAME)

testall:
	@for d in $$(find $(TESTSDIR) -mindepth 1 -maxdepth 1 -type d); do \
		testname=$$(basename $$d); \
		$(MAKE) test TESTNAME=$$testname --no-print-directory || exit $$?; \
	done

# ====================================================
# Test Generation Targets
# ====================================================

gentest:
	@if [ -z "$(TESTNAME)" ]; then \
		echo "Error: TESTNAME is required"; \
		echo "Usage: make gentest TESTNAME=<name> [GEN_N=<n>] [GEN_M=<m>] [GEN_SEED=<seed>]"; \
		exit 1; \
	fi
	@echo "Generating test case: $(TESTNAME)"
	@echo "  N=$(GEN_N), M=$(GEN_M), SEED=$(GEN_SEED)"
	@echo "  Sequences=$(GEN_SEQS), Length=[$(GEN_MINLEN),$(GEN_MAXLEN)]"
	@python3 $(TESTGEN_SCRIPT) $(TESTNAME) $(GEN_N) $(GEN_M) \
		--seed $(GEN_SEED) \
		--num-sequences $(GEN_SEQS) \
		--min-length $(GEN_MINLEN) \
		--max-length $(GEN_MAXLEN)

gentest-help:
	@echo "Test Generation Targets:"
	@echo ""
	@echo "  make gentest TESTNAME=<name>  - Generate a test case with default parameters"
	@echo ""
	@echo "Default parameters (minimum valid values):"
	@echo "  GEN_N      = $(GEN_N)       (number of states, range: 3-31)"
	@echo "  GEN_M      = $(GEN_M)       (number of observations, range: 2-33)"
	@echo "  GEN_SEED   = $(GEN_SEED)      (random seed for reproducibility)"
	@echo "  GEN_SEQS   = $(GEN_SEQS)       (number of observation sequences)"
	@echo "  GEN_MINLEN = $(GEN_MINLEN)       (minimum sequence length, range: 1-32)"
	@echo "  GEN_MAXLEN = $(GEN_MAXLEN)      (maximum sequence length, range: 1-32)"
	@echo ""
	@echo "Constraints:"
	@echo "  - (N+1) × N ≤ 1024 (A matrix size)"
	@echo "  - N × M ≤ 1024 (B matrix size)"
	@echo ""
	@echo "Examples:"
	@echo "  make gentest TESTNAME=tiny"
	@echo "  make gentest TESTNAME=medium GEN_N=10 GEN_M=15 GEN_SEED=100"
	@echo "  make gentest TESTNAME=large GEN_N=20 GEN_M=25 GEN_SEED=200 GEN_SEQS=5"
	@echo "  make gentest TESTNAME=short GEN_N=5 GEN_M=8 GEN_MINLEN=3 GEN_MAXLEN=10"
	@echo ""
	@echo "Generate and test immediately:"
	@echo "  make gentest TESTNAME=mytest && make test TESTNAME=mytest"
	@echo ""
	@echo "Generate a test suite:"
	@echo "  make gentest-suite"

gentest-suite:
	@echo "Generating comprehensive test suite..."
	@echo ""
	@echo "[1/7] Generating minimal test (N=3, M=2)..."
	@$(MAKE) gentest TESTNAME=gen_minimal GEN_N=3 GEN_M=2 GEN_SEED=1 GEN_SEQS=2 --no-print-directory
	@echo ""
	@echo "[2/7] Generating tiny test (N=3, M=4)..."
	@$(MAKE) gentest TESTNAME=gen_tiny GEN_N=3 GEN_M=4 GEN_SEED=10 GEN_SEQS=3 --no-print-directory
	@echo ""
	@echo "[3/7] Generating small test (N=5, M=8)..."
	@$(MAKE) gentest TESTNAME=gen_small GEN_N=5 GEN_M=8 GEN_SEED=42 GEN_SEQS=3 --no-print-directory
	@echo ""
	@echo "[4/7] Generating medium test (N=10, M=15)..."
	@$(MAKE) gentest TESTNAME=gen_medium GEN_N=10 GEN_M=15 GEN_SEED=100 GEN_SEQS=4 --no-print-directory
	@echo ""
	@echo "[5/7] Generating large test (N=20, M=25)..."
	@$(MAKE) gentest TESTNAME=gen_large GEN_N=20 GEN_M=25 GEN_SEED=200 GEN_SEQS=5 --no-print-directory
	@echo ""
	@echo "[6/7] Generating short sequences (N=8, M=10, T=3-8)..."
	@$(MAKE) gentest TESTNAME=gen_short GEN_N=8 GEN_M=10 GEN_SEED=300 GEN_SEQS=4 GEN_MINLEN=3 GEN_MAXLEN=8 --no-print-directory
	@echo ""
	@echo "[7/7] Generating long sequences (N=5, M=6, T=20-32)..."
	@$(MAKE) gentest TESTNAME=gen_long GEN_N=5 GEN_M=6 GEN_SEED=400 GEN_SEQS=3 GEN_MINLEN=20 GEN_MAXLEN=32 --no-print-directory
	@echo ""
	@echo "✓ Test suite generation complete!"
	@echo ""
	@echo "Generated test cases:"
	@ls -1 $(TESTSDIR) | grep "^gen_" | sed 's/^/  - /'
	@echo ""
	@echo "To run all generated tests:"
	@echo "  make testall"

clean:
	@rm -rf $(BUILDDIRBASE) $(VERILOGDIR) $(TEST_OUTDIR) *.vcd *.dat
	@echo "Build directories cleaned"