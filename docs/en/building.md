# Building

You need:

- Odin `dev-2026-12a` in `PATH`, or its location in the `ODIN` variable.
- SDL3 installed in the system on Linux and macOS. The bindings in Odin `dev-2026-12a` are for SDL 3.4.22.

```sh
./build.sh build        # build all examples into bin/
./build.sh run hello    # build and run one example
./build.sh test         # run tests
./build.sh sanitize     # run tests with AddressSanitizer
./build.sh check        # check that examples compile for Linux, macOS and Windows
```

`sanitize` needs the AddressSanitizer runtime of Clang. On Ubuntu it is in the package `libclang-rt-18-dev`.
Clang from Apple has an incompatible one, so use Clang from Homebrew on macOS:

```sh
brew install llvm
ODIN_CLANG_PATH="$(brew --prefix llvm)/bin/clang" ./build.sh sanitize
```

`sanitize` also finds using of memory which was freed by the window or at the end of the frame. The test then ends with
`Segmentation_Fault`. When a test frees other memory, let it use `guarded_allocator` from
[tests/guarded_allocator.odin](../../tests/guarded_allocator.odin).

Frame memory is checked also in an application built with `-sanitize:address`.
