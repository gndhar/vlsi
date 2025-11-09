#!/usr/bin/env python3
"""
Viterbi Test Case Generator - CS6230 Project

Generates test cases for the Viterbi algorithm with the following files:
- N_<testname>.dat: Contains N (num states) and M (num observations) in hex
- A_<testname>.dat: State transition probabilities (log-space) in hex float32
- B_<testname>.dat: Observation emission probabilities (log-space) in hex float32
- input_<testname>.dat: Observation sequences in hex
- output_viterbi_<testname>.dat: Expected output generated using model.py

Constraints from specification:
- N: 3 to 31 (number of states)
- M: 2 to 512 (number of observations)
- T: 1 to 32 (sequence length)
- Maximum 1024 entries in probability matrices: (N+1)*N ≤ 1024 and N*M ≤ 1024
- Probabilities must sum to 1.0 across appropriate dimension
- Individual probabilities must be in range (0, 1) exclusive (not 0 or 1)

Usage:
    python3 generate_testcase.py <test-name> <n> <m> [--seed SEED] [--num-sequences NUM]
"""

import argparse
import os
import struct
import numpy as np
import subprocess
import sys


def float_to_hex(f):
    """Convert float32 to hex string (8 chars)"""
    return struct.pack('!f', f).hex()


def generate_log_probabilities(shape, seed=None, normalize_axis=1, min_prob=0.01, max_prob=0.99):
    """
    Generate random log probabilities that sum to 1.0 (in probability space) along specified axis.
    Ensures no probability is exactly 0 or 1.
    
    Args:
        shape: tuple for numpy array shape
        seed: random seed for reproducibility
        normalize_axis: axis along which probabilities should sum to 1
        min_prob: minimum probability value (exclusive of 0)
        max_prob: maximum probability value (exclusive of 1)
    
    Returns:
        numpy array of log probabilities
    """
    if seed is not None:
        np.random.seed(seed)
    
    # Generate random positive values
    probs = np.random.uniform(0.1, 10.0, shape)
    
    # Normalize along the specified axis so they sum to 1
    probs = probs / probs.sum(axis=normalize_axis, keepdims=True)
    
    # Clip probabilities to avoid 0 or 1
    # This ensures probabilities are in (min_prob, max_prob)
    probs = np.clip(probs, min_prob, max_prob)
    
    # Re-normalize after clipping
    probs = probs / probs.sum(axis=normalize_axis, keepdims=True)
    
    # Convert to log space
    log_probs = np.log(probs)
    
    return log_probs


def generate_observation_sequences(M, num_sequences=3, min_length=1, max_length=32, seed=None):
    """
    Generate random observation sequences.
    
    Args:
        M: number of possible observations
        num_sequences: number of sequences to generate
        min_length: minimum sequence length (default: 1)
        max_length: maximum sequence length (default: 32)
        seed: random seed
    
    Returns:
        list of observation sequences (each is a list of integers 1..M)
    """
    if seed is not None:
        np.random.seed(seed)
    
    sequences = []
    for _ in range(num_sequences):
        length = np.random.randint(min_length, max_length + 1)
        # Observations are 1-indexed (1 to M)
        seq = np.random.randint(1, M + 1, size=length).tolist()
        sequences.append(seq)
    
    return sequences


def write_n_file(filepath, N, M):
    """Write N and M values in hexadecimal"""
    with open(filepath, 'w') as f:
        f.write(f"{N:08x}\n")
        f.write(f"{M:08x}\n")


def write_a_matrix(filepath, A):
    """
    Write A matrix (transition probabilities) in hex float32 format.
    A is (N+1) x N where first row is initial state probabilities (from q0)
    """
    with open(filepath, 'w') as f:
        for row in A:
            for val in row:
                f.write(float_to_hex(val) + '\n')


def write_b_matrix(filepath, B):
    """
    Write B matrix (emission probabilities) in hex float32 format.
    B is N x M, stored row-major: b1(o1), b1(o2), ..., b1(oM), b2(o1), ..., bN(oM)
    """
    with open(filepath, 'w') as f:
        for row in B:
            for val in row:
                f.write(float_to_hex(val) + '\n')


def write_input_sequences(filepath, sequences):
    """
    Write observation sequences in hex format.
    Each sequence ends with FFFFFFFF, final sequence ends with 00000000
    """
    with open(filepath, 'w') as f:
        for seq in sequences:
            for obs in seq:
                f.write(f"{obs:08x}\n")
            f.write("ffffffff\n")
        f.write("00000000\n")


def generate_output_using_model(test_dir, testname):
    """
    Run model.py to generate the expected output file.
    
    Args:
        test_dir: directory containing test files
        testname: name of the test case
    
    Returns:
        True if successful, False otherwise
    """
    output_file = os.path.join(test_dir, f"output_viterbi_{testname}.dat")
    
    try:
        # Run model.py and capture output
        result = subprocess.run(
            ['python3', 'model.py', '-t', testname],
            capture_output=True,
            text=True,
            check=True
        )
        
        # Write output to file
        with open(output_file, 'w') as f:
            f.write(result.stdout)
        
        print(f"✓ Generated output file: {output_file}")
        return True
    
    except subprocess.CalledProcessError as e:
        print(f"✗ Error running model.py: {e}")
        print(f"  stderr: {e.stderr}")
        return False
    except Exception as e:
        print(f"✗ Error generating output: {e}")
        return False


def validate_matrix_constraints(N, M):
    """
    Validate that matrix sizes meet specification constraints.
    
    Returns:
        (valid, error_message) tuple
    """
    # Check A matrix size: (N+1) × N ≤ 1024
    a_size = (N + 1) * N
    if a_size > 1024:
        return False, f"A matrix size {a_size} exceeds 1024 limit ((N+1)×N = {N+1}×{N})"
    
    # Check B matrix size: N × M ≤ 1024
    b_size = N * M
    if b_size > 1024:
        return False, f"B matrix size {b_size} exceeds 1024 limit (N×M = {N}×{M})"
    
    return True, ""


def generate_test_case(testname, N, M, seed=None, num_sequences=3, 
                       min_length=1, max_length=32):
    """
    Generate a complete test case for the Viterbi algorithm.
    
    Args:
        testname: name of the test case
        N: number of hidden states (3-31)
        M: number of possible observations (2-33)
        seed: random seed for reproducibility
        num_sequences: number of observation sequences to generate
        min_length: minimum length of observation sequences (default: 1)
        max_length: maximum length of observation sequences (default: 32)
    """
    # Validate matrix constraints
    valid, error_msg = validate_matrix_constraints(N, M)
    if not valid:
        print(f"✗ Error: {error_msg}")
        return False
    
    # Create test case directory
    test_dir = os.path.join("test-cases", testname)
    os.makedirs(test_dir, exist_ok=True)
    
    print(f"\nGenerating test case: {testname}")
    print(f"  N (states): {N}")
    print(f"  M (observations): {M}")
    print(f"  A matrix size: (N+1)×N = {N+1}×{N} = {(N+1)*N} entries")
    print(f"  B matrix size: N×M = {N}×{M} = {N*M} entries")
    print(f"  Seed: {seed}")
    print(f"  Number of sequences: {num_sequences}")
    print(f"  Sequence length range: [{min_length}, {max_length}]")
    
    # Set seed for reproducibility
    if seed is not None:
        np.random.seed(seed)
    
    # Generate A matrix: (N+1) x N
    # First row is initial state probabilities (from q0 to each state)
    # Remaining N rows are transition probabilities (from each state to each state)
    # Each row should sum to 1 in probability space (normalize across columns/axis=1)
    print("\n  Generating A matrix (transition probabilities)...")
    A = generate_log_probabilities((N + 1, N), seed=seed, normalize_axis=1)
    
    # Generate B matrix: N x M
    # Emission probabilities for each state (b_i(o_j))
    # Each row should sum to 1 in probability space (normalize across columns/axis=1)
    print("  Generating B matrix (emission probabilities)...")
    B = generate_log_probabilities((N, M), seed=seed + 1 if seed else None, normalize_axis=1)
    
    # Generate observation sequences
    print("  Generating observation sequences...")
    sequences = generate_observation_sequences(
        M, num_sequences, min_length, max_length, 
        seed=seed + 2 if seed else None
    )
    
    # Print sequence info
    for i, seq in enumerate(sequences, 1):
        print(f"    Sequence {i}: length = {len(seq)}, observations = {seq}")
    
    # Write files
    print("\n  Writing test files...")
    n_file = os.path.join(test_dir, f"N_{testname}.dat")
    a_file = os.path.join(test_dir, f"A_{testname}.dat")
    b_file = os.path.join(test_dir, f"B_{testname}.dat")
    input_file = os.path.join(test_dir, f"input_{testname}.dat")
    
    write_n_file(n_file, N, M)
    print(f"    ✓ {n_file}")
    
    write_a_matrix(a_file, A)
    print(f"    ✓ {a_file}")
    
    write_b_matrix(b_file, B)
    print(f"    ✓ {b_file}")
    
    write_input_sequences(input_file, sequences)
    print(f"    ✓ {input_file}")
    
    # Generate output using model.py
    print("\n  Generating expected output using model.py...")
    success = generate_output_using_model(test_dir, testname)
    
    if success:
        print(f"\n✓ Test case '{testname}' generated successfully!")
        print(f"  Location: {test_dir}/")
    else:
        print(f"\n✗ Test case generation incomplete. Please run model.py manually:")
        print(f"    python3 model.py -t {testname}")
    
    return success


def main():
    parser = argparse.ArgumentParser(
        description='Generate test cases for Viterbi algorithm (CS6230 Project)',
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Specification Constraints:
  - N (states): 3 to 31
  - M (observations): 2 to 33
  - T (sequence length): 1 to 32
  - A matrix: (N+1) × N ≤ 1024 entries
  - B matrix: N × M ≤ 1024 entries
  - Probabilities sum to 1.0 and are in range (0, 1) exclusive

Examples:
  python3 generate_testcase.py medium 5 8 --seed 42
  python3 generate_testcase.py large 10 15 --seed 100 --num-sequences 5
  python3 generate_testcase.py tiny 3 4 --seed 1 --min-length 3 --max-length 10
  python3 generate_testcase.py max_states 31 32 --seed 200
        """
    )
    
    parser.add_argument('testname', type=str,
                        help='Name of the test case (e.g., small, medium, large)')
    parser.add_argument('n', type=int,
                        help='Number of hidden states (N): 3-31')
    parser.add_argument('m', type=int,
                        help='Number of possible observations (M): 2-33')
    parser.add_argument('--seed', type=int, default=None,
                        help='Random seed for reproducibility (default: None)')
    parser.add_argument('--num-sequences', type=int, default=3,
                        help='Number of observation sequences to generate (default: 3)')
    parser.add_argument('--min-length', type=int, default=1,
                        help='Minimum length of observation sequences (default: 1)')
    parser.add_argument('--max-length', type=int, default=32,
                        help='Maximum length of observation sequences (default: 32)')
    
    args = parser.parse_args()
    
    # Validate inputs according to specification
    if not (2 <= args.n <= 31):
        print("✗ Error: N must be between 2 and 31 (inclusive)")
        sys.exit(1)
    
    if not (2 <= args.m <= 512):
        print("✗ Error: M must be between 2 and 33 (inclusive)")
        sys.exit(1)
    
    if not (1 <= args.min_length <= 32):
        print("✗ Error: min-length must be between 1 and 32 (inclusive)")
        sys.exit(1)
    
    if not (1 <= args.max_length <= 32):
        print("✗ Error: max-length must be between 1 and 32 (inclusive)")
        sys.exit(1)
    
    if args.max_length < args.min_length:
        print("✗ Error: max-length must be >= min-length")
        sys.exit(1)
    
    # Generate test case
    success = generate_test_case(
        args.testname,
        args.n,
        args.m,
        seed=args.seed,
        num_sequences=args.num_sequences,
        min_length=args.min_length,
        max_length=args.max_length
    )
    
    sys.exit(0 if success else 1)


if __name__ == "__main__":
    main()