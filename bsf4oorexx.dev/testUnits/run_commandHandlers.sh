#! /bin/sh
# run the commandHandlers-testGroups: Rexx conditions raised by command handlers
# implemented in Java
#
# before running this script:
#   - the ooRexx test framework (ooTest) must be on PATH
#   - "." setEnv4bsf4rexx.sh must have been run, it adds "bsf4rexx" to CLASSPATH
#   - the Java classes must have been compiled in bsf4rexx/commandHandlers with:
#         javac -source 8 -target 8 *.java
#
# CommandHandlerConditions.testGroup needs ooRexx r13282 or later, with older versions
# two of its tests fail because of ooRexx bug #2119

echo running \'bsf4rexx/commandHandlers\' tests - rexx testOORexx -R `pwd`/bsf4rexx/commandHandlers -s ...
rexx testOORexx -R `pwd`/bsf4rexx/commandHandlers -s
