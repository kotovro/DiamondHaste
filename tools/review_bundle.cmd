@echo off
rem Review bundle and review gate.
rem Usage: tools\review_bundle.cmd docs\work\<ID>-<slug>
rem        tools\review_bundle.cmd --check --task docs\work\<ID>-<slug>
setlocal
where py >nul 2>nul
if %ERRORLEVEL%==0 (
    py -3 "%~dp0review_bundle.py" %*
) else (
    python "%~dp0review_bundle.py" %*
)
exit /b %ERRORLEVEL%
