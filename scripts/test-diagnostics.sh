#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
diagnostic_build_dir=$(mktemp -d /tmp/reach-diagnostics.XXXXXX)
trap 'rm -rf "$diagnostic_build_dir"' EXIT
swiftc -swift-version 5 -parse-as-library -strict-concurrency=complete -warnings-as-errors \
  Shared/ReachDiagnostics.swift Tests/DiagnosticsTests/main.swift -o "$diagnostic_build_dir/diagnostic-tests"
"$diagnostic_build_dir/diagnostic-tests"
