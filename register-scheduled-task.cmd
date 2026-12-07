@echo off
setlocal EnableExtensions EnableDelayedExpansion
chcp 65001 >nul 2>&1

set "SCRIPT=%~dp0maintain-dev-workstation.cmd"
set "SCRIPT_DIR=%~dp0"
set "TASK_NAME=DevWorkstationMaintenance"
set "PROJECT_LANGUAGE="
set "DRY_RUN=0"
set "SHOW_HELP=0"
set "ARG_ERROR="

:parse_args
set "ARG=%~1"
if not defined ARG goto :args_done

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
if /i "!ARG!"=="--dry-run" (
    set "DRY_RUN=1"
    shift
    goto :parse_args
)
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
    call :print_i18n I18N_register_usage
    echo.
    call :print_i18n I18N_register_opt_dry_run
    call :print_i18n I18N_register_opt_language
    call :print_i18n I18N_register_opt_help
    echo.
    exit /b 0
)

if "!DRY_RUN!"=="1" (
    call :print_i18n I18N_register_dry_run
    exit /b 0
)

net session >nul 2>&1
if !ERRORLEVEL! neq 0 (
    call :print_i18n I18N_register_need_admin
    exit /b 1
)

schtasks /Create /TN "%TASK_NAME%" /TR "\"%SCRIPT%\"" /SC MONTHLY /D 1 /ST 09:00 /RL HIGHEST /F

if !ERRORLEVEL! neq 0 (
    call :print_i18n I18N_register_failed
    exit /b 1
)

call :print_i18n I18N_register_created
call :print_i18n I18N_register_run_manual
exit /b 0

:print_i18n
set "MSG="
for /f delims^=^ eol^= %%M in ("!%~1!") do set "MSG=%%M"
echo(!MSG!
exit /b 0
