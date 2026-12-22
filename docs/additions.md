# Additions

This branch, `additions`, collects what is added to BSF4ooRexx on top of
`main` without changing the existing code: new tests, probes and notes.
Changes to existing code live on their own branches (for instance
`workaround-2122`). Each entry says what was added, why, and how it was
checked.

On 21/12/2026 the directory of the two command-handler groups (and the Java
package of their helper) was renamed from `additions` to `commandHandlers`,
a name that makes sense outside this branch.

**Since SVN r1140 (21/12/2026) the three test additions below are in
BSF4ooRexx itself**, identical to the ones here: the author applied the
patch with them. What stays only in this branch is what runs
`ConcurrencyTest` in the CI (`scripts/run-concurrency-test.sh` and its step
in `ci.yml`) and this file.

## Test group `CommandHandlerConditions` (21/10/2026)

`bsf4oorexx.dev/testUnits/bsf4rexx/commandHandlers/`: a Java command handler
(`commandHandlers.ConditionRaisingCommandHandler`, registered with
`BsfCommandHandler("ADD", ...)`) raises `USER MINE`, `NOTREADY` or
`ERROR` with `raiseCondition()`; the group checks that each reaches the
Rexx program as itself, trapped by `SIGNAL ON`, by `CALL ON`, or not
trapped, with and without `::OPTIONS ERROR SYNTAX` (helpers
`commandsPlain.rex` and `commandsErrorSyntax.rex`, identical but for the
option). With the option, only an untrapped `ERROR` becomes SYNTAX 98.970.

Why: ooRexx #2119. Up to r13281, with `::OPTIONS ERROR SYNTAX` any
condition a command handler raised became SYNTAX 98.970 unless a
`SIGNAL ON` trap caught it at once. Measured: on ooRexx r13278 the group
has 2 failures (`test_errorSyntax_callOn`, `test_errorSyntax_untrapped`:
`SYNTAX 98.970` instead of the condition); on r13282, 7 tests, 0
failures. The full suite on r13282 with `--legacy-lib-name`: 68/68
groups, 1,020 tests, 0 failures.

## Test group `HaltThroughCommandHandler` (21/10/2026)

`bsf4oorexx.dev/testUnits/bsf4rexx/commandHandlers/HaltThroughCommandHandler.testGroup`
documents what happens today when the Rexx code of a command handler is
halted. The handler is written in Rexx, wrapped with
`BsfCreateRexxProxy(..., "org.rexxla.bsf.engines.rexx.AbstractDirectCommandHandler")`
(as in `samples/Java/handlers/commandHandlers/30_java_starter850`) and
registered with `BsfCommandHandler("ADD", ...)`; its `handleCommand` runs
`RAISE HALT`. The program that issued the command gets **SYNTAX 40.900**
(`rexx_command_handler_entry()`, error 6, a Java exception) whether it
traps HALT with `SIGNAL ON`, with `CALL ON`, or not at all; the message
carries the original "Error 4.1: Program interrupted with HALT condition".
This is BSF4ooRexx's design (any error inside a handler is 40.900); the
group records it, it does not propose to change it. Measured on ooRexx
r13282: 4 tests, 0 failures; full suite 69/69 groups, 1,024 tests.

## `ConcurrencyTest`: javax.script under concurrency (14/12/2026)

`bsf4oorexx.dev/testUnits/concurrency/ConcurrencyTest.java`, run by
`scripts/run-concurrency-test.sh` after `scripts/build.sh`, and by the CI
on Java 21 on Linux, Windows and macOS (step "Concurrency (javax.script)";
its output in the job's test logs, `build/concurrency/result.txt`). It
starts N JVMs one after another (`runs`, 20 by default here); in each,
`threads` threads (8) get one `RexxScriptEngine` each and, released by a
barrier at the same moment, compile and evaluate a script (`return 42` by
default; `op`, `script`, `rounds`, `reuse`, `warm` and the other options
are in the file's header). Every run needs a fresh JVM because what is
tested is the first load of `BSF.CLS` in a process, which every engine
created by javax.script does. It prints each run and a table of the
failures by kind, and ends with status 1 if any evaluation failed. Not
under `testUnits/bsf4rexx/`: it is not an ooRexxUnit group, and
`scripts/run-tests.sh` and `scripts/inventory.py` leave it alone.

Why: concurrent first loads of `BSF.CLS` depend on ooRexx (bugs #2228
and #2229, fixed in main/trunk r14030 and r14031) and on the lock that
SVN r1136 put around the first requires of `BSF.CLS` in
`RexxScriptEngine.updateRexxEngine()`; the test watches that path on the
three systems. Measured on Linux (2 cores, OpenJDK 21, main/trunk r14057,
SVN r1136): 20 runs, 0/160 evaluations failed, 10 s. A script that fails
on purpose (`-Dscript=` a file with `raise syntax 40.1`) makes it end
with status 1. Earlier measurements, with the jar before r1136 and
ooRexx r14029: failed evaluations in 19 of 100 runs.
