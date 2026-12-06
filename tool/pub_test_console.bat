@ECHO OFF
PUSHD "%~dp0.."

CALL dart run squadron_build_hook:standalone_build --slug console

CALL dart compile js -O4 .\test\workers\js\not_a_worker.dart -o .\test\workers\js\not_a_worker.dart.js
CALL dart compile wasm -O4 .\test\workers\js\not_a_worker.dart -o .\test\workers\wasm\not_a_worker.dart.wasm

CALL dart run .\tool\pub_test_console.dart

:EOF