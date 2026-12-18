#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
rev=$(sed -n 's/^freefall_rev=//p' scripts/build.sh)
base=".build/freefall-$rev/app/.build"
if [[ -f "$base/out/Products/Release/FreefallClient.o" ]]; then
    ff="$base/out/Products/Release"
    libs=(-I "$ff" "$ff/FreefallCore.o" "$ff/FreefallClient.o")
elif [[ -d "$base/release/Modules" ]]; then
    ff="$base/release"
    libs=(-I "$ff/Modules" "$ff/FreefallCore.build/"*.o "$ff/FreefallClient.build/"*.o)
else
    echo 'Build Saryu first with ./scripts/build.sh.' >&2
    exit 1
fi
xcrun swiftc "${libs[@]}" -Xlinker -dead_strip Sources/OrbitProject.swift Sources/OrbitFreefall.swift tests/OrbitProjectTests.swift -o .build/checkProject
.build/checkProject
