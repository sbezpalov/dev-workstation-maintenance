@echo off
:: Project i18n loader for CMD scripts
:: Usage: call "%SCRIPT_DIR%lib\i18n.cmd" init
:: Requires: SCRIPT_DIR, optional PROJECT_LANGUAGE (ru|en|auto)
::
:: Applies translations via a generated .cmd with caret-escaped ! so
:: placeholders like !PKG_NAME! survive the caller's EnableDelayedExpansion.

if /i not "%~1"=="init" exit /b 1

chcp 65001 >nul 2>&1

set "I18N_SCRIPT_DIR=%SCRIPT_DIR%"
if "%I18N_SCRIPT_DIR:~-1%"=="\" set "I18N_SCRIPT_DIR=%I18N_SCRIPT_DIR:~0,-1%"

set "I18N_APPLY_TEMP="
set "I18N_CLI_OVERRIDE="
if defined PROJECT_LANGUAGE (
    call :i18n_validate_lang || exit /b 2
    set "I18N_CLI_OVERRIDE=%PROJECT_LANGUAGE%"
)

set "I18N_TEMP_DIR=%TEMP%"
if not exist "%I18N_TEMP_DIR%" set "I18N_TEMP_DIR=%SCRIPT_DIR%logs"
if not exist "%I18N_TEMP_DIR%" mkdir "%I18N_TEMP_DIR%" >nul 2>&1
if not exist "%I18N_TEMP_DIR%" exit /b 1
if "%I18N_TEMP_DIR:~-1%"=="\" set "I18N_TEMP_DIR=%I18N_TEMP_DIR:~0,-1%"

for /f "delims=" %%F in ('powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0i18n-export.ps1" -ScriptDir "%I18N_SCRIPT_DIR%" -CliOverride "%I18N_CLI_OVERRIDE%" -ApplyDirectory "%I18N_TEMP_DIR%"') do set "I18N_APPLY_TEMP=%%F"
if not defined I18N_APPLY_TEMP exit /b 1
if not exist "%I18N_APPLY_TEMP%" exit /b 1

for %%I in ("%I18N_APPLY_TEMP%") do (
    set "I18N_APPLY_DIR=%%~dpI"
    set "I18N_APPLY_NAME=%%~nxI"
)
if "%I18N_APPLY_DIR:~-1%"=="\" set "I18N_APPLY_DIR=%I18N_APPLY_DIR:~0,-1%"
if /i not "%I18N_APPLY_DIR%"=="%I18N_TEMP_DIR%" exit /b 1
if /i not "%I18N_APPLY_NAME:~0,16%"=="proj_i18n_apply_" exit /b 1

call "%I18N_APPLY_TEMP%"
set "I18N_CALL_RC=%ERRORLEVEL%"
del "%I18N_APPLY_TEMP%" >nul 2>&1
exit /b %I18N_CALL_RC%

:i18n_validate_lang
setlocal EnableDelayedExpansion
set "I18N_LANG_VALID=0"
for %%L in (en ru auto) do if /i "!PROJECT_LANGUAGE!"=="%%L" set "I18N_LANG_VALID=1"
if "!I18N_LANG_VALID!"=="1" (
    endlocal
    exit /b 0
)
endlocal
exit /b 2
