import os
import subprocess
import sys
from tqdm import tqdm

def main():
    tests_dir = 'test-cases'
    if not os.path.isdir(tests_dir):
        print("No test-cases directory found.")
        sys.exit(1)

    test_names = [d for d in os.listdir(tests_dir)
                  if os.path.isdir(os.path.join(tests_dir, d))]
    test_names.sort()

    if not test_names:
        print("No test directories found.")
        sys.exit(1)

    failures = []
    bar = tqdm(test_names, desc="Running tests")
    for testname in bar:
        bar.set_description(f"Running test: {testname}")
        result = subprocess.run(
            ['make', 'test', f'TESTNAME={testname}', '--no-print-directory'],
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, universal_newlines=True
        )
        if result.returncode != 0:
            failures.append(testname)

    print("\nSummary:")
    if not failures:
        print("All tests passed.")
        sys.exit(0)
    else:
        print("Failed tests:")
        for fail in failures:
            print(f"  {fail}")
        sys.exit(1)

if __name__ == "__main__":
    main()
