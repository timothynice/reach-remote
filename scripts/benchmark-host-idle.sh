#!/bin/zsh
# Compare the working tree or a git revision using the same isolated UI workload.
set -euo pipefail
cd "${0:A:h:h}"
revision="${1:-working-tree}"
source_dir=$(mktemp -d "${TMPDIR:-/tmp}/reach-idle.XXXXXX")
trap 'rm -rf "$source_dir"' EXIT
python3 - "$revision" "$source_dir" <<'PY'
from pathlib import Path
import re
import subprocess
import sys
revision, destination = sys.argv[1:]
paths = list(Path('Mac').glob('*.swift')) + list(Path('Shared').glob('*.swift'))
for path in paths:
    if revision == 'working-tree':
        source = path.read_text()
    else:
        result = subprocess.run(['git', 'show', f'{revision}:{path}'], capture_output=True, text=True)
        if result.returncode:
            continue  # Files added by this change do not exist in the baseline.
        source = result.stdout
    if path.name == 'ReachHostApp.swift':
        source = source.replace('@main\nstruct ReachHostApp', 'struct ReachHostApp', 1)
    if path.name == 'ReachSecurity.swift':
        # The unsigned fixture must never request access to the owner's relay secret.
        source, count = re.subn(r'(static func load\(\) -> ReachRelayConfiguration\? \{).*?\n    \}',
                                r'\1 return nil\n    }', source, count=1, flags=re.S)
        assert count == 1, 'Could not isolate relay configuration for this revision'
    (Path(destination) / path.name).write_text(source)
PY
xcrun swiftc -Onone -whole-module-optimization -num-threads 1 -D DEBUG -swift-version 5 -parse-as-library \
  "$source_dir"/*.swift Tests/HostPerformanceTests/main.swift -o "$source_dir/reach-idle-benchmark"
"$source_dir/reach-idle-benchmark"
