#!/usr/bin/env bash
# Run at repository root with a Linux JDK, Swift, PyAV and numpy.
set -eu
make .build/replay
g++ -O3 -std=c++17 -I"$JAVA_HOME/include" -I"$JAVA_HOME/include/linux" -shared -fPIC \
    mobile/native/bridge.cpp tracking/tracker.cpp -o .build/libflight.so
java -m jdk.compiler/com.sun.tools.javac.Main -d .build tests/android/MainActivity.java
python3 tests/android/parity.py
