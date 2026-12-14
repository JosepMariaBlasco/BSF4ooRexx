# -----------------------------------------------------------------------------
# scripts/platform.sh -- what differs between Linux, macOS and Windows, for
# setup-oorexx.sh, build.sh and run-tests.sh (sourced, not run).
#
# On Windows the scripts run in Git Bash (the bash of Git for Windows, which
# GitHub's Windows runners have), with MSVC's environment already set (the
# CI uses ilammy/msvc-dev-cmd; by hand, start Git Bash from a "x64 Native
# Tools Command Prompt"). Git Bash rewrites arguments that look like POSIX
# paths when it starts a Windows program, and does it wrongly for compiler
# options (/O2) and for lists inside files (javac @list): here that rewriting
# is turned off, and every path given to a Windows program goes through nat
# (Git for Windows' own curl is one: a native program, not an MSYS one).
#
#   OS          linux | macos | windows
#   NPROC       number of processors
#   PSEP        separator of Java class paths and of PATH-like lists for
#               native programs (":" or ";")
#   LIBVAR      the variable the dynamic loader searches (LD_LIBRARY_PATH,
#               DYLD_LIBRARY_PATH, PATH)
#   BSFLIB      file name of the JNI library (libBSF4ooRexx850.so,
#               libBSF4ooRexx850.dylib, BSF4ooRexx850.dll)
#   nat PATH    the path as the system's own programs want it (Windows:
#               D:/a/b, forward slashes, which Java, cl and rexx all take)
#   natlist P.. the paths joined with PSEP, each through nat
#   sha1 FILE   the SHA-1 of a file
#   copy_tree SRC DEST  copy the files listed on stdin (relative to SRC),
#               keeping their directories (cp --parents, which macOS lacks)
#   TIMEOUT     a GNU timeout (on macOS, gtimeout from Homebrew's coreutils)
# -----------------------------------------------------------------------------

case "$(uname -s)" in
  Linux)                OS=linux ;;
  Darwin)               OS=macos ;;
  MINGW*|MSYS*|CYGWIN*) OS=windows ;;
  *) echo "unsupported system: $(uname -s)" >&2; exit 1 ;;
esac

NPROC="$(getconf _NPROCESSORS_ONLN 2> /dev/null || echo 2)"

case "$OS" in
  linux)   PSEP=":"; LIBVAR=LD_LIBRARY_PATH;   BSFLIB=libBSF4ooRexx850.so ;;
  macos)   PSEP=":"; LIBVAR=DYLD_LIBRARY_PATH; BSFLIB=libBSF4ooRexx850.dylib ;;
  windows) PSEP=";"; LIBVAR=PATH;              BSFLIB=BSF4ooRexx850.dll
           export MSYS2_ARG_CONV_EXCL='*' MSYS_NO_PATHCONV=1 ;;
esac

if [ "$OS" = windows ]; then
  nat() { cygpath -m "$1"; }
else
  nat() { printf '%s\n' "$1"; }
fi

natlist() {
  local out="" p
  for p in "$@"; do out="${out:+$out$PSEP}$(nat "$p")"; done
  printf '%s\n' "$out"
}

if command -v sha1sum > /dev/null; then
  sha1() { sha1sum "$1" | cut -c1-40; }
else
  sha1() { shasum -a 1 "$1" | cut -c1-40; }
fi

copy_tree() {   # copy_tree SRC DEST < list of files relative to SRC
  ( cd "$1" && tar -cf - -T - ) | tar -xf - -C "$2"
}

TIMEOUT=timeout
if [ "$OS" = macos ] || ! timeout --version > /dev/null 2>&1; then
  if command -v gtimeout > /dev/null; then TIMEOUT=gtimeout; else TIMEOUT=""; fi
fi
