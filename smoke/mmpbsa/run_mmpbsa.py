"""Run MMPBSA.py three ways on the inputs of make_inputs.sh, the way moldeck runs it
(``python <AMBERHOME>/bin/MMPBSA.py`` as a separate process, AMBERHOME set):

  gb      &gb igb=5             -> mmpbsa_py_energy
  pb      &pb                   -> mmpbsa_py_energy (its PBSA solver)
  decomp  &gb igb=5 + &decomp   -> sander (moldeck.mmgbsa's default, idecomp=1)

usage: python run_mmpbsa.py <AMBERHOME> <inputs folder> <output folder>
PATH is cut down to AMBERHOME/bin and the system folders, so a DLL or program the
package does not carry shows up here (Windows), not on the user's machine.
"""
import os
import shutil
import subprocess
import sys
from pathlib import Path

CASES = {
    "gb": "&general\n  startframe=1, endframe=1, keep_files=0,\n/\n&gb\n  igb=5, saltcon=0.15,\n/\n",
    "pb": "&general\n  startframe=1, endframe=1, keep_files=0,\n/\n&pb\n  istrng=0.15,\n/\n",
    "decomp": ("&general\n  startframe=1, endframe=1, keep_files=0,\n/\n&gb\n  igb=5, saltcon=0.15,\n/\n"
               "&decomp\n  idecomp=1, dec_verbose=0,\n/\n"),
}


def main():
    amberhome, inputs, out = (Path(a).resolve() for a in sys.argv[1:4])
    env = dict(os.environ)
    env["AMBERHOME"] = str(amberhome)
    env["PYTHONDONTWRITEBYTECODE"] = "1"      # this runs inside the package: leave no __pycache__
    system = ([os.path.join(os.environ.get("SystemRoot", r"C:\Windows"), d) for d in ("System32", "")]
              if os.name == "nt" else ["/usr/bin", "/bin"])
    env["PATH"] = os.pathsep.join([str(amberhome / "bin")] + system)
    bad = 0
    for name, text in CASES.items():
        d = out / name
        d.mkdir(parents=True, exist_ok=True)
        for f in ("complex.prmtop", "receptor.prmtop", "ligand.prmtop", "complex.inpcrd"):
            shutil.copy2(inputs / f, d / f)
        (d / "mmpbsa.in").write_text(text, encoding="ascii")
        cmd = [sys.executable, str(amberhome / "bin" / "MMPBSA.py"), "-O", "-i", "mmpbsa.in",
               "-o", "FINAL_RESULTS.dat", "-cp", "complex.prmtop", "-rp", "receptor.prmtop",
               "-lp", "ligand.prmtop", "-y", "complex.inpcrd"]
        if name == "decomp":
            cmd += ["-do", "FINAL_DECOMP.dat"]
        r = subprocess.run(cmd, cwd=d, env=env, capture_output=True, text=True, stdin=subprocess.DEVNULL)
        (d / "run.log").write_text(r.stdout + r.stderr, encoding="utf-8")
        ok = r.returncode == 0 and (d / "FINAL_RESULTS.dat").is_file()
        print("%-7s rc=%d %s" % (name, r.returncode, "OK" if ok else "NG"))
        if not ok:
            print((r.stdout + r.stderr)[-3000:])
            bad += 1
        else:
            delta = [l for l in (d / "FINAL_RESULTS.dat").read_text().splitlines() if "DELTA TOTAL" in l]
            print("        " + (delta[-1].strip() if delta else "(no DELTA TOTAL line)"))
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
