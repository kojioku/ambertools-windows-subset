# Licence texts the MSYS2 packages do not install

`smoke/bundle_dlls.sh` copies each bundled DLL's licence files from
`/ucrt64/share/licenses/<package>`, but the fftw and nlopt packages install none there.
These texts come from the upstream sources of the same versions as the bundled DLLs
(the Package step stops if the versions change):

- `mingw/fftw/` — fftw 3.3.11 (`libfftw3-3.dll`, GPL-2.0-or-later): COPYING, COPYRIGHT
  from fftw-3.3.11.tar.gz
- `mingw/nlopt/` — nlopt 2.11.0 (`libnlopt.dll`, LGPL-2.1-or-later): COPYING,
  COPYING.LGPL-2.1, COPYRIGHT, AUTHORS from mingw-w64-nlopt-2.11.0-1.src.tar.zst

Until 2026-12 they were added to the built archive by hand; this puts them in every build.
