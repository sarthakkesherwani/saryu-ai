#!/usr/bin/env python3
"""Rebuild or verify the self-contained Python runner shipped with Saryu AI."""

import argparse
import base64
import hashlib
import io
import json
from pathlib import Path
import tarfile
from urllib.request import urlopen

HERE = Path(__file__).resolve().parent
TARGET = HERE.parents[1] / "Resources/web/python.js"
VERSION = "1.29.0-6"
PACKAGE = "micropython-webassembly-pyscript"
URL = f"https://registry.npmjs.org/@micropython/{PACKAGE}/-/{PACKAGE}-{VERSION}.tgz"
SHA256 = "416fd43c3ff9c60c871e520cda90e725ad866339b5f59668ef79388330454444"


def read_package(archive):
    if archive:
        data = archive.read_bytes()
    else:
        with urlopen(URL, timeout=60) as response:
            data = response.read()
    if hashlib.sha256(data).hexdigest() != SHA256:
        raise SystemExit("MicroPython archive failed SHA-256 verification.")
    with tarfile.open(fileobj=io.BytesIO(data), mode="r:gz") as package:
        loader = package.extractfile("package/micropython.mjs").read()
        wasm = package.extractfile("package/micropython.wasm").read()
    return loader.decode("utf-8"), base64.b64encode(wasm).decode("ascii")


def for_worker(loader):
    # Cut the Node CLI entry point, which uses top-level await.
    start = loader.index("if(globalThis.loadMicroPython=")
    end = loader.index("class PyProxy{", start)
    loader = loader[:start] + loader[end:]

    # Keep these edits narrow. Review every substitution when updating the pin.
    edits = [
        # Use the worker's precompiled module instead of fetching a .wasm file.
        ("let Module={locateFile:",
         "let Module={instantiateWasm:(imports,loaded)=>"
         "loaded(new WebAssembly.Instance(options.binary,imports)),locateFile:", 1),
        # Give the Python JS proxy an empty object in place of the worker global.
        ("globalThis.proxy_js_ref=[globalThis,void 0]",
         "globalThis.proxy_js_ref=[Object.freeze(Object.create(null)),void 0]", 1),
        # Load the remaining code as a classic worker script.
        ("export default _createMicroPythonModule;export async function", "async function", 1),
        ("import.meta.url", "self.location.href", 3),
    ]
    for before, after, count in edits:
        if loader.count(before) != count:
            raise SystemExit(f"Unexpected MicroPython loader code near {before!r}.")
        loader = loader.replace(before, after)
    return loader


def bundle(archive):
    loader, wasm = read_package(archive)
    worker = (HERE / "worker.js").read_text(encoding="utf-8")
    host = (HERE / "host.js").read_text(encoding="utf-8")
    if host.count("__BUNDLE__") != 1:
        raise SystemExit("Expected one __BUNDLE__ placeholder in host.js.")
    source = f'const wasmBase64="{wasm}"\n{for_worker(loader)}\n{worker}'
    return host.replace("__BUNDLE__", json.dumps(source)).encode("utf-8")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archive", type=Path, help="Use a local npm .tgz instead of downloading.")
    parser.add_argument("--check", action="store_true", help="Compare without writing the bundle.")
    args = parser.parse_args()
    content = bundle(args.archive)
    if args.check:
        if not TARGET.exists() or TARGET.read_bytes() != content:
            raise SystemExit("Python runner is out of date. Run scripts/python/bundle.py again without --check.")
        print("Verified Resources/web/python.js")
    else:
        TARGET.write_bytes(content)
        print("Wrote Resources/web/python.js")


if __name__ == "__main__":
    main()
