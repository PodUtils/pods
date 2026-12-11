#!/bin/sh
# SPDX-License-Identifier: 0BSD
set -eu
cd "$(dirname "$0")/.."
. ./scripts/cloud-env.sh
python3 -I scripts/check-source.py
sh .githooks/commit-msg --self-test
cargo fmt --all --check
cargo clippy --locked --workspace --all-targets --all-features -- -D warnings
cargo test --locked --workspace --all-features
cargo todo check
