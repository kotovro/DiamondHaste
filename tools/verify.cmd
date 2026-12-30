@echo off
rem Headless verification: scope, Godot import, UID sidecars, GdUnit4, C# build.
rem Usage: tools\verify.cmd [--task docs\work\<ID>-<slug>] [--base dev]
setlocal
where py >nul 2>nul
if %ERRORLEVEL%==0 (
    py -3 "%~dp0verify.py" %*
) else (
    python "%~dp0verify.py" %*
)
exit /b %ERRORLEVEL%
