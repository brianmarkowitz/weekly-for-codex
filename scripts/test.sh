#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -warnings-as-errors src/{Usage,Insights,Protocol,Profile,MenuSettings,CodexUsageService}.swift tests/main.swift -o .build/tests
OPENAI_API_KEY=fixture CODEX_TEST_VALUE=fixture .build/tests "$PWD/tests/codex-fixture.py"
swiftc -warnings-as-errors -typecheck src/*.swift
