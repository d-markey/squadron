#!/bin/bash

pushd "$(dirname $0)/.."

dart run ./tool/clean_tests.dart

dart run squadron_build_hook:standalone_build --slug console

git checkout gh-pages

dart run ./tool/pub_test_console.dart

git config --global user.name 'd-markey'
git config --global user.email 'd-markey@users.noreply.github.com'
git commit -am "Test console"
git push

popd
