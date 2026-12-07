@ECHO OFF
SET __ARGS__=
SET __COV__=0

PUSHD "%~dp0.."

:parse
IF "%~1"=="" GOTO endparse
REM code coverage flag
IF "%~1"=="/cov" (
    SET __COV__=1
    GOTO nextarg
) ELSE IF "%~1"=="--cov" (
    SET __COV__=1
    GOTO nextarg
) ELSE IF "%~1"=="-c" (
    SET __COV__=1
    GOTO nextarg
) ELSE IF "%~1"=="/c" (
    SET __COV__=1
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
    CALL dart test -j 1 --coverage=.\test\coverage --branch-coverage %__ARGS__%
    CALL dart run coverage:format_coverage --packages=.\.dart_tool\package_config.json --report-on=lib --lcov -o .\test\coverage\lcov.info -i .\test\coverage
    RMDIR .\doc\coverage /s /q
    java -jar .\tool\jgenhtml\jgenhtml-1.6.jar .\test\coverage\lcov.info --output-directory .\doc\coverage
    CALL dart run .\tool\xtractcov\main.dart
) ELSE (
    CALL dart test -j 1 %__ARGS__%
)

POPD
