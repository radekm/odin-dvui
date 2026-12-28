# Sestavení

Potřebuješ:

- Odin `dev-2026-12a` v `PATH`, nebo cestu k němu v proměnné `ODIN`.
- Na Linuxu a macOS knihovnu SDL3 nainstalovanou v systému. Bindings v Odinu `dev-2026-12a` jsou pro SDL 3.4.22.

```sh
./build.sh build        # sestaví všechny příklady do bin/
./build.sh run hello    # sestaví a spustí jeden příklad
./build.sh test         # spustí testy
./build.sh sanitize     # spustí testy s AddressSanitizerem
./build.sh check        # zkontroluje, že jde příklady přeložit pro Linux, macOS a Windows
```

`sanitize` potřebuje knihovnu AddressSanitizeru z Clangu. Na Ubuntu je v balíčku `libclang-rt-18-dev`.
Clang od Applu má nekompatibilní, proto na macOS použij Clang z Homebrew:

```sh
brew install llvm
ODIN_CLANG_PATH="$(brew --prefix llvm)/bin/clang" ./build.sh sanitize
```

`sanitize` najde i použití paměti, kterou uvolnilo okno nebo která zanikla na konci snímku. Test pak skončí s chybou
`Segmentation_Fault`. Když test uvolňuje jinou paměť, ať použije `guarded_allocator` z
[tests/guarded_allocator.odin](../../tests/guarded_allocator.odin).

Paměť snímku se hlídá i v aplikaci sestavené s `-sanitize:address`.
