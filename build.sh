#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

ODIN=${ODIN:-odin}

usage() {
	echo "Usage: ./build.sh build            Build all examples into bin/"
	echo "       ./build.sh run <example>    Build and run one example"
	echo "       ./build.sh test             Run tests"
	exit 1
}

build_example() {
	mkdir -p bin
	"$ODIN" build "examples/$1" -out:"bin/$1" -debug -vet -strict-style -vet-packages:main,dvui,dvui_sdl3
}

case "${1:-}" in
build)
	for dir in examples/*/; do
		build_example "$(basename "$dir")"
	done
	;;
run)
	[[ $# -eq 2 ]] || usage
	build_example "$2"
	"bin/$2"
	;;
test)
	mkdir -p bin
	"$ODIN" test tests -out:bin/tests -debug -vet -strict-style -vet-packages:tests,dvui,dvui_sdl3,dvui_testing
	;;
*)
	usage
	;;
esac
