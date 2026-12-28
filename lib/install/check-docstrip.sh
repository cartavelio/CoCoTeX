#!/usr/bin/env bash
set -euo pipefail

source_root=$(realpath "$(dirname "${BASH_SOURCE[0]}")/../..")
# Set this to a new directory to retain generated files and failed controls.
if [[ -n ${COCOTEX_TEST_OUTPUT:-} ]]; then
    mkdir "$COCOTEX_TEST_OUTPUT"
    scratch=$(realpath "$COCOTEX_TEST_OUTPUT")
else
    scratch=$(mktemp -d)
    trap 'rm -rf "$scratch"' EXIT
fi

cp -R "$source_root/build.sh" "$source_root/VERSION" "$source_root/src" "$scratch/"
mkdir -p "$scratch/lib/ruby"
cp -R "$source_root/lib/install" "$scratch/lib/"
cp "$source_root/lib/ruby/Gemfile" "$source_root"/lib/ruby/*.rb "$scratch/lib/ruby/"

(
    cd "$scratch"
    touch source.sh
    export BUNDLE_PATH=${BUNDLE_PATH:-$scratch/gems}
    export BUNDLE_APP_CONFIG="$scratch/bundle-config"
    # Bootstrap once; build.sh itself keeps its normal frozen build path.
    bundle_args=()
    if [[ ${COCOTEX_BUNDLE_LOCAL:-0} == 1 ]]; then bundle_args+=(--local); fi
    (cd lib/ruby && BUNDLE_FROZEN=false bundle install "${bundle_args[@]}")
    for run in one two; do
        ./build.sh build --keep-temp --no-color --out "build-$run" --temp-dir "$scratch/temp-$run"
        (
            cd "build-$run"
            sha256sum --check "$source_root/lib/install/generated.sha256"
            find . -maxdepth 1 -type f -printf '%f\n' | LC_ALL=C sort > "$scratch/outputs-$run"
        )
    done
    awk '{print $2}' "$source_root/lib/install/generated.sha256" | LC_ALL=C sort > expected
    cmp expected outputs-one
    cmp expected outputs-two
    cmp temp-one/cocotex.dtx temp-two/cocotex.dtx
    while read -r output; do
        cmp "build-one/$output" "build-two/$output"
        test "$(stat -c %a "build-one/$output")" = "$(stat -c %a "build-two/$output")"
    done < expected
    # The behavioral test loads these generated packages, never installed substitutes.
    cp "$source_root/lib/install/float-regression.tex" "$source_root/lib/install/notes-regression.tex" build-one/
    (cd build-one && pdflatex -no-shell-escape -halt-on-error -interaction=nonstopmode float-regression.tex > float-pass1.stdout)
    (cd build-one && pdflatex -no-shell-escape -halt-on-error -interaction=nonstopmode float-regression.tex > float-pass2.stdout)
    python3 "$source_root/lib/install/check-floats.py" "$scratch/build-one"
    (cd build-one && pdflatex -no-shell-escape -halt-on-error -interaction=nonstopmode notes-regression.tex > notes-pass1.stdout)
    (cd build-one && pdflatex -no-shell-escape -halt-on-error -interaction=nonstopmode notes-regression.tex > notes-pass2.stdout)
    python3 "$source_root/lib/install/check-notes.py" "$scratch/build-one"
)
