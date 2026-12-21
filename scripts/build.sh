#!/bin/bash
# Run from any directory. All dependencies and intermediates stay in .build/.
set -euo pipefail
cd "$(dirname "$0")/.."

fail() {
    printf 'Build failed: %s\n' "$*" >&2
    exit 1
}

[[ "$(uname -s)" == Darwin && "$(uname -m)" == arm64 ]] ||
    fail "Use a native terminal on an Apple silicon Mac."
xcrun --find swiftc >/dev/null && xcrun --find clang++ >/dev/null ||
    fail "Install the Xcode command line tools with xcode-select --install."
python3 -c 'import sys; sys.exit(sys.version_info < (3, 9))' ||
    fail "Install Python 3.9 or newer."

mkdir -p .build dist
stage="$(mktemp -d .build/stage.XXXXXX)"
trap 'rm -rf "$stage"' EXIT

# Fall back to a project-local toolchain without changing global packages.
if ! command -v cmake >/dev/null || ! command -v ninja >/dev/null; then
    if [[ ! -x .build/tools/bin/cmake || ! -x .build/tools/bin/ninja ]]; then
        python3 -m venv .build/tools
        .build/tools/bin/python -m pip install --disable-pip-version-check \
            'cmake==3.31.6' 'ninja==1.11.1.4'
    fi
    export PATH="$PWD/.build/tools/bin:$PATH"
fi

download() {
    local url="$1" file="$2"
    if [[ ! -f "$file" ]]; then
        printf 'Downloading %s\n' "$file"
        curl --proto '=https' --proto-redir '=https' --fail --location --retry 3 \
            --progress-bar --output "$stage/download" "$url"
        mv "$stage/download" "$file"
    fi
}

# Pin the native Freefall libraries. No external agent process or cloud provider.
freefall_rev=67d375713405aab12cea4bc5eadab121d822af71
freefall_sha=610b2b115532f8505d6ded6236ee02cfb08aa01fb0e1cf83bee3fc30f3a61d9e
freefall_dir=".build/freefall-$freefall_rev"
download "https://codeload.github.com/walidboulanouar/freefall/tar.gz/$freefall_rev" "$freefall_dir.tar.gz"
printf '%s  %s\n' "$freefall_sha" "$freefall_dir.tar.gz" | shasum -a 256 --check ||
    fail "Freefall archive failed verification."
if [[ ! -d "$freefall_dir/app" ]]; then
    tar -xzf "$freefall_dir.tar.gz" -C .build
fi
xcrun swift build --package-path "$freefall_dir/app" --target FreefallClient -c release -j "${JOBS:-4}"
ff="$freefall_dir/app/.build/out/Products/Release"
if [[ -f "$ff/FreefallClient.o" ]]; then
    freefall=(-I "$ff" "$ff/FreefallCore.o" "$ff/FreefallClient.o")
else
    ff="$freefall_dir/app/.build/release"
    freefall=(-I "$ff/Modules" "$ff/FreefallCore.build/"*.o "$ff/FreefallClient.build/"*.o)
fi

tag=b13413
archive=".build/llama-$tag.tar.gz"
source_dir=".build/llama.cpp-$tag"
archive_sha=b3024aa15b9f815242286a122085bd1406c13c7f5552ef04af5641b985fa3f64
download "https://codeload.github.com/ggml-org/llama.cpp/tar.gz/refs/tags/$tag" "$archive"
printf '%s  %s\n' "$archive_sha" "$archive" | shasum -a 256 --check ||
    fail "Remove $archive and retry the download."
if [[ ! -d "$source_dir" ]]; then
    tar -xzf "$archive" -C "$stage"
    mv "$stage/llama.cpp-$tag" "$source_dir"
fi

weights=base-2b.gguf
model=Saryu-AI-2B-Q4_K_M.gguf
if [[ ! -f ".build/$weights" ]]; then
    source_url="$(python3 scripts/model_source.py)"
    download "$source_url" ".build/$weights"
fi
python3 scripts/prepare_model.py ".build/$weights" ".build/$model"

# Compile only the static inference engine, including its Metal kernels.
build_dir=.build/llama-build
cmake -S "$source_dir" -B "$build_dir" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=OFF \
    -DLLAMA_BUILD_COMMON=OFF -DLLAMA_BUILD_TESTS=OFF -DLLAMA_BUILD_TOOLS=OFF \
    -DLLAMA_BUILD_EXAMPLES=OFF -DLLAMA_BUILD_SERVER=OFF -DLLAMA_BUILD_APP=OFF \
    -DLLAMA_BUILD_COMMIT="$tag" -DGGML_CCACHE=OFF -DGGML_OPENMP=OFF \
    -DGGML_METAL=ON -DGGML_METAL_EMBED_LIBRARY=ON -DGGML_ACCELERATE=ON \
    -DGGML_BLAS=ON -DGGML_BLAS_VENDOR=Apple
cmake --build "$build_dir" --target llama --parallel "${JOBS:-4}"

app="$stage/Saryu AI.app"
contents="$app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
xcrun clang++ -std=c++17 -O3 -I "$source_dir/include" -I "$source_dir/ggml/include" \
    -c Sources/Engine.cpp -o .build/Engine.o
ggml="$build_dir/ggml/src"
xcrun swiftc -swift-version 5 -O -import-objc-header Sources/Engine.h \
    "${freefall[@]}" -Xlinker -dead_strip \
    -framework ScreenCaptureKit -framework Carbon -framework CoreAudio -framework AudioToolbox -framework ServiceManagement \
    Sources/main.swift Sources/GamePreview.swift Sources/Voice.swift Sources/OrbitCommand.swift Sources/OrbitFreefall.swift Sources/OrbitProject.swift Sources/OrbitBrain.swift Sources/OrbitApps.swift Sources/OrbitPointer.swift Sources/OrbitMeter.swift Sources/Orbit.swift .build/Engine.o \
    "$build_dir/src/libllama.a" "$ggml/libggml.a" "$ggml/libggml-base.a" \
    "$ggml/libggml-cpu.a" "$ggml/ggml-blas/libggml-blas.a" "$ggml/ggml-metal/libggml-metal.a" \
    -lc++ -framework Metal -framework MetalKit -framework Accelerate -framework JavaScriptCore -framework Speech -framework AVFoundation -framework ApplicationServices -o "$contents/MacOS/Saryu"

cp Resources/Info.plist "$contents/"
cp -R Resources/web Resources/licenses "$contents/Resources/"
find "$contents/Resources" -name .DS_Store -type f -delete
scripts/icon.sh "$contents/Resources/Saryu.icns"
cp -c ".build/$model" "$contents/Resources/" || cp ".build/$model" "$contents/Resources/"
codesign --force --sign - "$app"
codesign --verify --strict --verbose=2 "$app"

# Replace the previous local build only after the new bundle passes verification.
if [[ -e 'dist/Saryu AI.app' ]]; then
    mv 'dist/Saryu AI.app' "$stage/previous.app"
fi
mv "$app" dist/
printf 'Built Saryu AI. Run: open "dist/Saryu AI.app"\n'
