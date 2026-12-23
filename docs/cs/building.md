# Sestavení

Potřebuješ:

- Odin `dev-2026-12` v `PATH`, nebo cestu k němu v proměnné `ODIN`.
- Na Linuxu a macOS knihovnu SDL3 nainstalovanou v systému. Bindings v Odinu `dev-2026-12` jsou pro SDL 3.4.20.

```sh
./build.sh build        # sestaví všechny příklady do bin/
./build.sh run hello    # sestaví a spustí jeden příklad
./build.sh test         # spustí testy
./build.sh sanitize     # spustí testy s AddressSanitizerem
./build.sh check        # zkontroluje, že jde příklady přeložit pro Linux, macOS a Windows
```

`sanitize` potřebuje knihovnu AddressSanitizeru z Clangu. Na Ubuntu je v balíčku `libclang-rt-18-dev`.
