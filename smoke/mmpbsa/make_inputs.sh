#!/usr/bin/env bash
# Inputs for the MMPBSA.py check: a capped tripeptide (receptor) and a capped
# Glu (ligand) built by tleap with mbondi2 radii, 6 A apart, and their complex.
# The complex's coordinates serve as a one-frame trajectory.
set -euo pipefail
OUT="${1:?output folder}"
mkdir -p "$OUT" && cd "$OUT"
if [[ -x "$AMBERHOME/bin/teLeap.exe" || -x "$AMBERHOME/bin/teLeap" ]]; then
  LEAP=("$AMBERHOME/bin/teLeap" -I"$AMBERHOME/dat/leap/prep" -I"$AMBERHOME/dat/leap/lib"
        -I"$AMBERHOME/dat/leap/parm" -I"$AMBERHOME/dat/leap/cmd")
else
  LEAP=(tleap)
fi
cat > system.leap <<'LEAPIN'
source leaprc.protein.ff14SB
set default PBRadii mbondi2
r = sequence { ACE ALA LYS ALA NME }
l = sequence { ACE GLU NME }
translate l { 6.0 0.0 0.0 }
c = combine { r l }
saveamberparm c complex.prmtop complex.inpcrd
saveamberparm r receptor.prmtop receptor.inpcrd
saveamberparm l ligand.prmtop ligand.inpcrd
quit
LEAPIN
"${LEAP[@]}" -f system.leap > system.leap.log 2>&1
for f in complex receptor ligand; do test -s $f.prmtop; done
grep -c "%FLAG" complex.prmtop
