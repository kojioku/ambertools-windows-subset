#!/usr/bin/env bash
# Source fixes needed for a MinGW build. Run from the directory that holds
# ambertools26_src.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC=ambertools26_src/AmberTools/src

# kmmd calls POSIX getline(), which MinGW lacks.
cp "$HERE/mingw_getline.h" "$SRC/kmmd/mingw_getline.h"
if ! grep -q mingw_getline "$SRC/kmmd/CMakeLists.txt"; then
  cat >> "$SRC/kmmd/CMakeLists.txt" <<'CMK'

if(MINGW)
	target_compile_options(kmmd PRIVATE -include ${CMAKE_CURRENT_SOURCE_DIR}/mingw_getline.h)
endif()
CMK
fi

# leap's OFF library reader (database.c) records entry offsets with ftell and
# jumps back with fseek. On Windows a text-mode stream over LF-only files gives
# offsets that do not round-trip, so amino12.lib is read from the wrong place
# (box values of 1e-312) and teLeap crashes. Open the database in binary mode,
# which is what POSIX does anyway.
DB=ambertools26_src/AmberTools/src/leap/src/leap/database.c
sed -i -E 's/(FOPEN(NO)?COMPLAIN\( *[a-zA-Z>.-]+, *)"(r|w)(\+?)"/\1"\3\4b"/' "$DB"
n=$(grep -cE 'FOPEN(NO)?COMPLAIN\(.*"(r|w)\+?b"' "$DB")
echo "database.c: $n fopen calls switched to binary mode"
test "$n" -eq 9
# cpptraj's bundled helPME sizes its cache blocks with sysconf(_SC_PAGESIZE),
# which MinGW's unistd.h does not provide (run 41558870520: "'_SC_PAGESIZE' was
# not declared"). Use the x86-64 Windows page size there; it only tunes blocking.
H=$SRC/cpptraj/src/helpme_standalone.h
if ! grep -q HELPME_PAGESIZE "$H"; then
  n=$(grep -c 'sysconf(_SC_PAGESIZE)' "$H")
  test "$n" -eq 1
  sed -i 's/sysconf(_SC_PAGESIZE)/HELPME_PAGESIZE/' "$H"
  sed -i '0,/#include <unistd.h>/s//#include <unistd.h>\n#if defined(_WIN32) \&\& !defined(_SC_PAGESIZE)\n#define HELPME_PAGESIZE 4096L  \/\* x86-64 Windows page size; MinGW has no sysconf \*\/\n#else\n#define HELPME_PAGESIZE sysconf(_SC_PAGESIZE)\n#endif/' "$H"
  grep -n -A5 '#include <unistd.h>' "$H" | head -7
  test "$(grep -c HELPME_PAGESIZE "$H")" -eq 3
fi

# cpptraj's DTR (Desmond) trajectory reader is switched off only for MSVC; its
# _WIN32 branch lacks the headers for open/lseek/htonl, so MinGW would stop
# there. Treat MinGW like MSVC (the reader is not needed for this subset).
CM=$SRC/cpptraj/src/CMakeLists.txt
if ! grep -q 'NOT MSVC AND NOT MINGW' "$CM"; then
  test "$(grep -c '^if(NOT MSVC)$' "$CM")" -eq 1
  sed -i 's/^if(NOT MSVC)$/if(NOT MSVC AND NOT MINGW)/' "$CM"
  grep -n -A1 'NOT MSVC AND NOT MINGW' "$CM"
fi

# cpptraj's LEaP interface pipes tleap through popen, which cpptraj already
# turns off for MSVC ("cannot be used on windows"); do the same for MinGW.
LI=$SRC/cpptraj/src/LeapInterface.cpp
if ! grep -q '__MINGW32__' "$LI"; then
  test "$(grep -c '^# ifdef _MSC_VER$' "$LI")" -eq 2
  sed -i 's/^# ifdef _MSC_VER$/# if defined(_MSC_VER) || defined(__MINGW32__)/' "$LI"
  test "$(grep -c '__MINGW32__' "$LI")" -eq 2
fi

# MMPBSA.py for Windows. AmberTools turns mmpbsa_py off with the other Python
# programs when BUILD_PYTHON is off; this subset keeps BUILD_PYTHON off (it does
# not install Python packages) but wants mmpbsa_py_energy / mmpbsa_py_nabnmode
# built, and ships MMPBSA.py itself as files (see the Package step). Take
# mmpbsa_py out of that list only.
WT=ambertools26_src/cmake/WhichTools.cmake
if grep -q 'Python programs are disabled" pysander pytraj pymsmt mmpbsa_py parmed' "$WT"; then
  sed -i 's/"Python programs are disabled" pysander pytraj pymsmt mmpbsa_py parmed/"Python programs are disabled" pysander pytraj pymsmt parmed/' "$WT"
fi
grep -n 'Python programs are disabled' "$WT"
! grep 'Python programs are disabled' "$WT" | grep -q mmpbsa_py

# mmpbsa_py_energy and mmpbsa_py_nabnmode call getline() too (run 47003614185:
# "implicit declaration of function 'getline'"); give them the same header.
cp "$HERE/mingw_getline.h" "$SRC/mmpbsa_py/mingw_getline.h"
if ! grep -q mingw_getline "$SRC/mmpbsa_py/CMakeLists.txt"; then
  cat >> "$SRC/mmpbsa_py/CMakeLists.txt" <<'CMK'

if(MINGW)
	target_compile_options(mmpbsa_py_energy PRIVATE -include ${CMAKE_CURRENT_SOURCE_DIR}/mingw_getline.h)
	target_compile_options(mmpbsa_py_nabnmode PRIVATE -include ${CMAKE_CURRENT_SOURCE_DIR}/mingw_getline.h)
endif()
CMK
fi

# Calculation.run closes the stdout file twice and never the stderr one
# ("if own_handlee: process_stdout.close()"). Linux removes an open file anyway;
# Windows refuses, and MMPBSA.py stopped at its clean-up (run 47010469017:
# WinError 32 on _MMPBSA_ligand_gb.mdout.0). Close the stderr file.
CA=$SRC/mmpbsa_py/MMPBSA_mods/calculation.py
if grep -q '^         if own_handlee: process_stdout.close()$' "$CA"; then
  test "$(grep -c '^         if own_handlee: process_stdout.close()$' "$CA")" -eq 1
  sed -i 's/^         if own_handlee: process_stdout.close()$/         if own_handlee: process_stderr.close()/' "$CA"
fi
grep -n 'if own_handlee: process_stderr.close()' "$CA"

# The decomposition reader keeps one file open per system (DecompOut.decfile) and
# closes it only on reaching the end of the last file. The binding parser stops
# reading the receptor's and ligand's files as soon as the complex runs out, so
# those stay open; Windows then cannot remove them at the clean-up (run
# 47013651270: WinError 32 on _MMPBSA_ligand_gb.mdout.0). Close all three once
# the frames are counted (closing a closed file is harmless).
AO=$SRC/mmpbsa_py/MMPBSA_mods/amber_outputs.py
if ! grep -q 'for _out in (self.com, self.rec, self.lig)' "$AO"; then
  n=$(grep -c '^      self.num_com_frames = self.numframes$' "$AO")
  test "$n" -ge 1
  sed -i 's/^      self.num_com_frames = self.numframes$/      for _out in (self.com, self.rec, self.lig): _out.decfile.close()\n      self.num_com_frames = self.numframes/' "$AO"
fi
grep -n 'for _out in (self.com, self.rec, self.lig)' "$AO"

# MMPBSA.py looks for its programs as AMBERHOME/bin/<name> with no extension,
# which on Windows is <name>.exe: accept that (Windows starts "sander" as
# sander.exe, so the path it returns works as it is).
FP=$SRC/mmpbsa_py/MMPBSA_mods/findprogs.py
if ! grep -q "filename + '.exe'" "$FP"; then
  test "$(grep -c '^      return os.path.exists(filename) and os.access(filename, os.X_OK)$' "$FP")" -eq 1
  sed -i "s/^      return os.path.exists(filename) and os.access(filename, os.X_OK)$/      if os.name == 'nt' and not os.path.exists(filename) and os.path.exists(filename + '.exe'):\n         filename = filename + '.exe'\n      return os.path.exists(filename) and os.access(filename, os.X_OK)/" "$FP"
  grep -n -B1 -A3 "filename + '.exe'" "$FP"
fi

echo "patches applied"
