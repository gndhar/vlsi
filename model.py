import argparse

parser = argparse.ArgumentParser()

parser.add_argument("-t", "--testcase", default="small")

args = parser.parse_args()

testcase = args.testcase

files = "./test-cases/" + testcase + "/"

import os
import struct
import numpy as np

file_names = os.listdir(files)

n_file = next(file_name for file_name in file_names if file_name.startswith("N_") and file_name.endswith(".dat"))

a_file = next(file_name for file_name in file_names if file_name.startswith("A_") and file_name.endswith(".dat"))

b_file = next(file_name for file_name in file_names if file_name.startswith("B_") and file_name.endswith(".dat"))

input_file = next(file_name for file_name in file_names if file_name.startswith("input_") and file_name.endswith(".dat"))

with open(files + n_file, "r") as file:
    N = int(file.readline().strip(), 16)
    M = int(file.readline().strip(), 16)

# print(f"# N={N}, M={M}", file=__import__('sys').stderr)

A_data = [[0. for j in range(N)] for i in range(N + 1)]

with open(files + a_file, "r") as file:
    for i in range(N+1):
        for j in range(N):
            line = file.readline().strip()
            A_data[i][j] = struct.unpack('!f', bytes.fromhex(line))[0]

B_data = [[0. for j in range(M)] for i in range(N)]
with open(files + b_file, "r") as file:
    for i in range(N):
        for j in range(M):
            line = file.readline().strip()
            B_data[i][j] = struct.unpack('!f', bytes.fromhex(line))[0]

inputs = []
with open(files + input_file, "r") as file:
    curr = []
    for line in file:
        line = line.strip().lower()  # normalize to lowercase
        val = int(line, 16)
        
        if val == 0xFFFFFFFF:
            # End of sequence marker
            if len(curr) > 0:
                inputs.append(curr)
                curr = []
        elif val == 0:
            # End of all sequences
            break
        else:
            # Regular observation (1-indexed)
            curr.append(val)

# print(f"# Processing {len(inputs)} sequences", file=__import__('sys').stderr)

for seq_idx, input in enumerate(inputs):
    T = len(input)
    # print(f"# Sequence {seq_idx+1}: length={T}, obs={input}", file=__import__('sys').stderr)
    
    prob = [0. for i in range(N)]
    temp = [0. for i in range(N)]
    backtrack = [[0 for i in range(N)] for j in range(T)]
    
    # t = 0 (first observation)
    for j in range(N):
        # Initial probability: from start state q0 to state j, observing input[0]
        prob[j] = A_data[0][j] + B_data[j][input[0] - 1]

    # t = 1 to T-1
    for t in range(1, T):
        for j in range(N):
            # Transition probabilities from all states to state j
            a_ij = [A_data[i+1][j] for i in range(N)]
            scores = np.array(prob) + np.array(a_ij)
            mx_idx = np.argmax(scores)
            mx_val = scores[mx_idx]
            temp[j] = mx_val + B_data[j][input[t] - 1]
            backtrack[t][j] = mx_idx + 1  # Store 1-indexed state
        prob = temp.copy()

    # Traceback
    path = [0] * T
    v_prob = max(prob)
    path[T-1] = np.argmax(prob) + 1  # 1-indexed
    
    for t in range(T-2, -1, -1):
        path[t] = backtrack[t+1][path[t+1] - 1]
    
    # Output the path
    for state in path:
        print(f"{state:08x}")
    
    # Output the probability
    print(struct.pack('!f', v_prob).hex())
    
    # End of sequence marker
    print("ffffffff")

# End of all sequences
print("00000000")