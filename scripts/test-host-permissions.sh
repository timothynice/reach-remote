#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
mkdir -p .build/tests
xcrun swiftc -swift-version 5 -strict-concurrency=complete -warnings-as-errors -parse-as-library \
  Mac/HostScreenPermission.swift Tests/HostPermissionTests/main.swift -o .build/tests/reach-host-permission-tests
.build/tests/reach-host-permission-tests
