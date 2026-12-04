#!/bin/bash
set -euo pipefail

# Runs on macOS with Xcode Command Line Tools and a Java 11+ JDK.
project_root="$(cd "$(dirname "$0")/.." && pwd)"
test_dir="$(mktemp -d "${TMPDIR:-/tmp/}textbooks-pdf-tests.XXXXXX")"
trap 'rm -rf "$test_dir"' EXIT

java "$project_root/ios/RunnerTests/GeneratePdfFixtures.java" "$test_dir"
swiftc "$project_root/ios/Runner/PdfFilePreparer.swift" \
  "$project_root/ios/RunnerTests/PdfFilePreparerTests.swift" \
  -o "$test_dir/pdf-preparer-tests"
"$test_dir/pdf-preparer-tests" "$test_dir"
