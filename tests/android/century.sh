#!/usr/bin/env bash
set -eu
mkdir -p .build/bench
g++ -O3 -std=c++17 -I"$JAVA_HOME/include" -I"$JAVA_HOME/include/linux" -shared -fPIC mobile/native/bridge.cpp tracking/tracker.cpp -o .build/bench/flight.so
java -m jdk.compiler/com.sun.tools.javac.Main -d .build/bench tests/android/{MainActivity,Century}.java
python3 tests/android/century.py "$@"
