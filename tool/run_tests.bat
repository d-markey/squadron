@ECHO OFF
SET __ARGS__=
SET __COV__=0

SET __SAB__=--custom-header="Cross-Origin-Opener-Policy: same-origin" --custom-header="Cross-Origin-Embedder-Policy: require-corp"

PUSHD "%~dp0.."


:parse
IF "%~1"=="" GOTO endparse
REM code coverage flag
IF "%~1"=="/cov" (
    SET __COVERAGE__=--branch-coverage --coverage-path=.\test\coverage\squadron
    SET __COV__=1
    GOTO nextarg
) ELSE IF "%~1"=="--cov" (
    SET __COVERAGE__=--branch-coverage --coverage-path=.\test\coverage\squadron
    SET __COV__=1
    GOTO nextarg
)
REM SharedArrayBuffer feature flag
IF "%~1"=="/sab" (
    SET __SAB_HEADERS__=%__SAB__%
    GOTO nextarg
) ELSE IF "%~1"=="--sab" (
    SET __SAB_HEADERS__=%__SAB__%
    GOTO nextarg
)
REM arg for dart test
SET __ARGS__=%__ARGS__% "%~1"

:nextarg
SHIFT
GOTO parse
:endparse

CALL dart compile js -O4 .\test\workers\js\not_a_worker.dart -o .\test\workers\js\not_a_worker.dart.js
CALL dart compile wasm -O4 .\test\workers\js\not_a_worker.dart -o .\test\workers\wasm\not_a_worker.dart.wasm

IF "%__COV__%" == "1" (
    RMDIR .\test\coverage /s /q
    MKDIR .\test\coverage

    CALL dart run test -j 1 %__COVERAGE__%.vm.lcov       -p vm                  %__ARGS__%
    CALL dart run test -j 1 %__COVERAGE__%.js.lcov       -p chrome -c dart2js   %__ARGS__%
    CALL dart run test -j 1 %__COVERAGE__%.wasm.lcov     -p chrome -c dart2wasm %__ARGS__%
    CALL dart run test -j 1 %__COVERAGE__%.js.sab.lcov   -p chrome -c dart2js   %__ARGS__% %__SAB__%
    CALL dart run test -j 1 %__COVERAGE__%.wasm.sab.lcov -p chrome -c dart2wasm %__ARGS__% %__SAB__%

    CALL dart run .\tool\merge_lcov.dart

    RMDIR .\doc\coverage /s /q
    java -jar .\tool\jgenhtml\jgenhtml-1.6.jar .\test\coverage\squadron.lcov --output-directory .\doc\coverage

    CALL dart run .\tool\xtractcov\main.dart
) ELSE (
    CALL dart run test -j 1 %__SAB_HEADERS__% %__ARGS__%
)

POPD
