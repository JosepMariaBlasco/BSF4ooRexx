@echo off
rem run concurrency\ConcurrencyTest: several javax.script Rexx engines that start at the
rem same time, each on its own thread, in a number of new Java processes
rem
rem this is a Java program, not a testGroup, hence it does not use testOORexx and does not
rem need the ooRexx test framework; compile it first with concurrency\compileJava.cmd
rem
rem options are passed on to Java, e.g.: run_concurrency.cmd -Druns=20 -Dthreads=8
rem (all options are explained at the top of concurrency\ConcurrencyTest.java)
rem
rem exit code: 0 if nothing failed, 1 otherwise

echo ConcurrencyTest from %cd%\concurrency ...
java -cp "%cd%\concurrency;%CLASSPATH%" %* ConcurrencyTest
