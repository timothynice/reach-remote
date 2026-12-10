#!/bin/bash
# Typecheck a real external consumer through ReachKit's public module boundary.
set -euo pipefail
cd "$(dirname "$0")/.."
api_build=$(mktemp -d /tmp/reach-public-api.XXXXXX)
trap 'rm -rf "$api_build"' EXIT
swift build --scratch-path "$api_build" > "$api_build/build.log" 2>&1 || { cat "$api_build/build.log"; exit 1; }
api_bin=$(swift build --scratch-path "$api_build" --show-bin-path)
swiftc -swift-version 5 -warnings-as-errors -typecheck -I "$api_bin/Modules" -I "$api_bin" Tests/ServiceAPITests/Consumer.swift
echo 'PASS: External ReachKit consumer compiles using public connection and transfer APIs'
