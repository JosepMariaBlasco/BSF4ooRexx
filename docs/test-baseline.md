# BSF4ooRexx 850: test baseline

*20/10/2026; since 15/11/2026 on SVN `branches/850` r1131, which adds the
11 JDOR groups (r1128). Build: `main` (SVN `branches/850` r1125, r1131 since
15/11/2026, r1133 since 6/12/2026 with the same numbers) with
[`scripts/build.sh`](../scripts/build.sh); ooRexx 5.3.0 r13278; OpenJDK
21.0.12.1 (classes compiled with `javac --release 8`); Ubuntu 24.04 x86_64.
Rechecked with the same results, with and without `--legacy-lib-name`, on
ooRexx r13282 (21/10/2026) and r13286 (23/10/2026), the test framework at
the same revision each time, and on ooRexx r13289 (25/10/2026) with the
test framework at test/trunk r13291 (the family's pin: r13290 and r13291
change no code, and SourceForge builds neither), and on ooRexx r13297
(25/10/2026, `StackCommandEnvironment`) with test/trunk r13299, and on
ooRexx r13324 (28/10/2026: #2126, #2123, #2128, #2116) with test/trunk
r13325, and on ooRexx r13329 (29/10/2026: #2129, RFE #883) with test/trunk
r13331, and on ooRexx r13344 (31/10/2026: #2130, #2131, #2132, #2108,
#2124, #2104) with test/trunk r13344, and on ooRexx r13346 (1/11/2026:
#2124's regression fixed) with test/trunk r13347, and on ooRexx r13358
(3/11/2026: #2107, #2133, #2109, #2115, #2135) with test/trunk r13359, and
on ooRexx r13379 (5/11/2026: #2075, #2134, #2136, #2084, #2018, #1317,
#2137, #2138, #2009, #2011, #2014, #1890) with test/trunk r13380, and on
ooRexx r13514 (15/11/2026: CATCH clauses, RFE #31, and about forty fixes)
with test/trunk r13515, and on ooRexx r13532 (17/11/2026: FINALLY, RFE #31;
BEEP, DIRECTORY and FILESPEC built in, RFE #890) with test/trunk r13533,
and on ooRexx r13704 (29/11/2026: THROW, RFE #31; the Rexx Parser in
ooRexx, RFE #878; RFE #892; fixes up to #2194) with test/trunk r13682,
and on ooRexx r13807 (4/12/2026: bug #2203, ooRexx's own errors no longer
use the user-defined .900 subcodes; ooSockets in ooRexx, RFE #889; fixes
up to #2202) with test/trunk r13810.
Since 6/12/2026 no revision of ooRexx is pinned: the CI and the sessions
build ooRexx's trunk from SVN, the newest revision each time, and take the
test framework from the newest test/trunk. That day: main/trunk r13837,
test/trunk r13838, the same numbers.
Runner: [`scripts/run-tests.sh`](../scripts/run-tests.sh).*

## Summary

The 78 test groups of `bsf4oorexx.dev/testUnits/bsf4rexx/` (ooRexxUnit; 67
until SVN r1128 added `jdor/`), run one by one:

| Pass | Groups ok | Tests | Failures | Errors | Did not run |
|---|---:|---:|---:|---:|---|
| Virtual display (Xvfb) | 76 / 78 | 1237 | 0 | 0 | 2 (see below) |
| No display at all (`DISPLAY` unset) | 76 / 78 | 1237 | 0 | 0 | the same 2 |
| Virtual display, library also offered under its pre-850 name | **78 / 78** | **1258** | 0 | 0 | none |
| The same on **Java 8** (OpenJDK 1.8.0_504), UTF-8 locale (`LANG=C.UTF-8`) | **78 / 78** | 1258 | 0 | 0 | none (measured 15/11/2026 by the CI, OpenJDK 1.8.0_512, run 43728543986; 67 / 67 and 1013 before `jdor/`) |
| The same on Java 8, POSIX locale (no `LANG`) | 63 / 67 | 1013 | 0 | 16 | none (measured before `jdor/`) |

278,827 assertions in the third pass (273,246 before `jdor/`). No group needs a display, and none
needs Windows: every group that runs passes on Linux with no display.
The jar and the test helpers are compiled with `javac --release 8`, and the
whole suite also passes on a Java 8 runtime.

**`rgf_multithreading/80` can fail now and then on Java 8.** SVN r1130
raised its default load from 714 threads to 2,761 (`nrJavaThreads=46`,
`nrRexxThreads=58`; the comment says it was tested on Java 25, "which allows
more threads than Java 8"). On 15/11/2026 it failed once (1 test, 1
failure) in four Java 8 jobs of the CI (run 43729115525, `additions`;
passed on rerun) and passed 48 times out of 48 here on OpenJDK 8 with
`--display none`. A red CI on that group alone is that; rerun the job.

**The locale matters on Java 8, not on Java 21.** With no `LANG` (POSIX
locale), Java 8's default charset is ASCII, and four groups that send a
`char` `'ß'` through a Rexx proxy and back get it back changed (4 errors
each): `rgf/C_interfaceClasses/01_rexx_testInterface`,
`rgf/D_abstractClasses/01_rexx_testAbstract`,
`rgf/E_extendNormalClasses/01_rexx_testExtendNormal`,
`rgf/F_testClassNames/01_rexx_ClassNameMusings` (the check is in, e.g.,
`rgf/C_interfaceClasses/Test_ITest.java` line 127). With `LANG=C.UTF-8`
they pass. Java 18 and later default to UTF-8 whatever the locale (JEP
400), which is why the Java 21 passes, also run with no `LANG`, are clean.
The cause: strings crossing between Rexx and Java are mostly converted
with the JVM's default charset (`String(byte[])`, `getBytes()`), so under
ASCII a `'ß'` does not survive; only a string that a Rexx method returns to
a Java caller goes through `NewStringUTF` (`BSF4ooRexx.cc` line 2984),
whatever that charset is.

## What it takes to run them

- **The test framework.** `testUnits/ooRexxUnit/` is an old copy of the
  ooRexx test framework (ooTest 4.0.0; files dated 2007 to 2015). Several groups call assertions
  it does not have (for example `assertSameList` in
  `java6/plain/Do_over.testGroup` and `java8/plain/Do_over.testGroup`:
  SYNTAX 97.1, 6 errors each with that framework), and `setEnv4bsf4rexx.sh` says that the
  bundled copy was dropped from the path in 2017. The runner therefore uses
  the current framework from ooRexx's SVN (`test/trunk`: `testOORexx.rex`,
  `worker.rex`, `ooTest.frm`, `framework/*.cls`) at the same revision as
  the interpreter; from 25/10/2026 to 4/12/2026 the family pinned it apart;
  since 6/12/2026 it is the newest revision of test/trunk, like the
  interpreter (`OOTEST_REV` to choose one). The pins were:
  test/trunk r13810 with the interpreter at r13807 (r13682 with r13704,
  r13533 with r13532,
  r13515 with r13514,
  r13380 with r13379,
  r13359 with r13358,
  r13347 with r13346,
  r13344 with r13344,
  r13331 with r13329,
  r13325 with r13324,
  r13299 with r13297,
  and r13291 with r13289, before; 13286 from 23/10/2026; 13282 from 21/10/2026; 13278 before); `--framework bundled` uses the old copy.
- **The Java helper classes** of the tests (`rgf.*`, `java6.plain`,
  `java8.plain`, `java8.defaultMethods`, `rgf_multithreading`; `UseTest2` in
  the unnamed package) are compiled in place in a copy of the tree, as
  their `compile*.cmd` do. `java9/` has no test groups and is not compiled.
- **The pre-850 library name.** Two groups,
  `lex/procedural/Bean.testGroup` (line 50) and
  `lex/procedural/201811_strictArg.testGroup`, load the native functions
  the classic way, `call rxFuncAdd "BsfLoadFuncs", "BSF4ooRexx",
  "BsfLoadFuncs"`: the library's name before 850 (now
  `BSF4ooRexx850`). Without a library by that name their `setUp` fails
  (`Error 43.1:  Could not find routine "BSFLOADFUNCS".`) and the framework
  then waits until the time limit (180 s) instead of reporting an error.
  With a symbolic link `libBSF4ooRexx.so` → `libBSF4ooRexx850.so`
  (`--legacy-lib-name`) both pass (7 and 14 tests). The other 65 groups use
  `::requires BSF.CLS` or the library's 850 name.
- The published `BSF4ooRexx_testUnits.zip` (SourceForge, `GA/`) has the
  same 67 groups (no `jdor/`); it also carries a few scratch scripts that are not in SVN.

## Per group

| Group | Tests | Assertions | Virtual display | No display | Legacy lib name |
|---|---:|---:|---|---|---|
| `java6/plain/Do_over.testGroup` | 6 | 150 | ok | ok | ok |
| `java6/plain/FieldTestUnit.testGroup` | 13 | 575 | ok | ok | ok |
| `java6/plain/InvokeTestUnit.testGroup` | 6 | 540 | ok | ok | ok |
| `java8/defaultMethods/defaultMethods.testGroup` | 13 | 25 | ok | ok | ok |
| `java8/plain/Do_over.testGroup` | 6 | 150 | ok | ok | ok |
| `java8/plain/FieldTestUnit.testGroup` | 13 | 575 | ok | ok | ok |
| `java8/plain/InvokeTestUnit.testGroup` | 7 | 750 | ok | ok | ok |
| `jdor/01_basics.testGroup` | 30 | 71 | ok | ok | ok |
| `jdor/02_color_paint.testGroup` | 27 | 47 | ok | ok | ok |
| `jdor/03_stroke_font_render.testGroup` | 26 | 346 | ok | ok | ok |
| `jdor/04_draw_fill.testGroup` | 19 | 59 | ok | ok | ok |
| `jdor/05_transform.testGroup` | 18 | 126 | ok | ok | ok |
| `jdor/06_stacks_images_clip.testGroup` | 17 | 42 | ok | ok | ok |
| `jdor/07_shapes_area.testGroup` | 44 | 452 | ok | ok | ok |
| `jdor/08_path2d.testGroup` | 33 | 292 | ok | ok | ok |
| `jdor/09_redirection.testGroup` | 8 | 25 | ok | ok | ok |
| `jdor/10_findings.testGroup` | 14 | 33 | ok | ok | ok |
| `jdor/11_findings_new.testGroup` | 9 | 40 | ok | ok | ok |
| `lex/oo/Array.testGroup` | 174 | 174 | ok | ok | ok |
| `lex/oo/Bean.testGroup` | 15 | 17 | ok | ok | ok |
| `lex/oo/FieldValue.testGroup` | 20 | 20 | ok | ok | ok |
| `lex/oo/eventText.testGroup` | 15 | 15 | ok | ok | ok |
| `lex/oo/getConstant.testGroup` | 4 | 4 | ok | ok | ok |
| `lex/oo/getStaticValue.testGroup` | 8 | 8 | ok | ok | ok |
| `lex/oo/invoke.testGroup` | 19 | 19 | ok | ok | ok |
| `lex/oo/objects/Boolean.testGroup` | 13 | 12 | ok | ok | ok |
| `lex/oo/objects/Integer.testGroup` | 11 | 8 | ok | ok | ok |
| `lex/oo/objects/String.testGroup` | 6 | 6 | ok | ok | ok |
| `lex/oo/setRexxNullString.testGroup` | 3 | 3 | ok | ok | ok |
| `lex/oo/sleep.testGroup` | 6 | 6 | ok | ok | ok |
| `lex/oo/version.testGroup` | 17 | 17 | ok | ok | ok |
| `lex/procedural/201811_strictArg.testGroup` | 7 | 67 | timeout | timeout | ok |
| `lex/procedural/Array.testGroup` | 317 | 322 | ok | ok | ok |
| `lex/procedural/BSFVersion.testGroup` | 2 | 2 | ok | ok | ok |
| `lex/procedural/Bean.testGroup` | 14 | 66 | timeout | timeout | ok |
| `lex/procedural/BsfInvokedBy.testGroup` | 2 | 2 | ok | ok | ok |
| `lex/procedural/EventListener.testGroup` | 3 | 3 | ok | ok | ok |
| `lex/procedural/FieldValue.testGroup` | 20 | 20 | ok | ok | ok |
| `lex/procedural/bsfPrefixReturnValue.testGroup` | 31 | 31 | ok | ok | ok |
| `lex/procedural/eventText.testGroup` | 12 | 12 | ok | ok | ok |
| `lex/procedural/functions.testGroup` | 4 | 4 | ok | ok | ok |
| `lex/procedural/getBSFManager.testGroup` | 2 | 2 | ok | ok | ok |
| `lex/procedural/getStaticValue.testGroup` | 8 | 8 | ok | ok | ok |
| `lex/procedural/invoke.testGroup` | 11 | 11 | ok | ok | ok |
| `lex/procedural/setRexxNullString.testGroup` | 3 | 3 | ok | ok | ok |
| `lex/procedural/sleep.testGroup` | 7 | 7 | ok | ok | ok |
| `lex/procedural/version.testGroup` | 17 | 17 | ok | ok | ok |
| `rgf/A_BsfRexxProxy/01_rexx_testBsfProxyObject.testGroup` | 6 | 13 | ok | ok | ok |
| `rgf/B_callback/01_rexx_testCallback.testGroup` | 6 | 6 | ok | ok | ok |
| `rgf/C_interfaceClasses/01_rexx_testInterface.testGroup` | 4 | 136 | ok | ok | ok |
| `rgf/C_interfaceClasses/02_rexx_testInterfaceCallback.testGroup` | 6 | 6 | ok | ok | ok |
| `rgf/D_abstractClasses/01_rexx_testAbstract.testGroup` | 5 | 139 | ok | ok | ok |
| `rgf/D_abstractClasses/02_rexx_testAbstractCallback.testGroup` | 6 | 6 | ok | ok | ok |
| `rgf/D_abstractClasses/03_rexx_testAbstractCallback.testGroup` | 12 | 89 | ok | ok | ok |
| `rgf/E_extendNormalClasses/01_rexx_testExtendNormal.testGroup` | 5 | 143 | ok | ok | ok |
| `rgf/E_extendNormalClasses/02_rexx_testExtendNormalCallback.testGroup` | 6 | 12 | ok | ok | ok |
| `rgf/E_extendNormalClasses/03_rexx_testExtendNormalCallback.testGroup` | 13 | 121 | ok | ok | ok |
| `rgf/F_testClassNames/01_rexx_ClassNameMusings.testGroup` | 5 | 143 | ok | ok | ok |
| `rgf/G_misc/01_rexx_testBsfRawBytes.testGroup` | 8 | 1799 | ok | ok | ok |
| `rgf/G_misc/02_rexx_test_bsf_isA.testGroup` | 4 | 12 | ok | ok | ok |
| `rgf/G_misc/03_rexx_testInvokeJSO.testGroup` | 7 | 122 | ok | ok | ok |
| `rgf/G_misc/04_rexx_BsfContextVariables.testGroup` | 1 | 28 | ok | ok | ok |
| `rgf/G_misc/05_rexx_BSF_Input_Output_Stream.testGroup` | 4 | 172 | ok | ok | ok |
| `rgf/G_misc/06_rexx_BSF_Redirect_To.testGroup` | 1 | 70 | ok | ok | ok |
| `rgf/G_misc/07_rexx_JSR_223.testGroup` | 3 | 106 | ok | ok | ok |
| `rgf/G_misc/08_do_over.testGroup` | 4 | 9 | ok | ok | ok |
| `rgf/G_misc/09_bsf_compile.testGroup` | 4 | 17 | ok | ok | ok |
| `rgf/G_misc/10_box_boxStrictArg.testGroup` | 10 | 137 | ok | ok | ok |
| `rgf/G_misc/11_box_boxStrictArg_with_Java_class.testGroup` | 21 | 196 | ok | ok | ok |
| `rgf/G_misc/12_declareBean.testGroup` | 1 | 11 | ok | ok | ok |
| `rgf/G_misc/15_rexx_NestedClasses.testGroup` | 17 | 19 | ok | ok | ok |
| `rgf/H_850/01_sendMailScoped.testGroup` | 11 | 47 | ok | ok | ok |
| `rgf/H_850/05_redirectingHandler.testGroup` | 1 | 132241 | ok | ok | ok |
| `rgf/H_850/06_redirectingHandler_preconfigured.testGroup` | 1 | 132238 | ok | ok | ok |
| `rgf_multithreading/01_test_MultiThreading_Rexx.testGroup` | 3 | 66 | ok | ok | ok |
| `rgf_multithreading/80_test_MultiThreading_via_Java_threads.testGroup` | 1 | 1381 | ok | ok | ok |
| `rgf_multithreading/81_test_MultiThreading_via_Java_threads.testGroup` | 1 | 61 | ok | ok | ok |
| `rgf_multithreading/90_test_MultiThreading_via_Java_threads.testGroup` | 1 | 49 | ok | ok | ok |

"Tests" and "Assertions" are from the last pass. The full logs are not
kept in the repository; `scripts/run-tests.sh` writes them to
`build/tests/<display>-<framework>/logs/`.

## To reproduce

The CI (`.github/workflows/ci.yml`) runs the build and the third pass on
every push: on Linux and Windows, on Java 21 and on Java 8 (on Linux with
`LANG=C.UTF-8`); on macOS, on Java 21 (see *Windows and macOS* below). Locally:

```sh
scripts/setup-oorexx.sh                            # ooRexx's trunk, built from SVN, in /usr/local
scripts/build.sh                                   # needs ooRexx 5.x and a JDK
scripts/run-tests.sh                               # Xvfb if available
scripts/run-tests.sh --display none
scripts/run-tests.sh --legacy-lib-name
LANG=C.UTF-8 TEST_JAVA_HOME=/usr/lib/jvm/java-8-openjdk-amd64 scripts/run-tests.sh --legacy-lib-name
```

On Java 8 the runner puts `jre/lib/amd64/server` on `LD_LIBRARY_PATH`:
the library's own lookup through `JAVA_HOME` tries `lib/server` and
`jre/lib/server` (`BSF4ooRexx.cc`, around line 5635), which is where
Java 9 and later keep `libjvm.so`, not Java 8 on Linux; without it,
Rexx-first start fails with *Java dynamic link/shared library
"/opt/BSF4ooRexx/libjvm.so" not found*.

## Windows and macOS

*14/12/2026, ooRexx main/trunk r14049 and test/trunk r14049, SVN
`branches/850` r1135, Temurin 21.0.13; CI run 49271683334.* The same
scripts, which source [`scripts/platform.sh`](../scripts/platform.sh) for
what differs between the systems. ooRexx is built from an export that a
Linux job makes (the Windows runners have no `svn`), so that the three
systems build the same revision.

| | Groups | Tests | Failures, errors |
|---|---|---:|---:|
| Linux (`ubuntu-24.04`), Java 21 and 8 | 78 ok | 1258 | 0 |
| macOS (`macos-latest`, arm64), Java 21 | 78 ok | 1258 | 0 |
| Windows (`windows-latest`, MSVC 19.52), Java 21 | 76 ok, 2 skipped | 1237 | 0 |

- **Windows: the two groups that load the library by its pre-850 name**
  (`lex/procedural/201811_strictArg`, `lex/procedural/Bean`, see
  *--legacy-lib-name* above) are skipped (`TEST_SKIP`). On Linux and macOS
  the old name is a symbolic link, and the loader finds the library it has
  already loaded. On Windows a copy under another name is a second module
  with its own state: the groups fail with *No JVM available for this Rexx
  interpreter instance* (run 49267981387).
- **The `sleep` tests can fail on a loaded runner.** They expect a pause to
  take what it says, give or take 0.1 seconds. They pass when run again: a
  timing test, not a defect. Seen so far:
  - `lex/procedural/sleep` `TEST_2` (1 second) on macOS, 14/12/2026 (run
    49270586638);
  - `lex/procedural/sleep` `TEST_1` (0.5 seconds) on macOS, 14/12/2026
    (first attempt of run 49311114325);
  - `lex/oo/sleep` `TEST_1` (0.5 seconds) on Windows, twice on 21/12/2026
    (first attempts of runs 50851959963 and 50851967022).
- **macOS runners**: now and then GitHub finds no `macos-latest` runner in
  about 15 minutes and cancels the job before its first step ("capacity
  constraints"), which turns the whole run red. Run the job again. Seen on
  14/12/2026 (runs 49263715670 and 49314447024), 18/12/2026 (50269828690)
  and 22/12/2026 (51002172642 and 51003254531).

**Since SVN r1140 (21/12/2026)** the suite has two more groups, in
`commandHandlers/`: 80 groups and 1269 tests on Linux (Java 21 and 8) and
macOS; on Windows 78 groups and 1248 tests, and the same 2 skipped. No
failures, no errors (run 51000315575, ooRexx main/trunk r14244, test/trunk
r14245). The tables above are from before.

**Windows on Java 8**, since 22/12/2026: 78 groups and 1248 tests, no
failures, no errors, the same 2 groups skipped, exactly as on Java 21 (run
51021893695, Temurin 1.8.0_514). The library finds the JVM through
`JAVA_HOME`, in `jre\bin\server`, with nothing else to set.
`scripts/run-tests.sh` now asks Rexx which JVM it has loaded and stops if it
is not the one the tests are meant for.

On a machine of your own:

```sh
# macOS (needs GNU timeout and svn: brew install coreutils subversion)
scripts/setup-oorexx.sh "$HOME/oorexx" && export PATH="$HOME/oorexx/bin:$PATH"
scripts/build.sh && scripts/run-tests.sh --legacy-lib-name

# Windows: Git Bash started from a "x64 Native Tools Command Prompt", with
# CMake and Ninja (Visual Studio has both), and an export of main/trunk
OOREXX_SRC=/c/src/oorexx-trunk OOREXX_REV=NNNNN scripts/setup-oorexx.sh /c/oorexx
PATH="/c/oorexx:$PATH" scripts/build.sh
TEST_SKIP='lex/procedural/(201811_strictArg|Bean)\.testGroup' scripts/run-tests.sh
```
