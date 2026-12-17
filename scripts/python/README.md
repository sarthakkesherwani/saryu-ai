# Python runner

The Mac app ships with [a self-contained runner](../../Resources/web/python.js). Building the app uses that file directly. You only need these scripts to verify the bundle or change the runner.

## Verify or rebuild

Run these commands from the repository root with Python 3.9 or newer. The script uses only the standard library.

```sh
# Verify the committed file byte for byte, without writing it
python3 scripts/python/bundle.py --check

# After editing host.js or worker.js, regenerate the bundle
python3 scripts/python/bundle.py
```

Each command downloads [MicroPython for PyScript 1.29.0-6](https://www.npmjs.com/package/@micropython/micropython-webassembly-pyscript/v/1.29.0-6) from npm and checks the archive's SHA-256 digest before reading it. For an offline build, add `--archive /path/to/micropython-webassembly-pyscript-1.29.0-6.tgz` to either command. The same checksum applies.

## How it works

- [host.js](host.js) starts a fresh Web Worker for each run. It handles cancellation, enforces a five-second timeout and releases the worker and its URL when finished.
- [worker.js](worker.js) creates a MicroPython instance with a 4 MiB heap, reads one line per `input()` call and captures up to 48 KiB of combined output and errors. Programs run in memory. They cannot count on desktop Python libraries or packages installed on the Mac.
- [bundle.py](bundle.py) embeds the WebAssembly binary, adjusts the JavaScript loader for a classic worker, removes the Node entry point and replaces MicroPython's default JavaScript global proxy with an empty frozen object. The resulting worker source fills the `__BUNDLE__` placeholder in the host.

When upgrading MicroPython, review the loader edits, package digest and [license](../../Resources/licenses/MicroPython.txt). Rebuild, run the UI tests and check input, output, errors and cancellation in the Mac app before committing both the sources and the regenerated bundle.
