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
    N = int(file.readline(), 16)
    M = int(file.readline(), 16)

A_data = [[0. for j in range(N)] for i in range(N + 1)]

with open(files + a_file, "r") as file:
    for i in range(N+1):
        for j in range(N):
            A_data[i][j] = struct.unpack('!f', bytes.fromhex(file.readline()))[0]

B_data = [[0. for j in range(M)] for i in range(N)]
with open(files + b_file, "r") as file:
    for i in range(N):
        for j in range(M):
            row = file.readline()
            B_data[i][j] = struct.unpack('!f', bytes.fromhex(row))[0]

inputs = []
with open(files + input_file, "r") as file:
    curr = []
    for line in file:
        if int(line.strip(), 16) == 0 and len(curr) == 0:
            break
        if line.strip() == "F"*8:
            inputs.append(curr)
            curr = []
        else:
            curr.append(int(line, 16))

# print(inputs)

for input in inputs:
    T = len(input)
    prob = [0. for i in range(N)]
    temp = [0. for i in range(N)]
    backtrack = [[0 for i in range(N)] for j in range(T)]
    # t = 1
    for j in range(N):
        prob[j] = A_data[0][j] + B_data[j][input[0] - 1]
        # print(struct.pack('!f', prob[j]).hex())


    # t > 1
    for t in range(1, T):
        for j in range(N):
            a_ij = [A_data[i+1][j] for i in range(N)]
            scores = np.array(prob) + np.array(a_ij)
            mx_idx = np.argmax(scores)
            mx_val = scores[mx_idx]
            temp[j] = mx_val + B_data[j][input[t] - 1]
            print("probab", t, j, struct.pack('!f', temp[j]).hex())
            backtrack[t][j] = mx_idx + 1
            print("bt write", t, j, backtrack[t][j])
        prob = temp.copy()

    path = [0] * T
    v_prob = max(prob)
    path[T-1] = np.argmax(prob) + 1
    for t in range(T-2, -1, -1):
        path[t] = backtrack[t+1][path[t+1] - 1]
    for i in path:
        print(f"{i:08x}")
    print(struct.pack('!f', v_prob).hex())
    print("f"*8)
print("0"*8)
