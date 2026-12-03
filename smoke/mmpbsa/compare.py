"""Compare the MMPBSA.py outputs of the Windows and Linux builds, case by case.

Every line of FINAL_RESULTS.dat / FINAL_DECOMP.dat that carries numbers must match
exactly (MMPBSA.py prints them rounded); lines that name files, folders, dates or
program paths are skipped. usage: python compare.py <windows out> <linux out>
"""
import re
import sys
from pathlib import Path

SKIP = re.compile(r"(\| *Run on|[Ff]ile|\.prmtop|\.inpcrd|\.in\b|AMBERHOME|[A-Za-z]:\\|/home/|/d/|/c/|"
                   r"mmpbsa_py_energy|sander|Using|found|program)")
NUM = re.compile(r"-?\d+\.\d+")


def numbers(path):
    out = []
    for line in Path(path).read_text(errors="replace").splitlines():
        if SKIP.search(line):
            continue
        nums = NUM.findall(line)
        if nums:
            out.append((re.sub(r"\s+", " ", NUM.sub("#", line)).strip(), nums))
    return out


def main():
    win, lin = Path(sys.argv[1]), Path(sys.argv[2])
    bad = 0
    for case in ("gb", "pb", "decomp"):
        for name in ("FINAL_RESULTS.dat", "FINAL_DECOMP.dat"):
            a, b = win / case / name, lin / case / name
            if not b.exists() and not a.exists():
                continue
            if not (a.exists() and b.exists()):
                print("%s/%s: only on %s" % (case, name, "Windows" if a.exists() else "Linux"))
                bad += 1
                continue
            na, nb = numbers(a), numbers(b)
            diff = [(x, y) for x, y in zip(na, nb) if x != y]
            if len(na) != len(nb) or diff:
                bad += 1
                print("%s/%s: %d vs %d numeric lines, %d differ" % (case, name, len(na), len(nb), len(diff)))
                for x, y in diff[:8]:
                    print("   win:", x, "\n   lin:", y)
            else:
                print("%s/%s: %d numeric lines identical" % (case, name, len(na)))
    print("RESULT:", "OK" if not bad else "DIFFER")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
