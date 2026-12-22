@echo off
rem run the commandHandlers-testGroups: Rexx conditions raised by command handlers
rem implemented in Java
rem
rem before running this script:
rem   - the ooRexx test framework (ooTest) must be on PATH
rem   - setEnv4bsf4rexx.cmd must have been run, it adds "bsf4rexx" to CLASSPATH
rem   - the Java classes must have been compiled with bsf4rexx\commandHandlers\compileJava.cmd
rem
rem CommandHandlerConditions.testGroup needs ooRexx r13282 or later, with older versions
rem two of its tests fail because of ooRexx bug #2119

echo all tests from %cd%\bsf4rexx\commandHandlers ...
rexx testOORexx -R %cd%\bsf4rexx\commandHandlers -s
