#!/bin/sh
# SPDX-License-Identifier: 0BSD
set -eu
version=$(python3 -I -c 'import tomllib; print(tomllib.load(open("Cargo.toml", "rb"))["workspace"]["package"]["version"])')
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT HUP INT TERM
for shell in dash busybox bash; do
    case $shell in
        busybox) set -- busybox sh ;;
        bash) set -- bash --posix ;;
        *) set -- "$shell" ;;
    esac
    prefix=$scratch/$shell
    "$@" dist/pods-install.sh --prefix "$prefix" --offline "dist/pods-$version.tar.gz"
    "$@" dist/pods-install.sh --prefix "$prefix" --offline "dist/pods-$version.tar.gz"
    "$prefix/pods" --version
done
mkdir "$scratch/changed"
tar -xzf "dist/pods-$version.tar.gz" -C "$scratch/changed"
for asset in "$scratch/changed/pods-$version"/pods-*-linux-musl; do
    printf x >> "$asset"
done
code=0
sh dist/pods-install.sh --prefix "$scratch/refuse" --offline "$scratch/changed/pods-$version" > "$scratch/refuse.log" 2>&1 || code=$?
[ "$code" = 1 ] || { cat "$scratch/refuse.log" >&2; exit 1; }
[ ! -e "$scratch/refuse/pods" ] || exit 1
grep -q 'SHA-256' "$scratch/refuse.log"
