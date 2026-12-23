# Building

You need:

- Odin `dev-2026-12` in `PATH`, or its location in the `ODIN` variable.
- SDL3 installed in the system on Linux and macOS. The bindings in Odin `dev-2026-12` are for SDL 3.4.20.

```sh
./build.sh build        # build all examples into bin/
./build.sh run hello    # build and run one example
./build.sh test         # run tests
./build.sh sanitize     # run tests with AddressSanitizer
./build.sh check        # check that examples compile for Linux, macOS and Windows
```

`sanitize` needs the AddressSanitizer runtime of Clang. On Ubuntu it is in the package `libclang-rt-18-dev`.
