import argparse
import os
import struct
import numpy as np
import subprocess
import sys


def float_to_hex(f):
    return struct.pack('!f', f).hex()


def generate_log_probabilities(shape, seed=None, normalize_axis=1, min_prob=0.01, max_prob=0.99):
    if seed is not None:
        np.random.seed(seed)
    
    probs = np.random.uniform(0.1, 10.0, shape)
    probs = probs / probs.sum(axis=normalize_axis, keepdims=True)
    probs = np.clip(probs, min_prob, max_prob)
    probs = probs / probs.sum(axis=normalize_axis, keepdims=True)
    log_probs = np.log(probs)
    
    return log_probs


def generate_observation_sequences(M, num_sequences=3, min_length=1, max_length=32, seed=None):
    if seed is not None:
        np.random.seed(seed)
    
    sequences = []
    for _ in range(num_sequences):
        length = np.random.randint(min_length, max_length + 1)
        seq = np.random.randint(1, M + 1, size=length).tolist()
        sequences.append(seq)
    
    return sequences


def write_n_file(filepath, N, M):
    with open(filepath, 'w') as f:
        f.write(f"{N:08x}\n")
        f.write(f"{M:08x}\n")


def write_a_matrix(filepath, A):
    with open(filepath, 'w') as f:
        for row in A:
            for val in row:
                f.write(float_to_hex(val) + '\n')


def write_b_matrix(filepath, B):
    with open(filepath, 'w') as f:
        for row in B:
            for val in row:
                f.write(float_to_hex(val) + '\n')


def write_input_sequences(filepath, sequences):
    with open(filepath, 'w') as f:
        for seq in sequences:
            for obs in seq:
                f.write(f"{obs:08x}\n")
            f.write("ffffffff\n")
        f.write("00000000\n")


def generate_output_using_model(test_dir, testname):
    output_file = os.path.join(test_dir, f"output_viterbi_{testname}.dat")
    
    try:
        result = subprocess.run(
            ['python3', 'model.py', '-t', testname],
            capture_output=True,
            text=True,
            check=True
        )

        with open(output_file, 'w') as f:
            f.write(result.stdout)
        
        return True
    
    except subprocess.CalledProcessError as e:
        print(f"Error running model.py: {e}")
        print(f"stderr: {e.stderr}")
        return False
    except Exception as e:
        print(f"Error generating output: {e}")
        return False


def validate_matrix_constraints(N, M):
    a_size = (N + 1) * N
    if a_size > 1024:
        return False, f"A matrix size {a_size} exceeds 1024 limit ((N+1)×N = {N+1}×{N})"

    b_size = N * M
    if b_size > 1024:
        return False, f"B matrix size {b_size} exceeds 1024 limit (N×M = {N}×{M})"
    
    return True, ""


def generate_test_case(testname, N, M, seed=None, num_sequences=3, 
                       min_length=1, max_length=32):
    valid, error_msg = validate_matrix_constraints(N, M)
    if not valid:
        print(f"Error: {error_msg}")
        return False
    
    test_dir = os.path.join("test-cases", testname)
    os.makedirs(test_dir, exist_ok=True)
    
    if seed is not None:
        np.random.seed(seed)
    
    A = generate_log_probabilities((N + 1, N), seed=seed, normalize_axis=1)
    B = generate_log_probabilities((N, M), seed=seed + 1 if seed else None, normalize_axis=1)
    
    sequences = generate_observation_sequences(
        M, num_sequences, min_length, max_length, 
        seed=seed + 2 if seed else None
    )
    
    n_file = os.path.join(test_dir, f"N_{testname}.dat")
    a_file = os.path.join(test_dir, f"A_{testname}.dat")
    b_file = os.path.join(test_dir, f"B_{testname}.dat")
    input_file = os.path.join(test_dir, f"input_{testname}.dat")
    
    write_n_file(n_file, N, M)
    write_a_matrix(a_file, A)
    write_b_matrix(b_file, B)
    write_input_sequences(input_file, sequences)
    
    success = generate_output_using_model(test_dir, testname)
    
    return success


def main():
    parser = argparse.ArgumentParser()
    
    parser.add_argument('testname', type=str)
    parser.add_argument('n', type=int)
    parser.add_argument('m', type=int)
    parser.add_argument('--seed', type=int, default=None)
    parser.add_argument('--num-sequences', type=int, default=3)
    parser.add_argument('--min-length', type=int, default=1)
    parser.add_argument('--max-length', type=int, default=32)
    
    args = parser.parse_args()
    
    if not (2 <= args.n <= 31):
        print("Error: N must be between 2 and 31 (inclusive)")
        sys.exit(1)
    
    if not (2 <= args.m <= 512):
        print("Error: M must be between 2 and 33 (inclusive)")
        sys.exit(1)
    
    if not (1 <= args.min_length <= 32):
        print("Error: min-length must be between 1 and 32 (inclusive)")
        sys.exit(1)
    
    if not (1 <= args.max_length <= 32):
        print("Error: max-length must be between 1 and 32 (inclusive)")
        sys.exit(1)
    
    if args.max_length < args.min_length:
        print("Error: max-length must be >= min-length")
        sys.exit(1)
    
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
