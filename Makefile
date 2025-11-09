TOPFILE      = viterbi_tb.bsv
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

N_FILE := $(firstword $(wildcard $(TESTDIR)/$(N_PREFIX)*$(TESTFILEEXT)))
A_FILE := $(firstword $(wildcard $(TESTDIR)/$(A_PREFIX)*$(TESTFILEEXT)))
B_FILE := $(firstword $(wildcard $(TESTDIR)/$(B_PREFIX)*$(TESTFILEEXT)))
I_FILE := $(firstword $(wildcard $(TESTDIR)/$(I_PREFIX)*$(TESTFILEEXT)))
O_FILE := $(firstword $(wildcard $(TESTDIR)/$(O_PREFIX)*$(TESTFILEEXT)))

OUT_FILE := $(TEST_OUTDIR)/$(OUT_PREFIX)$(TESTNAME)$(TESTFILEEXT)

.PHONY: all generate_verilog b_sim test clean testall gentest gentest-suite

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
	@make b_sim TESTNAME=$(TESTNAME)
	@python3 $(TESTSDIR)/$(COMPARE_SCRIPT) $(O_FILE) $(OUT_FILE) $(TESTNAME)

testall:
	@python3 test_all_cases.py

gentest:
	@if [ -z "$(TESTNAME)" ]; then \
		echo "Error: TESTNAME is required"; \
		exit 1; \
	fi
	@python3 $(TESTGEN_SCRIPT) $(TESTNAME) $(GEN_N) $(GEN_M) \
		--seed $(GEN_SEED) \
		--num-sequences $(GEN_SEQS) \
		--min-length $(GEN_MINLEN) \
		--max-length $(GEN_MAXLEN)

gentest-suite:
	@$(MAKE) gentest TESTNAME=gen_minimal GEN_N=3  GEN_M=2  GEN_SEED=1   GEN_SEQS=2
	@$(MAKE) gentest TESTNAME=gen_tiny    GEN_N=3  GEN_M=4  GEN_SEED=10  GEN_SEQS=3
	@$(MAKE) gentest TESTNAME=gen_small   GEN_N=5  GEN_M=8  GEN_SEED=42  GEN_SEQS=3
	@$(MAKE) gentest TESTNAME=gen_medium  GEN_N=10 GEN_M=15 GEN_SEED=100 GEN_SEQS=4
	@$(MAKE) gentest TESTNAME=gen_large   GEN_N=20 GEN_M=25 GEN_SEED=200 GEN_SEQS=5
	@$(MAKE) gentest TESTNAME=gen_short   GEN_N=8  GEN_M=10 GEN_SEED=300 GEN_SEQS=4 GEN_MINLEN=3  GEN_MAXLEN=8
	@$(MAKE) gentest TESTNAME=gen_long    GEN_N=5  GEN_M=6  GEN_SEED=400 GEN_SEQS=3 GEN_MINLEN=20 GEN_MAXLEN=32

clean:
	@rm -rf $(BUILDDIRBASE) $(VERILOGDIR) $(TEST_OUTDIR) *.vcd *.dat
