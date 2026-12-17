#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
build=$(mktemp -d "${TMPDIR:-/tmp}/stillworld-test.XXXXXX")
trap 'rm -rf "$build"' EXIT
cp main-test.swift.txt "$build/main.swift"
swiftc -O World.swift "$build/main.swift" -o "$build/test"
"$build/test"
cp music-test.swift.txt "$build/main.swift"
swiftc -O Music.swift "$build/main.swift" -o "$build/music-test"
"$build/music-test"

cp scene-test.swift.txt "$build/main.swift"
swiftc -O World.swift Scenes.swift "$build/main.swift" -o "$build/scene-test"
"$build/scene-test" "$@"

cp focus-test.swift.txt "$build/main.swift"
swiftc -O Focus.swift "$build/main.swift" -o "$build/focus-test"
"$build/focus-test"
