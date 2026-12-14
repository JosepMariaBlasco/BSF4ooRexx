#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# scripts/build.sh -- build BSF4ooRexx 850 from this tree, on Linux, macOS
# or Windows (Git Bash with MSVC's environment: see scripts/platform.sh).
#
# The upstream build is a set of Windows batch files (compile_all.cmd,
# bsf4oorexx.dev/cmpj.cmd, bsf4oorexx.dev/source_cc/Makefile-64-linux,
# createDistributionForBSF4ooRexx8.cmd). This script does the same steps,
# without changing any file of the imported tree: everything goes to build/
# (ignored by git). The JNI library is compiled as the Makefiles of
# source_cc/ do: Makefile-64-linux (g++), Makefile-all-macosx (clang++, the
# architecture of the machine), Makefile-64-windows (cl, with the release
# flags and BSF4ooRexx-64.def).
#
# Usage:  scripts/build.sh [all|java|native|dist|clean]     (default: all)
#
# Needs:  a JDK >= 9 (javac --release 8), a C++ compiler (g++, clang++,
#         cl), make-free; curl for the dependencies from Maven Central;
#         ooRexx 5.x installed (headers and librexx/librexxapi, or rexx.lib
#         and rexxapi.lib in api/ on Windows; default: where rexx is, or
#         set OOREXX_HOME).
#
# Output:
#   build/classes/                     compiled classes
#   build/bsf4ooRexx-v850-dev-bin.jar  the jar (same layout as the
#                                      published bsf4ooRexx-v850-*-bin.jar)
#   build/lib/libBSF4ooRexx850.so      the JNI library (.dylib on macOS,
#                                      BSF4ooRexx850.dll on Windows)
#   build/dist/                        a runnable layout: Rexx packages,
#                                      jar, library, and env.sh to source
#
# What is compiled from source, and what is not:
#   - from source: bsf4oorexx.dev/source_java/*.java (org.rexxla.bsf.*,
#     org.oorexx.handlers.jdor), org/apache/bsf (Rony's patched BSF 2.4,
#     with the Java, JavaClass, JavaScript and XSLT engines), org/oorexx
#     (datergf, misc, uno).
#   - copied as committed .class files (third-party code): org/codehaus
#     (Janino), and org/apache/bsf/engines/{jacl,jython,netrexx} and
#     org/apache/taglibs, whose dependencies are not on Maven Central in a
#     usable version.
#   - not built: the OpenOffice/LibreOffice script provider (com/sun/star/...,
#     needs ScriptFramework.jar), the .NET/CLR support, the installers.
# -----------------------------------------------------------------------------
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=platform.sh
. "$ROOT/scripts/platform.sh"
DEV="$ROOT/bsf4oorexx.dev"
OUT="${BUILD_DIR:-$ROOT/build}"
DEPS="$OUT/deps"
CLASSES="$OUT/classes"
JAR="$OUT/bsf4ooRexx-v850-dev-bin.jar"

: "${JAVA_HOME:=$(dirname "$(dirname "$(readlink -f "$(command -v javac)")")")}"
JAVA_HOME="$(nat "$JAVA_HOME")"; export JAVA_HOME
if [ -z "${OOREXX_HOME:-}" ]; then
  OOREXX_HOME="$(dirname "$(readlink -f "$(command -v rexx)")")"
  [ "$OS" = windows ] || OOREXX_HOME="$(dirname "$OOREXX_HOME")"
fi
OOREXX_HOME="$(nat "$OOREXX_HOME")"
# The installer's layout (Windows) or the usual one
if [ -f "$OOREXX_HOME/api/oorexxapi.h" ]; then
  OOREXX_INC="$OOREXX_HOME/api"; OOREXX_LIB="$OOREXX_HOME/api"; OOREXX_BIN="$OOREXX_HOME"
else
  OOREXX_INC="$OOREXX_HOME/include"; OOREXX_LIB="$OOREXX_HOME/lib"; OOREXX_BIN="$OOREXX_HOME/bin"
fi

JAVAC=("$JAVA_HOME/bin/javac" --release 8 -encoding ISO-8859-1 -nowarn -Xlint:none -XDsuppressNotes)

log() { printf '\n== %s\n' "$*"; }

# ---------------------------------------------------------------- deps
# Maven Central artifacts used only at compile time (none goes into the jar).
MAVEN=https://repo1.maven.org/maven2
DEPS_LIST=(
  "org/libreoffice/libreoffice/7.6.7/libreoffice-7.6.7.jar"   # UNO (org.oorexx.uno, org.oorexx.misc)
  "org/mozilla/rhino/1.7.15/rhino-1.7.15.jar"                  # BSF JavaScript engine
)

# fetch URL FILE: download, trying up to FETCH_TRIES times (default 6), with a
# growing pause in between. Maven Central throttles: it has answered 429, and
# 404 with a retry-after header, to requests for files that are there, so
# every failure is retried (curl's own --retry does not retry a 404).
fetch() {
  local url="$1" out="$2" tries="${FETCH_TRIES:-6}" n=1
  until curl -fsSL -o "$(nat "$out")" "$url"; do
    if [ "$n" -ge "$tries" ]; then
      echo "   cannot fetch $url ($n attempts)" >&2
      return 1
    fi
    echo "   $(basename "$url"): attempt $n failed, trying again in $((n * 5)) s" >&2
    sleep $((n * 5))
    n=$((n + 1))
  done
}

fetch_deps() {
  log "dependencies (Maven Central) -> $DEPS"
  mkdir -p "$DEPS"
  local p f
  for p in "${DEPS_LIST[@]}"; do
    f="$DEPS/$(basename "$p")"
    if [ ! -s "$f" ]; then
      fetch "$MAVEN/$p" "$f.tmp"
      fetch "$MAVEN/$p.sha1" "$f.sha1.tmp"
      [ "$(cut -c1-40 "$f.sha1.tmp")" = "$(sha1 "$f.tmp")" ] \
        || { echo "   $(basename "$p"): SHA-1 does not match" >&2; exit 1; }
      rm -f "$f.sha1.tmp"
      mv "$f.tmp" "$f"
    fi
    echo "   $(basename "$f")"
  done
}


# ---------------------------------------------------------------- java
build_java() {
  fetch_deps
  log "Java -> $CLASSES (javac --release 8, $("$JAVA_HOME/bin/javac" -version 2>&1 | grep ^javac))"
  rm -rf "$CLASSES"; mkdir -p "$CLASSES"
  local lists="$OUT/javac-lists"; rm -rf "$lists"; mkdir -p "$lists"

  local CP
  CP=$(natlist "$CLASSES" "$ROOT/jars/Xalan/xalan.jar" "$ROOT/jars/Xalan/xercesImpl.jar" \
               "$ROOT/jars/Xalan/junit.jar" "$DEPS"/*.jar)
  local C; C="$(nat "$CLASSES")"

  # 1. Precompiled classes committed to the tree (byte-identical to the ones
  #    in the published bsf4ooRexx-v850-20260326-bin.jar), for third-party
  #    code: Janino (vendored; its sources need Apache Ant and Java 9 to
  #    compile), and the parts whose dependencies (Jacl, Jython 2.2, NetRexx,
  #    the JSP/servlet API) are not available here.
  ( cd "$ROOT"
    find org/codehaus org/apache/bsf/engines/jacl org/apache/bsf/engines/jython \
         org/apache/bsf/engines/netrexx org/apache/taglibs/bsf -name '*.class' ) \
    | copy_tree "$ROOT" "$CLASSES"
  echo "   copied precompiled: org/codehaus (Janino), bsf engines/{jacl,jython,netrexx}, taglibs/bsf"

  # 2. Apache BSF (Rony's patched copy of BSF 2.4), from the repository root.
  #    The engines whose dependencies are not available are left out here,
  #    and so is util/event/rgf/ (a second EventAdapterRegistry in the same
  #    package, not in the published jar).
  ( cd "$ROOT"
    find org/apache/bsf -name '*.java' \
      | grep -v -E '^org/apache/bsf/engines/(jacl|jython|netrexx)/' \
      | grep -v -E '^org/apache/bsf/util/event/rgf/' \
      | sort > "$lists/apache-bsf.txt" )
  ( cd "$ROOT" && "${JAVAC[@]}" -cp "$CP" -d "$C" @"$(nat "$lists/apache-bsf.txt")" )
  echo "   org/apache/bsf: $(wc -l < "$lists/apache-bsf.txt") files"

  # 3. The BSF4ooRexx Java side. The master copies live in
  #    bsf4oorexx.dev/source_java/ (cmpj.cmd compiles them there and copies
  #    them into org/...; the copies under org/rexxla in this tree are partial
  #    and older). RexxDispatcher is package org.rexxla.bsf; JavaDrawingHandler
  #    is org.oorexx.handlers.jdor; everything else org.rexxla.bsf.engines.rexx.
  ( cd "$DEV/source_java" && ls ./*.java | sort ) > "$lists/source_java.txt"
  ( cd "$DEV/source_java" && "${JAVAC[@]}" -cp "$CP" -d "$C" @"$(nat "$lists/source_java.txt")" )
  echo "   bsf4oorexx.dev/source_java: $(wc -l < "$lists/source_java.txt") files"

  # 4. org/oorexx (datergf, misc, uno), against LibreOffice's UNO jar.
  #    org/oorexx/datergf/test/*.java are in the unnamed package; the
  #    published jar carries their classes in that directory, so they are
  #    compiled apart and put there.
  ( cd "$ROOT" && find org/oorexx -name '*.java' ! -path '*/datergf/test/*' | sort > "$lists/oorexx.txt" )
  ( cd "$ROOT" && "${JAVAC[@]}" -cp "$CP" -d "$C" @"$(nat "$lists/oorexx.txt")" )
  mkdir -p "$CLASSES/org/oorexx/datergf/test"
  ( cd "$ROOT/org/oorexx/datergf/test" && "${JAVAC[@]}" -cp "$CP" -d "$C/org/oorexx/datergf/test" ./*.java )
  echo "   org/oorexx: $(( $(wc -l < "$lists/oorexx.txt") + $(ls "$ROOT"/org/oorexx/datergf/test/*.java | wc -l) )) files"

  # 5. Resources: as createDistributionForBSF4ooRexx8.cmd does (jar the
  #    directories, then delete *.java, *.txt, *.cmd, backups), every other
  #    file under those directories goes into the jar too.
  mkdir -p "$CLASSES/META-INF"
  cp -r "$ROOT/META-INF/services" "$CLASSES/META-INF/"
  ( cd "$ROOT" && find org/apache/bsf org/apache/taglibs org/codehaus org/rexxla org/oorexx -type f \
      ! -name '*.java' ! -name '*.class' ! -name '*.txt' ! -name '*.cmd' ! -name '*~' \
      ! -path '*bkp*' ! -path '*tmp*' ! -path '*.idea*' ! -name 'bin.iml' ) \
    | copy_tree "$ROOT" "$CLASSES"
  cp "$ROOT"/Apache_LICENSE_2.0.txt "$ROOT"/janino_LICENSE.TXT \
     "$ROOT"/jni4net-MIT-LICENSE.txt "$ROOT"/xdg-utils_freedesktop_org_LICENSE.txt "$CLASSES/"
  # NOTICE.txt, which the published jar has, is not in the SVN repository.

  log "jar -> $JAR"
  rm -f "$JAR"
  ( cd "$CLASSES" && "$JAVA_HOME/bin/jar" --create --file "$(nat "$JAR")" --no-manifest . )
  echo "   $("$JAVA_HOME/bin/jar" --list --file "$(nat "$JAR")" | wc -l | tr -d ' ') entries"
}

# ---------------------------------------------------------------- native
build_native() {
  log "JNI library -> $OUT/lib/$BSFLIB (ooRexx at $OOREXX_HOME)"
  mkdir -p "$OUT/lib" "$OUT/obj"
  local SRC="$DEV/source_cc" W="$OUT/obj/compile-warnings.txt"
  case "$OS" in
  linux)
    # Flags as in source_cc/Makefile-64-linux (gcc compiling a .cc with
    # -D__cplusplus; here g++, which defines __cplusplus itself).
    g++ -fPIC -c -O3 -DUNIX -m64 -DBSF4REXX_64_BIT -DUSE_OREXX \
        -I"$SRC" -I"$OOREXX_INC" \
        -I"$JAVA_HOME/include" -I"$JAVA_HOME/include/linux" \
        -o "$OUT/obj/BSF4ooRexx850-64-amd64.o" "$SRC/BSF4ooRexx.cc" \
        2> "$W" || { cat "$W"; exit 1; }
    # RPATH as in the Makefile ($ORIGIN first; RPATH, not RUNPATH).
    g++ -shared -rdynamic \
        -Wl,--disable-new-dtags,-soname,libBSF4ooRexx850.so \
        -Wl,-rpath,'$ORIGIN':'$ORIGIN/../lib':/usr/local/lib64:/usr/lib64:/usr/local/lib:/usr/lib:/opt/ooRexx/lib \
        -o "$OUT/lib/$BSFLIB" "$OUT/obj/BSF4ooRexx850-64-amd64.o" \
        -L"$OOREXX_LIB" -lrexx -lrexxapi -lpthread -lm ;;
  macos)
    # As source_cc/Makefile-all-macosx, for the machine's own architecture
    # (the Makefile builds x86_64 and arm64 and joins them with lipo), with
    # its rpaths, and this ooRexx's lib directory after them.
    local arch; arch="$(uname -m)"
    clang++ -c -fPIC -O3 -arch "$arch" -DUSE_OREXX -DUNIX -DBSF4REXX_64_BIT \
        -I"$SRC" -I"$OOREXX_INC" \
        -I"$JAVA_HOME/include" -I"$JAVA_HOME/include/darwin" \
        -o "$OUT/obj/BSF4ooRexx850-64-$arch.o" "$SRC/BSF4ooRexx.cc" \
        2> "$W" || { cat "$W"; exit 1; }
    clang++ -dynamiclib -shared -arch "$arch" -o "$OUT/lib/$BSFLIB" "$OUT/obj/BSF4ooRexx850-64-$arch.o" \
        -L"$OOREXX_LIB" -lrexx -lrexxapi \
        -Wl,-rpath,@loader_path -Wl,-rpath,@loader_path/../lib -Wl,-rpath,/usr/local/lib \
        -Wl,-rpath,/opt/ooRexx/lib -Wl,-rpath,/Library/Frameworks/ooRexx.framework/Libraries \
        -Wl,-rpath,"$OOREXX_LIB" -install_name "@rpath/$BSFLIB" ;;
  windows)
    # The release flags of source_cc/Makefile-64-windows (without /FAcs, the
    # assembly listing), and its BSF4ooRexx-64.def. cl links too: Git Bash
    # has a link command of its own.
    ( cd "$OUT/obj" &&
      cl -nologo -EHsc -O2 -Gr -Gs -MT -W3 -D_CRT_SECURE_NO_DEPRECATE -D_CRT_NONSTDC_NO_DEPRECATE \
         -DWINDOWS -DBSF4REXX_64_BIT \
         -I"$(nat "$SRC")" -I"$OOREXX_INC" -I"$JAVA_HOME/include" -I"$JAVA_HOME/include/win32" \
         -LD -Fe"$(nat "$OUT/lib/$BSFLIB")" "$(nat "$SRC/BSF4ooRexx.cc")" \
         -link -nologo -DEF:"$(nat "$SRC/BSF4ooRexx-64.def")" \
         -LIBPATH:"$OOREXX_LIB" rexx.lib rexxapi.lib user32.lib ) > "$W" 2>&1 \
      || { cat "$W"; exit 1; } ;;
  esac
  echo "   compiler warnings: $(grep -c -i 'warning' "$W" || true) (build/obj/compile-warnings.txt)"

  # The JNI headers in source_cc/ are committed; regenerate them from the
  # Java classes and report any difference (javac -h).
  if [ -d "$CLASSES" ]; then
    local H="$OUT/jni-headers"; rm -rf "$H"; mkdir -p "$H"
    ( cd "$DEV/source_java" && "${JAVAC[@]}" -cp "$(nat "$CLASSES")" -h "$(nat "$H")" -d "$(nat "$OUT/obj/h-classes")" \
       RexxAndJava.java RexxCleanupRef.java 2>/dev/null ) || true
    for h in "$H"/*.h; do
      if diff -q <(tr -d '\r' < "$SRC/$(basename "$h")") <(tr -d '\r' < "$h") >/dev/null 2>&1; then
        echo "   $(basename "$h"): same as committed"
      else
        echo "   $(basename "$h"): DIFFERS from committed (see build/jni-headers/)"
      fi
    done
  fi
}

# ---------------------------------------------------------------- dist
build_dist() {
  log "runnable layout -> $OUT/dist"
  local D="$OUT/dist"
  rm -rf "$D"; mkdir -p "$D"
  cp "$DEV"/bin/*.CLS "$DEV"/bin/*.cls "$DEV"/bin/*.rex "$DEV"/bin/*.rxo "$DEV"/bin/*.RXO "$D/" 2>/dev/null || true
  cp "$JAR" "$D/"
  cp "$OUT/lib/$BSFLIB" "$D/"
  # env.sh: PATH finds rexx and BSF.CLS; the loader's variable finds the JNI
  # library and librexx; JAVA_HOME is where the library looks for the JVM
  # (Rexx-first); BSF_LIBPATH is java.library.path for Java-first; CLASSPATH
  # is the jar. On Windows, JAVA_HOME and CLASSPATH are read by Windows
  # programs, so they are in Windows' form.
  {
    echo "# source this file: . build/dist/env.sh"
    echo "export JAVA_HOME=\"$JAVA_HOME\""
    echo "export BSF4OOREXX_DIST=\"$D\""
    echo "export OOREXX_HOME=\"$OOREXX_HOME\""
    if [ "$OS" = windows ]; then
      echo "export PATH=\"$D:$(cygpath -u "$OOREXX_BIN"):\$PATH\""
    else
      echo "export PATH=\"$D:$OOREXX_BIN:\$PATH\""
      echo "export $LIBVAR=\"$D:$OOREXX_LIB:$JAVA_HOME/lib/server:$JAVA_HOME/lib\${$LIBVAR:+:\$$LIBVAR}\""
    fi
    echo "export BSF_LIBPATH=\"$(natlist "$D" "$OOREXX_LIB")\""
    echo "export CLASSPATH=\"$(nat "$D/$(basename "$JAR")")\${CLASSPATH:+$PSEP\$CLASSPATH}\""
  } > "$D/env.sh"
  cat > "$D/rexxj.sh" <<'EOS'
#!/bin/sh
# Java-first start: java runs org.rexxla.bsf.RexxDispatcher, which starts Rexx.
. "$(dirname "$0")/env.sh"
exec "$JAVA_HOME/bin/java" --enable-native-access=ALL-UNNAMED \
     -Djava.library.path="$BSF_LIBPATH" -cp "$CLASSPATH" org.rexxla.bsf.RexxDispatcher "$@"
EOS
  chmod +x "$D/rexxj.sh"
  echo "   . $D/env.sh ; rexx yourProgram.rex   (Rexx-first)"
  echo "   $D/rexxj.sh yourProgram.rex          (Java-first)"
}

smoke() {
  log "smoke test"
  # shellcheck disable=SC1091
  . "$OUT/dist/env.sh"
  local t="$OUT/smoke.rex"
  cat > "$t" <<'EOS'
s = .bsf~new("java.lang.String", "Hello from Java")
say s~toUpperCase
say "java.version:" .bsf4rexx~system.class~getProperty("java.version")
say "BSF4ooRexx:" .bsf4rexx~version
::requires "BSF.CLS"
EOS
  echo "   Rexx-first (rexx loads the JNI library, which loads the JVM):"
  ( cd "$OUT/dist" && rexx "$(nat "$t")" )
  echo "   Java-first (java runs org.rexxla.bsf.RexxDispatcher):"
  "$OUT/dist/rexxj.sh" "$(nat "$t")" 2>&1 | grep -v '^Picked up JAVA_TOOL_OPTIONS'
  if [ "$OS" = windows ]; then taskkill /F /IM rxapi.exe > /dev/null 2>&1 || true; fi
}

case "${1:-all}" in
  all)    build_java; build_native; build_dist; smoke ;;
  java)   build_java ;;
  native) build_native ;;
  dist)   build_dist ;;
  smoke)  smoke ;;
  clean)  rm -rf "$OUT" ;;
  *) echo "usage: $0 [all|java|native|dist|smoke|clean]"; exit 2 ;;
esac
