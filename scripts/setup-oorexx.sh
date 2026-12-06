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
# Needs:  svn (installed with apt-get if missing), cmake, make, g++, and the
#         headers ooRexx's build asks for (libncurses-dev on Ubuntu).
# -----------------------------------------------------------------------------
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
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

SUDO=""; [ "$(id -u)" = 0 ] || SUDO="sudo"

if ! command -v svn > /dev/null; then
  echo "== installing subversion"
  $SUDO apt-get update -q > /dev/null
  $SUDO apt-get install -y -q subversion > /dev/null
fi

REV="${OOREXX_REV:-}"
if [ -z "$REV" ] || [ "$REV" = HEAD ]; then
  REV="$(svn_try svn info --show-item last-changed-revision "$SVN_URL")"
fi
case "$REV" in ''|*[!0-9]*) echo "not a revision number: \"$REV\"" >&2; exit 1 ;; esac

have="$("$PREFIX/bin/rexx" -v 2> /dev/null | sed -n '1s/.* r\([0-9][0-9]*\).*/\1/p' || true)"
if [ "$have" = "$REV" ]; then
  echo "== ooRexx trunk r$REV is already in $PREFIX"
else
  echo "== ooRexx trunk r$REV -> $PREFIX${have:+ (replacing r$have)}"
  SRC="$WORK/src-r$REV"; BLD="$WORK/bld-r$REV"
  mkdir -p "$WORK"
  if [ ! -f "$SRC/CMakeLists.txt" ]; then
    rm -rf "$SRC.tmp"
    svn_try svn export -q --force -r "$REV" "$SVN_URL" "$SRC.tmp"
    mv "$SRC.tmp" "$SRC"
  fi
  # An export is not a working copy: the revision is given to CMake.
  cmake -S "$SRC" -B "$BLD" -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX="$PREFIX" -DORX_BLD_LVL="$REV" > "$WORK/cmake-r$REV.log" 2>&1 \
    || { tail -30 "$WORK/cmake-r$REV.log"; echo "cmake failed: $WORK/cmake-r$REV.log" >&2; exit 1; }
  make -C "$BLD" -j"$(nproc)" > "$WORK/make-r$REV.log" 2>&1 \
    || { tail -40 "$WORK/make-r$REV.log"; echo "make failed: $WORK/make-r$REV.log" >&2; exit 1; }

  INSTALL_SUDO=""
  mkdir -p "$PREFIX" 2> /dev/null || true
  [ -w "$PREFIX" ] || INSTALL_SUDO="$SUDO"
  # A package of ooRexx in the same prefix would leave its own files behind.
  if [ "$PREFIX" = /usr/local ] && dpkg -s oorexx > /dev/null 2>&1; then
    echo "   removing the installed oorexx package"
    $SUDO dpkg -r oorexx > /dev/null 2>&1
  fi
  $INSTALL_SUDO make -C "$BLD" install > "$WORK/install-r$REV.log" 2>&1 \
    || { tail -20 "$WORK/install-r$REV.log"; echo "make install failed" >&2; exit 1; }
  if [ "$PREFIX" = /usr/local ]; then $SUDO ldconfig 2> /dev/null || true; fi
fi

if [ -n "${GITHUB_PATH:-}" ]; then
  echo "$PREFIX/bin" >> "$GITHUB_PATH"
  {
    echo "OOREXX_HOME=$PREFIX"
    echo "OOREXX_REV=$REV"
    echo "LD_LIBRARY_PATH=$PREFIX/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
  } >> "$GITHUB_ENV"
  [ -z "${GITHUB_STEP_SUMMARY:-}" ] || echo "ooRexx: main/trunk **r$REV**, built from SVN" >> "$GITHUB_STEP_SUMMARY"
elif [ "$PREFIX" != /usr/local ]; then
  echo "export PATH=\"$PREFIX/bin:\$PATH\" OOREXX_HOME=\"$PREFIX\""
  echo "export LD_LIBRARY_PATH=\"$PREFIX/lib\${LD_LIBRARY_PATH:+:\$LD_LIBRARY_PATH}\""
fi
LD_LIBRARY_PATH="$PREFIX/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" "$PREFIX/bin/rexx" -v | head -1
