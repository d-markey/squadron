@ECHO OFF
PUSHD "%~dp0"

REM CALL dart run compile_tests.dart %*
CALL dart run squadron_build_hook:standalone_build

POPD
