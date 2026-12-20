#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
clang++ -O3 -std=c++17 -Wall -Wextra -Werror -c RiffLoop/LoopEngine/RiffKernel.cpp -o "$work/kernel.o"
swiftc -O -module-cache-path "${TMPDIR:-/tmp}/riff-audio-cache" -I RiffLoop/LoopEngine/include \
    RiffLoop/Models/Project.swift RiffLoop/LoopEngine/LoopRenderer.swift \
    RiffLoop/Recording/AudioRoute.swift RiffLoop/AudioEngine/LoopAudio.swift \
    Tests/Audio/main.swift "$work/kernel.o" -lc++ -o "$work/audio-test"
"$work/audio-test" "$@"
