#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
clang++ -O3 -std=c++17 -c RiffLoop/LoopEngine/RiffKernel.cpp -o "$work/kernel.o"
swiftc -O -module-cache-path "${SWIFT_MODULE_CACHE:-${TMPDIR:-/tmp}/riffstorecache}" -I RiffLoop/LoopEngine/include \
  RiffLoop/Models/Project.swift RiffLoop/LoopEngine/LoopRenderer.swift RiffLoop/Analysis/*.swift \
  RiffLoop/DSP/*.swift RiffLoop/Storage/*.swift RiffLoop/Export/*.swift \
  Tests/Storage/main.swift "$work/kernel.o" -lc++ -o "$work/tests"
"$work/tests"
