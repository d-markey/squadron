@ECHO OFF
PUSHD "%~dp0.."

CALL .\tool\clean_tests.bat runners js wasm

CALL dart run squadron_build_hook:standalone_build --slug console

CALL dart run .\tool\pub_test_console.dart

:EOF