#!/usr/bin/env python3
"""Adapt the pinned GGUF metadata, leaving tensor data unchanged."""

import argparse
import hashlib
import shutil
import struct
from pathlib import Path

INPUT_SHA256 = "aaf42c8b7c3cab2bf3d69c355048d4a0ee9973d48f16c731c0520ee914699223"
OUTPUT_SHA256 = "124efb847cf0a77ec7c85f260180633cd3b2b6876402369f0e3d6edb963e697e"
PROMPT = (
    "You are Saryu AI, a friendly study and coding assistant running offline on this Mac. "
    "Introduce yourself as Saryu AI when asked your name. Answer in the language of the "
    "question. Use short, clear explanations for a school student. Give only the result for "
    "simple arithmetic unless steps are requested. For other maths, show the key steps and "
    "check the answer. For programming, give working code in "
    "a fenced block with a language name. Use Python by default. For a browser game, write a "
    "complete self-contained HTML document with inline CSS and JavaScript. Say when unsure. "
    "You have no live web access. Respond only to the latest user request."
)
TEMPLATE = r"""{%- if messages[0]['role'] != 'system' -%}
{{- '<|im_start|>system\n' + 'SYSTEM_PROMPT' + '<|im_end|>\n' -}}
{%- endif -%}
{%- for m in messages -%}
{{- '<|im_start|>' + m['role'] + '\n' + m['content'] + '<|im_end|>\n' -}}
{%- endfor -%}
{%- if add_generation_prompt -%}
{{- '<|im_start|>assistant\n<think>\n\n</think>\n\n' -}}
{%- endif -%}""".replace("SYSTEM_PROMPT", PROMPT)

# GGUF v3 metadata types. Strings and arrays have variable lengths.
STRING, ARRAY = 8, 9
WIDTH = (1, 1, 2, 2, 4, 4, 4, 1, None, None, 8, 8, 8)
ALIGNMENT = 32


def digest(path):
    sha = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            sha.update(block)
    return sha.hexdigest()


def uint(stream, size=8):
    return int.from_bytes(stream.read(size), "little")


def encode_string(text):
    data = text.encode("utf-8")
    return struct.pack("<Q", len(data)) + data


def skip_values(stream, kind, count=1):
    if kind == STRING:
        for _ in range(count):
            stream.seek(uint(stream), 1)
    elif kind == ARRAY:
        skip_values(stream, uint(stream, 4), uint(stream))
    else:
        stream.seek(WIDTH[kind] * count, 1)


def rewrite(source, output):
    header = struct.Struct("<4sIQQ")
    magic, version, tensors, fields = header.unpack(source.read(header.size))
    if magic != b"GGUF" or version != 3:
        raise ValueError("Expected a GGUF v3 model")

    # Preserve the binary representation and order of all unmodified fields.
    metadata = {}
    for _ in range(fields):
        key = source.read(uint(source)).decode("utf-8")
        start = source.tell()
        skip_values(source, uint(source, 4))
        size = source.tell() - start
        source.seek(start)
        metadata[key] = source.read(size)

    # Record the exact input by digest. See model_source.py for the pinned upstream revision.
    for key in list(metadata):
        if key.startswith(("general.base_model.", "quantize.imatrix.")) or key in {
            "general.finetune", "general.license.link", "general.tags"
        }:
            del metadata[key]
    for key, value in {
        "general.name": "Saryu AI 2B",
        "general.basename": "Saryu AI 2B",
        "general.description": (
            "Saryu AI for school and beginner coding. Base model "
            "quantized by Unsloth. Modified metadata and chat template only."
        ),
        "general.license": "apache-2.0",
        "saryu.source_sha256": INPUT_SHA256,
        "saryu.system_prompt": PROMPT,
        "tokenizer.chat_template": TEMPLATE,
    }.items():
        metadata[key] = struct.pack("<I", STRING) + encode_string(value)

    output.write(header.pack(magic, version, tensors, len(metadata)))
    for key, data in metadata.items():
        output.write(encode_string(key))
        output.write(data)

    # Descriptor offsets are relative to the next aligned tensor data block.
    start = source.tell()
    for _ in range(tensors):
        skip_values(source, STRING)
        dimensions = uint(source, 4)
        source.seek(dimensions * 8 + 4 + 8, 1)  # Shape, type and offset
    size = source.tell() - start
    source.seek(start)
    output.write(source.read(size))
    source.seek(-source.tell() % ALIGNMENT, 1)
    output.write(bytes(-output.tell() % ALIGNMENT))
    shutil.copyfileobj(source, output, 1024 * 1024)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    if args.source.resolve() == args.output.resolve():
        parser.error("Choose a different output path to keep the original model.")
    if digest(args.source) != INPUT_SHA256:
        parser.error(f"SHA-256 mismatch for {args.source}. Remove it and rerun the build.")
    if args.output.is_file() and digest(args.output) == OUTPUT_SHA256:
        print("Verified cached Saryu AI model.")
        return

    temp = args.output.with_suffix(".gguf.part")
    try:
        with args.source.open("rb") as source, temp.open("wb") as output:
            rewrite(source, output)
        if digest(temp) != OUTPUT_SHA256:
            parser.error("Unexpected output SHA-256. Check the model metadata and template.")
        temp.replace(args.output)
        print("Prepared and verified Saryu AI model.")
    finally:
        temp.unlink(missing_ok=True)


if __name__ == "__main__":
    main()
