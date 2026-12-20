#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
clang++ -O1 -g -std=c++17 -Wall -Wextra -Werror -fno-omit-frame-pointer \
    -fsanitize="${SANITIZER:-address,undefined}" -I RiffLoop/LoopEngine/include \
    RiffLoop/LoopEngine/RiffKernel.cpp Tests/Audio/Stress.cpp -o "$work/stress"
"$work/stress"
