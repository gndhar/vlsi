# Viterbi Decoder — CS6230 Project (Jul–Nov 2025)

Hardware implementation of the **Viterbi Algorithm** using **Bluespec System Verilog (BSV)**.  
The decoder computes the most probable hidden state sequence for a Hidden Markov Model (HMM) given transition, emission, and observation probabilities, optimized for performance, power, and area (PPA).

## Dependencies

The `make testall` target requires the `tqdm` python package. Install it using:

```bash
pip3 install tqdm
```

## Build and Simulation

All project tasks are managed using the provided **Makefile**.  
Main variables:

```makefile
TOPFILE      = viterbi_tb.bsv
TOPMODULE    = mkViterbi_tb
BSVINCDIR    = .:%/Libraries
BSCDEFINES   = RV64
VERILOGDIR   = verilog/
BUILDDIRBASE = intermediate/
TESTSDIR     = test-cases/
TEST_OUTDIR  = test-out/
````

### Primary Commands

| Command                                 | Description                                                   |
| --------------------------------------- | ------------------------------------------------------------- |
| `make generate_verilog TESTNAME=<case>` | Compile design and generate Verilog.                          |
| `make b_sim TESTNAME=<case>`            | Build and run behavioral simulation.                          |
| `make test TESTNAME=<case>`             | Run simulation and compare results with reference output.     |
| `make testall`                          | Run regression tests for all test cases in `test-cases/`.     |
| `make gentest TESTNAME=<name>`          | Generate a new random test case using `generate_testcase.py`. |
| `make gentest-suite`                    | Generate a suite of parameterized test cases.                 |
| `make clean`                            | Remove generated Verilog, intermediate, and output files.     |

Example:

```bash
make test TESTNAME=n31m33t31
```

## Verification Framework

* Tests defined under `test-cases/`, each containing `A_*.dat`, `B_*.dat`, `N_*.dat`, `input_*.dat`, and reference `output_*.dat`.
* Testbench reads file paths via compile-time defines and writes evaluated results to `test-out/`.
* **Python utilities**:

  * `test-compare.py`: compares reference and evaluated outputs (IEEE-754 float match).
  * `test_all_cases.py`: runs regression suite with progress tracking.
  * `generate_testcase.py`: creates deterministic random HMM datasets.

## Synthesis Summary

| Version                  | Description                              | Performance | Power    | Area       |
| ------------------------ | ---------------------------------------- | ----------- | -------- | ---------- |
| **Baseline**             | Single-cycle FP32, register-based        | 180 MHz     | 53.4 mW  | 67,395 µm² |
| **Scratchpad Optimized** | Probability matrices moved to scratchpad | 208 MHz     | 0.364 mW | 11,615 µm² |
| **Multi-cycle Adder**    | Pipelined FP32 addition                  | 385 MHz     | 0.501 mW | 12,207 µm² |

## Contributions

**Gandhar Vabale (EP22B047)**
 - Initial module implementation
 - Testing framework (test generator, Makefile, output comparator)

**Dhiraj J (EP22B010)**
 - FP32 Adder and comparator
 - File I/O for testbench simulations

**Combined**
 - Moving accesses to scratchpad
 - Multi-cycle FP32 Adder
 - Ideation for testing

---

Course Instructor: **Dr. Gopalakrishnan Srinivasan**

Department of Computer Science and Engineering, IIT Madras

## References

* *Viterbi Algorithm – Wikipedia*
* *Bluespec System Verilog Reference Guide*
* *CS6230 Course Specification (Jul–Nov 2025)*