"""Resolve the pinned public GGUF file by its Hugging Face repository ID."""

import json
import re
import subprocess
from urllib.parse import quote

REPOSITORY_ID = "69a2f5f8ef408247323ee8f4"
REVISION = "f6d5376be1edb4d416d56da11e5397a961aca8ae"
HUB = "https://huggingface.co"


def get_json(path):
    data = subprocess.check_output([
        "curl", "--proto", "=https", "--fail", "--silent", "--show-error",
        "--retry", "3", "--max-time", "45", HUB + path,
    ])
    return json.loads(data)


def resolve():
    models = get_json("/api/models?author=unsloth&search=2B-GGUF&limit=1000")
    repo = next((model["id"] for model in models if model["_id"] == REPOSITORY_ID), None)
    if not repo or not re.fullmatch(r"unsloth/[A-Za-z0-9_.-]+", repo):
        raise SystemExit("The pinned model was not found in the Unsloth catalog.")
    release = get_json(f"/api/models/{repo}/revision/{REVISION}")
    files = [
        entry["rfilename"] for entry in release["siblings"]
        if entry["rfilename"].endswith("-Q4_K_M.gguf")
    ]
    if release["sha"] != REVISION or len(files) != 1:
        raise SystemExit("Expected a single Q4_K_M file at the pinned revision.")
    return f"{HUB}/{repo}/resolve/{REVISION}/{quote(files[0])}"


if __name__ == "__main__":
    print(resolve())
