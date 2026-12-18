#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=b13413
checksum=45d96dc05c6401bf543b2434da79616cd6bd4bfc51f573853abae9520df5641c
archive=".build/llama-$version-bin-win-cpu-x64.zip"
mkdir -p .build windows/runtime
if [[ ! -f "$archive" ]]; then
    curl --fail --location --retry 3 --proto '=https' --output "$archive.partial" \
        "https://github.com/ggml-org/llama.cpp/releases/download/$version/llama-$version-bin-win-cpu-x64.zip"
    mv "$archive.partial" "$archive"
fi
python3 - "$archive" "$checksum" windows/runtime <<'PY'
from hashlib import sha256
from pathlib import Path
from sys import argv
from zipfile import ZipFile

archive, expected, out = argv[1:]
if sha256(Path(archive).read_bytes()).hexdigest() != expected:
    raise SystemExit("Windows runtime checksum failed. Remove the archive and rebuild.")
target = Path(out)
with ZipFile(archive) as files:
    for name in files.namelist():
        leaf = name.rsplit("/", 1)[-1]
        if leaf.lower().endswith(".dll") or leaf.lower() == "llama-server.exe":
            (target / leaf).write_bytes(files.read(name))
if not (target / "llama-server.exe").is_file():
    raise SystemExit("The release archive did not contain llama-server.exe.")
PY
