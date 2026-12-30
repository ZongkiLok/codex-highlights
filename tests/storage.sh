#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
export CH_TEST=$(mktemp -d)
sed '/^MainActor.assumeIsolated/,$d' main.swift >"$CH_TEST/check.swift"
cat tests/segments.inc tests/storage.inc >>"$CH_TEST/check.swift"
swift "$CH_TEST/check.swift" --test --check tests/fixture.md
