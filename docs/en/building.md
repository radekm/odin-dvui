# Building

You need:

- Odin `dev-2026-12` in `PATH`, or its location in the `ODIN` variable.
- SDL3 installed in the system on Linux and macOS. The bindings in Odin `dev-2026-12` are for SDL 3.4.20.

```sh
./build.sh build        # build all examples into bin/
./build.sh run hello    # build and run one example
./build.sh test         # run tests
```
