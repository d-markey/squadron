#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"

pushd "$REPO_ROOT" > /dev/null
trap 'popd > /dev/null' EXIT

cov=0
coverage_base="./test/coverage/squadron"
sab_headers=(
  "--custom-header=Cross-Origin-Opener-Policy: same-origin"
  "--custom-header=Cross-Origin-Embedder-Policy: require-corp"
)
use_sab=0
args=()

while (($# > 0)); do
  case "$1" in
    /cov|--cov)
      cov=1
      ;;
    /sab|--sab)
      use_sab=1
      ;;
    *)
      args+=("$1")
      ;;
  esac
  shift
done

dart compile js -O4 ./test/workers/js/not_a_worker.dart -o ./test/workers/js/not_a_worker.dart.js
dart compile wasm -O4 ./test/workers/js/not_a_worker.dart -o ./test/workers/wasm/not_a_worker.dart.wasm

if ((cov == 1)); then
  rm -rf ./test/coverage
  mkdir -p ./test/coverage

  dart run test -j 1 --branch-coverage --coverage-path="${coverage_base}.vm.lcov"       -p vm                  "${args[@]}"
  dart run test -j 1 --branch-coverage --coverage-path="${coverage_base}.js.lcov"       -p chrome -c dart2js   "${args[@]}"
  dart run test -j 1 --branch-coverage --coverage-path="${coverage_base}.wasm.lcov"     -p chrome -c dart2wasm "${args[@]}"
  dart run test -j 1 --branch-coverage --coverage-path="${coverage_base}.js.sab.lcov"   -p chrome -c dart2js   "${args[@]}" "${sab_headers[@]}"
  dart run test -j 1 --branch-coverage --coverage-path="${coverage_base}.wasm.sab.lcov" -p chrome -c dart2wasm "${args[@]}" "${sab_headers[@]}"

  dart run ./tool/merge_lcov.dart

  rm -rf ./doc/coverage
  java -jar ./tool/jgenhtml/jgenhtml-1.6.jar ./test/coverage/squadron.lcov --output-directory ./doc/coverage

  dart run ./tool/xtractcov/main.dart
else
  if ((use_sab == 1)); then
    dart run test -j 1 "${sab_headers[@]}" "${args[@]}"
  else
    dart run test -j 1 "${args[@]}"
  fi
fi
