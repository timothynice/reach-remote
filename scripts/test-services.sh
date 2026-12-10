#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
TEST_BUILD_DIR=$(mktemp -d /tmp/reach-service-tests.XXXXXX)
trap 'rm -rf "$TEST_BUILD_DIR"' EXIT
swiftc -D REACH_TESTING -swift-version 5 -target "$(uname -m)-apple-macosx14.0" Shared/*.swift Mac/Stud0GenService.swift Tests/ServiceTests/*.swift -parse-as-library -o "$TEST_BUILD_DIR/services"
codesign --force --sign - "$TEST_BUILD_DIR/services"
"$TEST_BUILD_DIR/services" "$@"
