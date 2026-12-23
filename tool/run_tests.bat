@ECHO OFF
SETLOCAL
SET "__ARGS__="
SET "__COV__="
SET "__SAB_HEADERS__="

SET __SAB__=--custom-header="Cross-Origin-Opener-Policy: same-origin" --custom-header="Cross-Origin-Embedder-Policy: require-corp"

PUSHD "%~dp0.."

:parse
IF "%~1"=="" GOTO endparse
REM code coverage flag
IF "%~1"=="/cov" (
  SET "__COV__=--branch-coverage --coverage-path=.\test\coverage\squadron"
  GOTO nextarg
) ELSE IF "%~1"=="--cov" (
  SET "__COV__=--branch-coverage --coverage-path=.\test\coverage\squadron"
  GOTO nextarg
)
REM SharedArrayBuffer feature flag
IF "%~1"=="/sab" (
  SET "__SAB_HEADERS__=%__SAB__%"
  GOTO nextarg
) ELSE IF "%~1"=="--sab" (
  SET "__SAB_HEADERS__=%__SAB__%"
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

IF "%__COV__%" == "" (
  CALL dart run test -j 1 %__SAB_HEADERS__% %__ARGS__%
) ELSE (
  RMDIR .\test\coverage /s /q
  MKDIR .\test\coverage

  ECHO.=== VM tests ===
  CALL dart run test -j 1 -p vm                  %__COV__%.vm.lcov %__ARGS__%
  ECHO.=== Web tests ===
  CALL dart run test -j 1 -p chrome -c dart2js   %__COV__%.js.lcov %__ARGS__%
  CALL dart run test -j 1 -p chrome -c dart2wasm                   %__ARGS__%
  ECHO.=== Web tests with SharedArrayBuffer ===
  CALL dart run test -j 1 -p chrome -c dart2js   %__COV__%.js.sab.lcov %__SAB__% %__ARGS__%
  CALL dart run test -j 1 -p chrome -c dart2wasm                       %__SAB__% %__ARGS__%

  ECHO.=== Merge coverage files ===
  CALL dart run .\tool\merge_lcov.dart

  ECHO.=== Generate coverage reports ===
  RMDIR .\doc\coverage /s /q
  java -jar .\tool\jgenhtml\jgenhtml-1.6.jar .\test\coverage\squadron.lcov --output-directory .\doc\coverage
  CALL dart run .\tool\xtractcov\main.dart

  ECHO.=== Done ===
)

POPD
ENDLOCAL
