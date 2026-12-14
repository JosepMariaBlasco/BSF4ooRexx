#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# scripts/run-concurrency-test.sh -- javax.script under concurrency: several
# threads, one RexxScriptEngine each, compiling and evaluating at the same
# moment, in fresh JVMs (bsf4oorexx.dev/testUnits/concurrency/ConcurrencyTest.java;
# what can go wrong depends on the first load of BSF.CLS in each process).
#
# Usage:  scripts/run-concurrency-test.sh [-Dname=value ...]
#   after scripts/build.sh. The options are ConcurrencyTest's (runs, threads,
#   rounds, reuse, gc, warm, op, script, verbose); default here: runs=20.
#   CONCURRENCY_RUNS sets runs too. Exit status 0 if no evaluation failed.
#   Needs Java 9 or later to run (the jar itself is Java 8).
# -----------------------------------------------------------------------------
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=platform.sh
. "$ROOT/scripts/platform.sh"
OUT="$ROOT/build"
[ -f "$OUT/dist/env.sh" ] || { echo "no build/dist/env.sh: run scripts/build.sh first" >&2; exit 1; }
# shellcheck disable=SC1091
. "$OUT/dist/env.sh"
unset JAVA_TOOL_OPTIONS

T="$OUT/concurrency"
rm -rf "$T"; mkdir -p "$T"
"$JAVA_HOME/bin/javac" -nowarn -d "$(nat "$T")" -cp "$CLASSPATH" \
    "$(nat "$ROOT/bsf4oorexx.dev/testUnits/concurrency/ConcurrencyTest.java")"

cd "$T"
"$JAVA_HOME/bin/java" -Djava.library.path="$BSF_LIBPATH" -cp "$(nat "$T")$PSEP$CLASSPATH" \
    -Druns="${CONCURRENCY_RUNS:-20}" "$@" ConcurrencyTest 2>&1 | tee "$T/result.txt"
status=${PIPESTATUS[0]}
if [ "$OS" = windows ]; then taskkill /F /IM rxapi.exe > /dev/null 2>&1 || true; fi
exit "$status"
