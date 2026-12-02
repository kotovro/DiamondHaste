@echo off
rem Cross-platform pipeline: import + GdUnit4 tests + log scan (tools/run_tests.py).
rem Argument: test file or folder (default res://tests).
rem Python 3 is the only requirement; the same runner is used in CI on Linux and macOS.
setlocal
set "TARGET=%~1"
if "%TARGET%"=="" set "TARGET=res://tests"
where py >nul 2>nul
if %ERRORLEVEL%==0 (
    py -3 "%~dp0run_tests.py" "%TARGET%"
) else (
    python "%~dp0run_tests.py" "%TARGET%"
)
exit /b %ERRORLEVEL%
