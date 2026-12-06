#!/bin/bash
declare -i compile_status=0

pushd "$(dirname $0)/"

dart compile js -O4 ./test/workers/js/not_a_worker.dart -o ./test/workers/js/not_a_worker.dart.js
dart compile wasm -O4 ./test/workers/js/not_a_worker.dart -o ./test/workers/wasm/not_a_worker.dart.wasm

dart run squadron_build_hook:standalone_build
compile_status=$?


popd

exit $compile_status
