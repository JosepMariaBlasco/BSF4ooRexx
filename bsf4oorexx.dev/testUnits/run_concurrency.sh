#! /bin/sh
# run concurrency/ConcurrencyTest: several javax.script Rexx engines that start at the
# same time, each on its own thread, in a number of new Java processes
#
# this is a Java program, not a testGroup, hence it does not use testOORexx and does not
# need the ooRexx test framework; compile it first in the directory "concurrency" with:
#     javac -source 8 -target 8 *.java
#
# options are passed on to Java, e.g.: ./run_concurrency.sh -Druns=20 -Dthreads=8
# (all options are explained at the top of concurrency/ConcurrencyTest.java); if Java does
# not find the BSF4ooRexx library, add: -Djava.library.path=directory_of_the_library
#
# exit code: 0 if nothing failed, 1 otherwise

echo running ConcurrencyTest from `pwd`/concurrency ...
java -cp "`pwd`/concurrency:$CLASSPATH" "$@" ConcurrencyTest
