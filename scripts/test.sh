#!/bin/zsh
# Command Line Tools ship swift-testing outside the default search paths.
set -euo pipefail
cd "$(dirname "$0")/.."
DEV=/Library/Developer/CommandLineTools/Library/Developer
exec swift test \
  -Xswiftc -F$DEV/Frameworks -Xlinker -F$DEV/Frameworks \
  -Xlinker -rpath -Xlinker $DEV/Frameworks -Xlinker -rpath -Xlinker $DEV/usr/lib "$@"
