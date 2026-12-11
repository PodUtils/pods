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
if [ "$(uname -s)" = Linux ]; then
    cargo build --locked -p pods-cli -p pods-lab
    PODS_LAB_BIN="${CARGO_TARGET_DIR:-target}/debug/pods-lab" PODS_LAB_CLI="${CARGO_TARGET_DIR:-target}/debug/pods" sh scripts/check-lab.sh
fi
