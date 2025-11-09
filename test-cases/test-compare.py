import sys
import math
import struct

def hex_to_float(hex_str):
    "Convert 32-bit hex to float"
    return struct.unpack('!f', bytes.fromhex(hex_str))[0]

def compare_files(ref_path, eval_path, testname, tol=1e-5):
    with open(ref_path, "r") as f1, open(eval_path, "r") as f2:
        content1 = f1.read().strip().split('\n')
        content2 = f2.read().strip().split('\n')
        exp_lines = [line.strip().lower() for line in content1]
        eval_lines = [line.strip().lower() for line in content2]

    ok = True
    if len(exp_lines) != len(eval_lines):
        print(f"Line count mismatch: {len(exp_lines)} vs {len(eval_lines)}")
        ok = False

    n = len(exp_lines)
    i = 0

    while i < n and len(exp_lines) == len(eval_lines):
        if int(exp_lines[i], 16) == int(eval_lines[i], 16):
            i += 1
            continue
        if i >= n - 1 or (not (exp_lines[i+1] == eval_lines[i+1] == "ffffffff")):
            print(f"Line: {i+1}: Mismatch, either next line is not 'ffffffff' or it is the last line")
            ok = False

        try:
            exp_f = hex_to_float(exp_lines[i])
            eval_f = hex_to_float(eval_lines[i])
            if not math.isclose(exp_f, eval_f, rel_tol=tol, abs_tol=tol):
                print(f"Line {i+1}: Float mismatch {exp_f} ({exp_lines[i]}) vs {eval_f} ({eval_lines[i]})")
                ok = False
        except ValueError as e:
            print(f"Line {i+1}: Float conversion failed: {e}")
            ok = False

        i += 1

    if ok:
        print(f"\033[92mTEST {testname}: PASSED\033[0m")
    else:
        print(f"\033[91mTEST {testname}: FAILED\033[0m")

    return ok


if __name__ == "__main__":
    if len(sys.argv) != 4:
        print("Usage: python3 compare_outputs.py <expected_output.dat> <evaluated_output.dat> <testname>")
        sys.exit(1)

    if (compare_files(sys.argv[1], sys.argv[2], sys.argv[3])):
        sys.exit(0)
    else:
        sys.exit(1)
