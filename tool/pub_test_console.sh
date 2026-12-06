#!/bin/bash

pushd "$(dirname $0)/.."

dart compile js -O4 ./test/workers/js/not_a_worker.dart -o ./test/workers/js/not_a_worker.dart.js
dart compile wasm -O4 ./test/workers/js/not_a_worker.dart -o ./test/workers/wasm/not_a_worker.dart.wasm

dart run squadron_build_hook:standalone_build --slug console

git checkout gh-pages

dart run ./tool/pub_test_console.dart

git config --global user.name 'd-markey'
git config --global user.email 'd-markey@users.noreply.github.com'
git commit -am "Test console"
git push

popd
