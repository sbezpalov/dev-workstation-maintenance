@echo off
setlocal EnableExtensions EnableDelayedExpansion
chcp 65001 >nul 2>&1

set "SCRIPT_DIR=%~dp0"
set "PROJECT_LANGUAGE="
set "NO_ONBOARD="
set "SHOW_HELP=0"
set "ARG_ERROR="

:parse_args
set "ARG=%~1"
if not defined ARG goto :args_done

if /i "!ARG!"=="--language" (
    if "%~2"=="" (
        set "ARG_ERROR=--language requires a value"
        goto :args_done
    )
    set "PROJECT_LANGUAGE=%~2"
    shift
    shift
    goto :parse_args
)
if /i "!ARG:~0,11!"=="--language=" (
    set "PROJECT_LANGUAGE=!ARG:~11!"
    shift
    goto :parse_args
)
if /i "!ARG!"=="--quick" (
    set "NO_ONBOARD=-NoOnboard"
    shift
    goto :parse_args
)
if /i "!ARG!"=="--no-onboard" (
    set "NO_ONBOARD=-NoOnboard"
    shift
    goto :parse_args
)
if /i "!ARG!"=="--help" (
    set "SHOW_HELP=1"
    shift
    goto :parse_args
)
if /i "!ARG!"=="-h" (
    set "SHOW_HELP=1"
    shift
    goto :parse_args
)
if /i "!ARG!"=="/?" (
    set "SHOW_HELP=1"
    shift
    goto :parse_args
)

set "ARG_ERROR=Unknown option: !ARG!"
goto :args_done

:args_done
if defined PROJECT_LANGUAGE (
    set "LANGUAGE_VALID=0"
    for %%L in (en ru auto) do if /i "!PROJECT_LANGUAGE!"=="%%L" set "LANGUAGE_VALID=1"
    if "!LANGUAGE_VALID!"=="0" set "ARG_ERROR=Invalid language: !PROJECT_LANGUAGE! (expected en, ru, or auto)"
)

if defined ARG_ERROR (
    echo([error] !ARG_ERROR!
    exit /b 2
)

call "%SCRIPT_DIR%lib\i18n.cmd" init
if !ERRORLEVEL! neq 0 (
    echo([error] Failed to initialize localization.
    exit /b 1
)

if "!SHOW_HELP!"=="1" (
    echo.
    call :print_i18n I18N_openclaw_usage
    echo.
    exit /b 0
)

call :print_i18n I18N_openclaw_running
echo.

if defined NO_ONBOARD (
    powershell -NoProfile -ExecutionPolicy Bypass -Command ^
        "$ErrorActionPreference = 'Stop'; [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12; $script = Invoke-RestMethod -UseBasicParsing 'https://openclaw.ai/install.ps1'; if ([string]::IsNullOrWhiteSpace($script)) { throw 'Empty installer response' }; & ([scriptblock]::Create($script)) -NoOnboard; if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE }"
) else (
    powershell -NoProfile -ExecutionPolicy Bypass -Command ^
        "$ErrorActionPreference = 'Stop'; [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12; $script = Invoke-RestMethod -UseBasicParsing 'https://openclaw.ai/install.ps1'; if ([string]::IsNullOrWhiteSpace($script)) { throw 'Empty installer response' }; & ([scriptblock]::Create($script)); if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE }"
)

set "RC=!ERRORLEVEL!"
if !RC! neq 0 (
    echo.
    call :print_i18n I18N_openclaw_failed
    exit /b !RC!
)

echo.
call :print_i18n I18N_openclaw_installed_verify
exit /b 0

:print_i18n
set "MSG="
for /f delims^=^ eol^= %%M in ("!%~1!") do set "MSG=%%M"
echo(!MSG!
exit /b 0
