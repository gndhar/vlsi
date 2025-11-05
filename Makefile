# ====================================================
# Bluespec System Verilog Simplified Project Makefile 
# ====================================================

TOPFILE      = basic.bsv
TOPMODULE    = mkViterbi_tb
BSVINCDIR    = .:%/Libraries
BSCDEFINES   = RV64
VERILOGDIR   = verilog/
BUILDDIR     = intermediate/
TESTSDIR     = test-cases/
TESTNAME     = small/
TESTDIR      = $(TESTSDIR)/$(TESTNAME)
N_PREFIX     = N_
A_PREFIX     = A_
B_PREFIX     = B_
I_PREFIX     = input_
TESTFILEEXT  = .dat

N_FILE := $(firstword $(wildcard $(TESTDIR)/$(N_PREFIX)*$(TESTFILEEXT)))
A_FILE := $(firstword $(wildcard $(TESTDIR)/$(A_PREFIX)*$(TESTFILEEXT)))
B_FILE := $(firstword $(wildcard $(TESTDIR)/$(B_PREFIX)*$(TESTFILEEXT)))
I_FILE := $(firstword $(wildcard $(TESTDIR)/$(I_PREFIX)*$(TESTFILEEXT)))

.PHONY: all generate_verilog b_sim clean 

all: generate_verilog

generate_verilog:
	@mkdir -p $(VERILOGDIR) $(BUILDDIR)
	@bsc -u -verilog -elab \
		-D N_FILENAME=\"$(N_FILE)\" \
		-D A_FILENAME=\"$(A_FILE)\" \
		-D B_FILENAME=\"$(B_FILE)\" \
		-D I_FILENAME=\"$(I_FILE)\" \
		-vdir $(VERILOGDIR) -bdir $(BUILDDIR) -info-dir $(BUILDDIR) \
		+RTS -K4000M -RTS \
		-check-assert -keep-fires -opt-undetermined-vals \
		-remove-false-rules -remove-empty-rules -remove-starved-rules \
		-remove-dollar -unspecified-to X \
		-show-schedule -show-module-use \
		-suppress-warnings G0010:T0054:G0020:G0024:G0023:G0096:G0036:G0117:G0015 \
		-D $(BSCDEFINES) -p $(BSVINCDIR) $(TOPFILE)

b_sim:
	@mkdir -p $(BUILDDIR)
	@bsc -u -sim -elab \
		-D N_FILENAME=\"$(N_FILE)\" \
		-D A_FILENAME=\"$(A_FILE)\" \
		-D B_FILENAME=\"$(B_FILE)\" \
		-D I_FILENAME=\"$(I_FILE)\" \
		-simdir $(BUILDDIR) -bdir $(BUILDDIR) -info-dir $(BUILDDIR) \
		-g $(TOPMODULE) $(TOPFILE)
	@bsc -e $(TOPMODULE) -sim \
		-o $(BUILDDIR)/$(TOPMODULE)_bsim \
		-simdir $(BUILDDIR) -bdir $(BUILDDIR) -info-dir $(BUILDDIR)
	@$(BUILDDIR)/$(TOPMODULE)_bsim -V


clean:
	@rm -rf $(BUILDDIR) $(VERILOGDIR) *.vcd *.dat
	@echo "Build directories cleaned"