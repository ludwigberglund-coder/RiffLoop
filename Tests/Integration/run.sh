#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
clang++ -O2 -std=c++17 -c RiffLoop/LoopEngine/RiffKernel.cpp -o "$work/kernel.o"
swiftc -parse-as-library -module-cache-path "${SWIFT_MODULE_CACHE:-${TMPDIR:-/tmp}/riffstudio}" -I RiffLoop/LoopEngine/include \
    RiffLoop/*/*.swift Tests/Integration/StudioTests.swift "$work/kernel.o" -lc++ -o "$work/integration"
"$work/integration"
