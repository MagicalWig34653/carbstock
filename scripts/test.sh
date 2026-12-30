#!/bin/sh
# Runs the core package tests and the app tests (own simulator, scripts/app-tests.sh).
# Usage: scripts/test.sh [core|app|changed]   (default: core and app)
#        changed: only the tests of what differs from origin/main, one look
set -eu
cd "$(dirname "$0")/.."
# Optional wrapper for long commands (e.g. a resource limiter); empty by default.
SPARSAM="${CARBSTOCK_WRAPPER:-}"
what="${1:-all}"
if [ "$what" = changed ]; then
  tests="$(python3 -I scripts/test_level.py changed)"
  [ -n "$tests" ] || { echo "Only texts have changed: nothing to run."; exit 0; }
  git diff --quiet "$(git merge-base origin/main HEAD)" -- Packages || $SPARSAM swift test --package-path Packages/CarbStockCore
  # shellcheck disable=SC2086 # one argument per test
  exec $SPARSAM scripts/app-tests.sh $tests
fi
if [ "$what" = all ] || [ "$what" = core ]; then
  $SPARSAM swift test --package-path Packages/CarbStockCore
fi
if [ "$what" = all ] || [ "$what" = app ]; then
  CARBSTOCK_LOOK=both $SPARSAM scripts/app-tests.sh
fi
