#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# scripts/setup-oorexx.sh -- build and install the ooRexx this repository
# builds and tests against: ooRexx's trunk, from its Subversion repository.
#
# Usage:  scripts/setup-oorexx.sh [PREFIX]        (default PREFIX: /usr/local)
#
# No revision is pinned: by default it is the newest revision of main/trunk
# at the moment the script runs, in the CI and in a session alike. To build
# one given revision (to find which commit of ooRexx changed something, for
# instance), set OOREXX_REV to its number.
#
# The sources are exported to build/oorexx/ (ignored by git), built with
# CMake (Release) and installed in PREFIX, with sudo if PREFIX is not
# writable. Nothing is done if PREFIX already has that revision. Under GitHub
# Actions, PREFIX is added to the path and to the environment of the
# following steps (OOREXX_HOME, which scripts/build.sh reads).
#
# OOREXX_SRC=DIR: build from DIR, an export of main/trunk already made,
# instead of exporting it here; OOREXX_REV must then be its revision (the
# one a checkout would show: the build level). The CI's Windows and macOS
# jobs get it from a Linux job: the Windows runners have no svn.
#
# Linux, macOS, and Windows (Git Bash, with MSVC's environment set: see
# scripts/platform.sh). On Windows ooRexx installs flat, as its installer
# does: rexx.exe, the DLLs and rexx.img at the top of PREFIX, the headers
# and rexx.lib/rexxapi.lib in PREFIX/api. scripts/build.sh knows both
# layouts.
#
# Needs:  svn (installed with apt-get if missing, on Linux; not needed with
#         OOREXX_SRC), cmake (with Ninja on Windows), a C++ compiler (g++,
#         clang++, MSVC), and the headers ooRexx's build asks for
#         (libncurses-dev on Ubuntu).
# -----------------------------------------------------------------------------
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=platform.sh
. "$ROOT/scripts/platform.sh"
PREFIX="${1:-/usr/local}"
SVN_URL="https://svn.code.sf.net/p/oorexx/code-0/main/trunk"
WORK="$ROOT/build/oorexx"

# svn_try COMMAND...: SourceForge now and then refuses a connection; try up
# to five times, with a growing pause in between.
svn_try() {
  local n=1
  until "$@"; do
    [ "$n" -lt 5 ] || { echo "   failed after $n attempts: $*" >&2; return 1; }
    echo "   attempt $n failed, trying again in $((n * 10)) s: $*" >&2
    sleep $((n * 10)); n=$((n + 1))
  done
}

SUDO=""; [ "$OS" = windows ] || [ "$(id -u)" = 0 ] || SUDO="sudo"
# Where an installed ooRexx keeps rexx(.exe)
if [ "$OS" = windows ]; then BIN="$PREFIX"; else BIN="$PREFIX/bin"; fi

if [ -n "${OOREXX_SRC:-}" ]; then
  [ -f "$OOREXX_SRC/CMakeLists.txt" ] || { echo "OOREXX_SRC: no CMakeLists.txt in $OOREXX_SRC" >&2; exit 1; }
  [ -n "${OOREXX_REV:-}" ] || { echo "OOREXX_SRC needs OOREXX_REV" >&2; exit 1; }
elif ! command -v svn > /dev/null; then
  [ "$OS" = linux ] || { echo "no svn: install Subversion (macOS: brew install subversion), or use OOREXX_SRC" >&2; exit 1; }
  echo "== installing subversion"
  $SUDO apt-get update -q > /dev/null
  $SUDO apt-get install -y -q subversion > /dev/null
fi

REV="${OOREXX_REV:-}"
if [ -z "$REV" ] || [ "$REV" = HEAD ]; then
  REV="$(svn_try svn info --show-item last-changed-revision "$SVN_URL")"
fi
case "$REV" in ''|*[!0-9]*) echo "not a revision number: \"$REV\"" >&2; exit 1 ;; esac

have="$("$BIN/rexx" -v 2> /dev/null | sed -n '1s/.* r\([0-9][0-9]*\).*/\1/p' || true)"
if [ "$have" = "$REV" ]; then
  echo "== ooRexx trunk r$REV is already in $PREFIX"
else
  echo "== ooRexx trunk r$REV -> $PREFIX${have:+ (replacing r$have)}"
  SRC="${OOREXX_SRC:-$WORK/src-r$REV}"; BLD="$WORK/bld-r$REV"
  mkdir -p "$WORK"
  if [ ! -f "$SRC/CMakeLists.txt" ]; then
    rm -rf "$SRC.tmp"
    svn_try svn export -q --force -r "$REV" "$SVN_URL" "$SRC.tmp"
    mv "$SRC.tmp" "$SRC"
  fi
  # An export is not a working copy: the revision is given to CMake.
  # Before r13703 CMake does not take ORX_BLD_LVL: it is written in too.
  sed -i.bak "s/^set (ORX_BLD_LVL 0)/set (ORX_BLD_LVL $REV)/" "$SRC/CMakeLists.txt" && rm -f "$SRC/CMakeLists.txt.bak"
  GEN=(); [ "$OS" = windows ] && GEN=(-G Ninja)
  cmake ${GEN[@]+"${GEN[@]}"} -S "$(nat "$SRC")" -B "$(nat "$BLD")" -DCMAKE_BUILD_TYPE=Release -DBUILD_DOCS=OFF \
        -DCMAKE_INSTALL_PREFIX="$(nat "$PREFIX")" -DORX_BLD_LVL="$REV" > "$WORK/cmake-r$REV.log" 2>&1 \
    || { tail -30 "$WORK/cmake-r$REV.log"; echo "cmake failed: $WORK/cmake-r$REV.log" >&2; exit 1; }
  cmake --build "$(nat "$BLD")" -j "$NPROC" > "$WORK/make-r$REV.log" 2>&1 \
    || { tail -40 "$WORK/make-r$REV.log"; echo "build failed: $WORK/make-r$REV.log" >&2; exit 1; }

  INSTALL_SUDO=""
  mkdir -p "$PREFIX" 2> /dev/null || true
  [ -w "$PREFIX" ] || INSTALL_SUDO="$SUDO"
  # A package of ooRexx in the same prefix would leave its own files behind.
  if [ "$OS" = linux ] && [ "$PREFIX" = /usr/local ] && dpkg -s oorexx > /dev/null 2>&1; then
    echo "   removing the installed oorexx package"
    $SUDO dpkg -r oorexx > /dev/null 2>&1
  fi
  $INSTALL_SUDO cmake --install "$(nat "$BLD")" > "$WORK/install-r$REV.log" 2>&1 \
    || { tail -20 "$WORK/install-r$REV.log"; echo "install failed" >&2; exit 1; }
  if [ "$OS" = linux ] && [ "$PREFIX" = /usr/local ]; then $SUDO ldconfig 2> /dev/null || true; fi
  # rxapi, started by the rexx -v below, would keep files of PREFIX open
  [ "$OS" = windows ] && { taskkill /F /IM rxapi.exe > /dev/null 2>&1 || true; }
fi

if [ -n "${GITHUB_PATH:-}" ]; then
  if [ "$OS" = windows ]; then cygpath -w "$BIN"; else echo "$BIN"; fi >> "$GITHUB_PATH"
  {
    echo "OOREXX_HOME=$(nat "$PREFIX")"
    echo "OOREXX_REV=$REV"
    case "$OS" in
      linux) echo "LD_LIBRARY_PATH=$PREFIX/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" ;;
      macos) echo "DYLD_LIBRARY_PATH=$PREFIX/lib${DYLD_LIBRARY_PATH:+:$DYLD_LIBRARY_PATH}" ;;
    esac
  } >> "$GITHUB_ENV"
  [ -z "${GITHUB_STEP_SUMMARY:-}" ] || echo "ooRexx: main/trunk **r$REV**, built from SVN" >> "$GITHUB_STEP_SUMMARY"
elif [ "$PREFIX" != /usr/local ]; then
  echo "export PATH=\"$PREFIX/bin:\$PATH\" OOREXX_HOME=\"$PREFIX\""
  echo "export LD_LIBRARY_PATH=\"$PREFIX/lib\${LD_LIBRARY_PATH:+:\$LD_LIBRARY_PATH}\""
fi
LD_LIBRARY_PATH="$PREFIX/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" \
DYLD_LIBRARY_PATH="$PREFIX/lib${DYLD_LIBRARY_PATH:+:$DYLD_LIBRARY_PATH}" "$BIN/rexx" -v | head -1
[ "$OS" = windows ] && { taskkill /F /IM rxapi.exe > /dev/null 2>&1 || true; }
exit 0
