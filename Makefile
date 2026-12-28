CXX ?= c++
CXXFLAGS ?= -O3 -Wall -Wextra -Wpedantic -std=c++17
PYTHON ?= python3
export OPENBLAS_NUM_THREADS := 1
export OMP_NUM_THREADS := 1

.build/tracker.so: tracking/tracker.cpp tracking/tracker.h
	mkdir -p .build
	$(CXX) $(CXXFLAGS) -shared -fPIC tracking/tracker.cpp -o $@

.PHONY: test smoke batch final demo
test: .build/tracker.so
	$(PYTHON) -m unittest discover -s tests -v
	$(PYTHON) -m unittest discover -s sandbox -p 'test*.py' -v
smoke batch final: .build/tracker.so
	$(PYTHON) -m evaluation.run $@
demo: .build/tracker.so
	$(PYTHON) -m evaluation.run demo

SWIFTC ?= swiftc
CXX_LIB = $(if $(filter Darwin,$(shell uname -s)),-lc++,-lstdc++)
BRIDGE = ios/GolfTraining/Bridge.h
SWIFT_FILES = ios/GolfTraining/Timeline.swift ios/GolfTraining/Tracker.swift tests/main.swift

.build/replay: $(SWIFT_FILES) $(BRIDGE) tracking/tracker.cpp tracking/tracker.h
	mkdir -p .build
	$(CXX) $(CXXFLAGS) -c tracking/tracker.cpp -o .build/core.o
	$(SWIFTC) -O -import-objc-header $(BRIDGE) $(SWIFT_FILES) .build/core.o $(CXX_LIB) -o $@

.PHONY: parity
PARITY_DIR ?= runs/final-40000
parity: .build/replay
	$(PYTHON) tests/parity.py $(PARITY_DIR)

.PHONY: check-swift check-apple
check-swift:
	mkdir -p .build
	$(SWIFTC) ios/GolfTraining/Timeline.swift ios/GolfTraining/Storage.swift ios/GolfTraining/ListeningOptions.swift ios/GolfTraining/Localization.swift ios/Tests/main.swift -o .build/check-timeline
	.build/check-timeline

check-apple: .build/replay
	$(SWIFTC) -parse-as-library -import-objc-header $(BRIDGE) ios/GolfTraining/Timeline.swift ios/GolfTraining/Storage.swift ios/GolfTraining/Tracker.swift ios/GolfTraining/Library.swift ios/Tests/AppleReplay/Check.swift .build/core.o $(CXX_LIB) -o .build/apple-replay
	.build/apple-replay
