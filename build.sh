#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

ODIN=${ODIN:-odin}

usage() {
	echo "Usage: ./build.sh build            Build all examples into bin/"
	echo "       ./build.sh run <example>    Build and run one example"
	echo "       ./build.sh test             Run tests"
	echo "       ./build.sh sanitize         Run tests with AddressSanitizer"
	echo "       ./build.sh check            Check that examples compile for all supported systems"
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
sanitize)
	mkdir -p bin
	# Tracking of memory in tests does not work with the sanitizer. See also tests/guarded_allocator.odin.
	"$ODIN" test tests -out:bin/tests_sanitize -debug -sanitize:address -define:ODIN_TEST_TRACK_MEMORY=false
	;;
check)
	for target in linux_amd64 linux_arm64 darwin_arm64 windows_amd64; do
		for dir in examples/*/; do
			echo "$target $dir"
			"$ODIN" check "$dir" -target:"$target" -vet -strict-style -vet-packages:main,dvui,dvui_sdl3
		done
	done
	;;
*)
	usage
	;;
esac
