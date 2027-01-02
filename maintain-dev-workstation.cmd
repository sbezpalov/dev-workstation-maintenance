@echo off
setlocal EnableExtensions EnableDelayedExpansion
chcp 65001 >nul 2>&1

:: ============================================================================
::  Dev Workstation Maintenance — Windows 11
::  Runtime: cmd.exe + winget (built-in on Win11)
::  Optional: node/npm, python/pip (post-update global packages)
:: ============================================================================

set "SCRIPT_DIR=%~dp0"
set "SESSION_BASE_PATH=!PATH!"
set "CONFIG_FILE=%SCRIPT_DIR%config\packages.list"
set "OPTIONAL_FILE=%SCRIPT_DIR%config\optional.ini"
set "PROJECT_FILE=%SCRIPT_DIR%config\project.ini"
set "VERSION_FILE=%SCRIPT_DIR%VERSION"
set "LOG_DIR=%SCRIPT_DIR%logs"
set "WINGET_SCOPE=machine"
set "WINGET_SCOPE_CLI=0"
set "WINGET_SCOPE_ARGS="
set "PROJECT_VERSION=1.7.1"
set "TIMESTAMP="
set "LOG_FILE="

if exist "%VERSION_FILE%" (
    set /p PROJECT_VERSION=<"%VERSION_FILE%"
)
if not defined PROJECT_VERSION set "PROJECT_VERSION=1.7.1"

set "SHOW_HELP=0"
set "DRY_RUN=0"
set "AUDIT_MODE="
set "PROFILE_ACTION="
set "AUDIT_ROOT="
set "AUDIT_DOCS="
set "AUDIT_FETCH="
set "AUDIT_CHECK_REMOTES="
set "AUDIT_CHECK_TOOLS="
set "AUDIT_JSON="
set "AUDIT_STRICT="
set "MAINTENANCE_ONLY="
set "SKIP_NPM=0"
set "SKIP_PIP=0"
set "SKIP_WINGET=0"
set "PKG_OK=0"
set "PKG_FAIL=0"
set "PKG_SKIP=0"
set "RUN_ERRORS=0"
set "ARG_ERROR="
set "OPENCLAW_ONBOARD=0"
set "OPENCLAW_INSTALL_METHOD=installer"
set "OPENCLAW_INSTALL_METHOD_CLI=0"
set "OPENROUTER_CLI_PACKAGE=@openrouter/cli"
set "OPENROUTER_API_KEY="
set "PROJECT_LANGUAGE="
call :init_optional_defaults

:parse_args
set "ARG=%~1"
if not defined ARG goto :args_done

if /i "!ARG!"=="-h" (
    set "SHOW_HELP=1"
    goto :continue_args
)
if /i "!ARG!"=="--help" (
    set "SHOW_HELP=1"
    goto :continue_args
)
if /i "!ARG!"=="/?" (
    set "SHOW_HELP=1"
    goto :continue_args
)
if /i "!ARG!"=="--dry-run" (
    set "DRY_RUN=1"
    goto :continue_args
)
if /i "!ARG!"=="--audit" (
    set "AUDIT_MODE=1"
    goto :continue_args
)
if /i "!ARG!"=="--root" goto :read_audit_root
if /i "!ARG!"=="--profile" goto :read_profile
if /i "!ARG!"=="--fetch" (
    set "AUDIT_FETCH= -Fetch"
    goto :continue_args
)
if /i "!ARG!"=="--check-remotes" (
    set "AUDIT_CHECK_REMOTES= -CheckRemotes"
    goto :continue_args
)
if /i "!ARG!"=="--check-tools" (
    set "AUDIT_CHECK_TOOLS= -CheckTools"
    goto :continue_args
)
if /i "!ARG!"=="--docs" (
    set "AUDIT_DOCS= -Docs"
    goto :continue_args
)
if /i "!ARG!"=="--json" (
    set "AUDIT_JSON= -Json"
    goto :continue_args
)
if /i "!ARG!"=="--strict" (
    set "AUDIT_STRICT= -Strict"
    goto :continue_args
)
if /i "!ARG!"=="--language" goto :read_language
if /i "!ARG:~0,11!"=="--language=" (
    set "PROJECT_LANGUAGE=!ARG:~11!"
    goto :continue_args
)
set "MAINTENANCE_ONLY=1"
if /i "!ARG!"=="--skip-npm" (
    set "SKIP_NPM=1"
    goto :continue_args
)
if /i "!ARG!"=="--skip-pip" (
    set "SKIP_PIP=1"
    goto :continue_args
)
if /i "!ARG!"=="--skip-winget" (
    set "SKIP_WINGET=1"
    goto :continue_args
)
if /i "!ARG!"=="--with-openclaw" (
    set "INSTALL_OPENCLAW=1"
    goto :continue_args
)
if /i "!ARG!"=="--with-openrouter" (
    set "INSTALL_OPENROUTER=1"
    goto :continue_args
)
if /i "!ARG!"=="--with-cursor" (
    set "INSTALL_CURSOR=1"
    goto :continue_args
)
if /i "!ARG!"=="--with-antigravity" (
    set "INSTALL_ANTIGRAVITY=1"
    goto :continue_args
)
if /i "!ARG!"=="--with-antigravity-cli" (
    set "INSTALL_ANTIGRAVITY_CLI=1"
    goto :continue_args
)
if /i "!ARG!"=="--with-antigravity-ide" (
    set "INSTALL_ANTIGRAVITY_IDE=1"
    goto :continue_args
)
if /i "!ARG!"=="--with-claude" (
    set "INSTALL_CLAUDE_DESKTOP=1"
    goto :continue_args
)
if /i "!ARG!"=="--with-claude-code" (
    set "INSTALL_CLAUDE_CODE=1"
    goto :continue_args
)
if /i "!ARG!"=="--with-chatgpt" (
    set "INSTALL_CHATGPT=1"
    goto :continue_args
)
if /i "!ARG!"=="--with-codex-cli" (
    set "INSTALL_CODEX_CLI=1"
    goto :continue_args
)
if /i "!ARG!"=="--with-codex" (
    set "INSTALL_CHATGPT=1"
    set "INSTALL_CODEX_CLI=1"
    goto :continue_args
)
if /i "!ARG!"=="--with-kimi" (
    set "INSTALL_KIMI_DESKTOP=1"
    set "INSTALL_KIMI_CLI=1"
    goto :continue_args
)
if /i "!ARG!"=="--with-gemini-cli" (
    set "INSTALL_GEMINI_CLI=1"
    goto :continue_args
)
if /i "!ARG!"=="--with-deepseek-harness" (
    set "INSTALL_DEEPSEEK_HARNESS=1"
    goto :continue_args
)
if /i "!ARG!"=="--with-devin" (
    set "INSTALL_DEVIN_DESKTOP=1"
    set "INSTALL_DEVIN_CLI=1"
    goto :continue_args
)
if /i "!ARG!"=="--with-copilot-cli" (
    set "INSTALL_COPILOT_CLI=1"
    goto :continue_args
)
if /i "!ARG!"=="--with-windsurf" (
    set "INSTALL_WINDSURF=1"
    goto :continue_args
)
if /i "!ARG!"=="--with-opencode" (
    set "INSTALL_OPENCODE_DESKTOP=1"
    set "INSTALL_OPENCODE_CLI=1"
    goto :continue_args
)
if /i "!ARG!"=="--with-aide" (
    set "INSTALL_AIDE=1"
    goto :continue_args
)
if /i "!ARG!"=="--with-perplexity" (
    set "INSTALL_PERPLEXITY=1"
    goto :continue_args
)
if /i "!ARG!"=="--with-perplexity-comet" (
    set "INSTALL_PERPLEXITY_COMET=1"
    goto :continue_args
)
if /i "!ARG!"=="--with-ai-apps" (
    call :enable_all_ai_apps
    goto :continue_args
)
if /i "!ARG!"=="--openclaw-onboard" (
    set "OPENCLAW_ONBOARD=1"
    goto :continue_args
)
if /i "!ARG!"=="--openclaw-npm" (
    set "OPENCLAW_INSTALL_METHOD=npm"
    set "OPENCLAW_INSTALL_METHOD_CLI=1"
    goto :continue_args
)
if /i "!ARG!"=="--openrouter-key" goto :read_openrouter_key
if /i "!ARG:~0,17!"=="--openrouter-key=" goto :read_openrouter_key_eq
if /i "!ARG!"=="--scope" (
    if "%~2"=="" (
        set "ARG_ERROR=--scope requires a value"
        goto :args_done
    )
    shift
    set "WINGET_SCOPE=%~2"
    set "WINGET_SCOPE_CLI=1"
    goto :continue_args
)
if /i "!ARG:~0,8!"=="--scope=" (
    set "WINGET_SCOPE=!ARG:~8!"
    set "WINGET_SCOPE_CLI=1"
    goto :continue_args
)

set "ARG_ERROR=Unknown option: !ARG!"
goto :args_done

:read_language
if "%~2"=="" (
    set "ARG_ERROR=--language requires a value"
    goto :args_done
)
set "PROJECT_LANGUAGE=%~2"
shift
goto :continue_args

:read_profile
if defined PROFILE_ACTION (
    set "ARG_ERROR=Duplicate --profile"
    goto :args_done
)
set "REQUESTED_ACTION=%~2"
for %%A in (save show check update) do if /i "!REQUESTED_ACTION!"=="%%A" set "PROFILE_ACTION=%%A"
if not defined PROFILE_ACTION (
    set "ARG_ERROR=--profile requires save, show, check or update"
    goto :args_done
)
shift
goto :continue_args

:read_audit_root
if defined AUDIT_ROOT (
    set "ARG_ERROR=Duplicate --root"
    goto :args_done
)
:: Preserve literal exclamation marks and never re-parse the path with CALL.
setlocal DisableDelayedExpansion
set "AUDIT_ROOT=%~2"
setlocal EnableDelayedExpansion
if not defined AUDIT_ROOT set "ARG_ERROR=--root requires a directory"
if "!AUDIT_ROOT:~0,2!"=="--" set "ARG_ERROR=--root requires a directory"
if defined ARG_ERROR goto :args_done
if "!AUDIT_ROOT:~-1!"=="\" set "AUDIT_ROOT=!AUDIT_ROOT!."
shift
goto :continue_args

:read_openrouter_key
if "%~2"=="" (
    set "ARG_ERROR=--openrouter-key requires a value"
    goto :args_done
)
setlocal DisableDelayedExpansion
set "RAW_KEY=%~2"
set "SAFE_KEY=%RAW_KEY:^=^^%"
set "SAFE_KEY=%SAFE_KEY:!=^!%"
if defined SAFE_KEY (
    for /f delims^=^ eol^= %%K in ("%SAFE_KEY%") do (
        endlocal
        set "OPENROUTER_API_KEY=%%K"
    )
) else (
    endlocal
    set "OPENROUTER_API_KEY="
)
set "INSTALL_OPENROUTER=1"
shift
goto :continue_args

:read_openrouter_key_eq
setlocal DisableDelayedExpansion
set "RAW_ARG=%~1"
set "RAW_KEY=%RAW_ARG:~17%"
set "SAFE_KEY=%RAW_KEY:^=^^%"
set "SAFE_KEY=%SAFE_KEY:!=^!%"
if defined SAFE_KEY (
    for /f delims^=^ eol^= %%K in ("%SAFE_KEY%") do (
        endlocal
        set "OPENROUTER_API_KEY=%%K"
    )
) else (
    endlocal
    set "OPENROUTER_API_KEY="
)
set "INSTALL_OPENROUTER=1"
goto :continue_args

:continue_args
shift
goto :parse_args

:args_done
set "AUDIT_FLAGS=!AUDIT_DOCS!!AUDIT_STRICT!!AUDIT_FETCH!!AUDIT_CHECK_REMOTES!!AUDIT_CHECK_TOOLS!"
if not defined AUDIT_MODE if defined AUDIT_FLAGS set "ARG_ERROR=--docs, --strict, --fetch, --check-remotes and --check-tools require --audit"
if not defined AUDIT_MODE if not defined PROFILE_ACTION if defined AUDIT_ROOT set "ARG_ERROR=--root requires --audit or --profile"
if not defined AUDIT_MODE if not defined PROFILE_ACTION if defined AUDIT_JSON set "ARG_ERROR=--json requires --audit or --profile"
if defined PROFILE_ACTION if defined AUDIT_MODE set "ARG_ERROR=--audit and --profile are separate modes"
if defined PROFILE_ACTION if defined MAINTENANCE_ONLY set "ARG_ERROR=--profile cannot be combined with maintenance options"
if "!PROFILE_ACTION!"=="show" if defined AUDIT_ROOT set "ARG_ERROR=--profile show does not use --root"
set "AUDIT_FLAGS=!AUDIT_FLAGS!!AUDIT_JSON!"
if defined AUDIT_MODE if defined MAINTENANCE_ONLY set "ARG_ERROR=--audit cannot be combined with maintenance options"
if defined PROJECT_LANGUAGE (
    set "LANGUAGE_VALID=0"
    for %%L in (en ru auto) do if /i "!PROJECT_LANGUAGE!"=="%%L" set "LANGUAGE_VALID=1"
    if "!LANGUAGE_VALID!"=="0" set "ARG_ERROR=Invalid language: !PROJECT_LANGUAGE! (expected en, ru, or auto)"
)

if defined ARG_ERROR (
    echo([error] !ARG_ERROR!
    exit /b 2
)

:: Isolate private profiles and audits before logging, package configuration and UAC.
set "READ_MODE="
if defined AUDIT_MODE set "READ_MODE=audit-workspace.ps1"
if defined PROFILE_ACTION set "READ_MODE=developer-profile.ps1"
if defined READ_MODE if "!SHOW_HELP!"=="0" (
    if not defined AUDIT_ROOT set "AUDIT_ROOT=!SCRIPT_DIR!.."
    if defined PROFILE_ACTION set "AUDIT_FLAGS=!AUDIT_FLAGS! -Action !PROFILE_ACTION!"
    if "!DRY_RUN!"=="1" set "AUDIT_FLAGS=!AUDIT_FLAGS! -DryRun"
    if defined PROJECT_LANGUAGE set "AUDIT_FLAGS=!AUDIT_FLAGS! -Language !PROJECT_LANGUAGE!"
    "!SystemRoot!\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "!SCRIPT_DIR!!READ_MODE!" -Root "!AUDIT_ROOT!" !AUDIT_FLAGS!
    exit /b !ERRORLEVEL!
)

call "%SCRIPT_DIR%lib\i18n.cmd" init
if !ERRORLEVEL! neq 0 (
    echo([error] Failed to initialize localization.
    exit /b 1
)

if "!SHOW_HELP!"=="1" goto :usage

call :init_logging
call :load_project_config

call :log "============================================================"
call :log "!I18N_maintain_started!"
call :log "!I18N_maintain_version!"
call :log "!I18N_maintain_log!"
if "%DRY_RUN%"=="1" call :log "!I18N_maintain_dry_run!"
call :log "============================================================"

call :load_optional_config
call :compute_optional_requirements
call :init_winget_scope || exit /b 2
call :check_prerequisites || exit /b 1
call :refresh_path

if "%SKIP_WINGET%"=="0" call :run_winget_maintenance
if !PKG_FAIL! gtr 0 set /a RUN_ERRORS+=PKG_FAIL
if "%SKIP_PIP%"=="0" call :run_pip_maintenance
if "%SKIP_NPM%"=="0" call :run_npm_maintenance
if "!NEED_OPTIONAL!"=="1" call :run_optional_ai
if "!NEED_OPTIONAL_APPS!"=="1" call :run_optional_apps
if "!NEED_OPTIONAL_CLI!"=="1" call :run_optional_cli
call :run_health_checks
call :print_summary

call :log "============================================================"
call :log "!I18N_maintain_finished!"
call :log "============================================================"
call :log ""
call :log "!I18N_maintain_done!"
if !RUN_ERRORS! gtr 0 exit /b 1
exit /b 0

:usage
echo.
echo !I18N_maintain_usage_title!
echo.
echo !I18N_maintain_usage_opt_dry_run!
echo !I18N_maintain_usage_opt_audit!
echo !I18N_maintain_usage_opt_profile!
echo !I18N_maintain_usage_opt_fetch!
echo !I18N_maintain_usage_opt_check_remotes!
echo !I18N_maintain_usage_opt_check_tools!
echo !I18N_maintain_usage_opt_root!
echo !I18N_maintain_usage_opt_docs!
echo !I18N_maintain_usage_opt_json!
echo !I18N_maintain_usage_opt_strict!
echo !I18N_maintain_usage_opt_skip_npm!
echo !I18N_maintain_usage_opt_skip_pip!
echo !I18N_maintain_usage_opt_skip_winget!
echo !I18N_maintain_usage_opt_openclaw!
echo !I18N_maintain_usage_opt_openclaw_onboard!
echo !I18N_maintain_usage_opt_openclaw_npm!
echo !I18N_maintain_usage_opt_openrouter!
echo !I18N_maintain_usage_opt_cursor!
echo !I18N_maintain_usage_opt_antigravity!
echo !I18N_maintain_usage_opt_antigravity_cli!
echo !I18N_maintain_usage_opt_antigravity_ide!
echo !I18N_maintain_usage_opt_claude!
echo !I18N_maintain_usage_opt_claude_code!
echo !I18N_maintain_usage_opt_chatgpt!
echo !I18N_maintain_usage_opt_codex_cli!
echo !I18N_maintain_usage_opt_codex!
echo !I18N_maintain_usage_opt_kimi!
echo !I18N_maintain_usage_opt_gemini_cli!
echo !I18N_maintain_usage_opt_deepseek_harness!
echo !I18N_maintain_usage_opt_devin!
echo !I18N_maintain_usage_opt_copilot_cli!
echo !I18N_maintain_usage_opt_windsurf!
echo !I18N_maintain_usage_opt_opencode!
echo !I18N_maintain_usage_opt_aide!
echo !I18N_maintain_usage_opt_perplexity!
echo !I18N_maintain_usage_opt_perplexity_comet!
echo !I18N_maintain_usage_opt_ai_apps!
echo !I18N_maintain_usage_opt_openrouter_key!
echo !I18N_maintain_usage_opt_language!
echo !I18N_maintain_usage_opt_scope!
echo !I18N_maintain_usage_opt_help!
echo.
echo !I18N_maintain_usage_config_hint!
echo.
exit /b 0

:: ---------------------------------------------------------------------------
:check_prerequisites
call :log "!I18N_maintain_check_prereq!"

if "!SKIP_WINGET!"=="0" goto :check_winget_required
if "!NEED_OPTIONAL_APPS!"=="1" goto :check_winget_required
call :log "!I18N_maintain_winget_prereq_skipped!"
goto :check_config_required

:check_winget_required
where winget >nul 2>&1
if !ERRORLEVEL! neq 0 (
    call :log "!I18N_maintain_winget_missing!"
    call :print_i18n I18N_maintain_winget_missing_echo
    exit /b 1
)

for /f "delims=" %%v in ('winget --version 2^>nul') do set "WINGET_VER=%%v"
call :log "[ok] winget version: !WINGET_VER!"

:check_config_required
if "!SKIP_WINGET!"=="1" exit /b 0
if not exist "%CONFIG_FILE%" (
    call :log "!I18N_maintain_config_missing!"
    exit /b 1
)
call :log "!I18N_maintain_config_ok!"
exit /b 0

:: ---------------------------------------------------------------------------
:init_logging
if not exist "%LOG_DIR%" mkdir "%LOG_DIR%" >nul 2>&1
for /f %%i in ('powershell -NoProfile -Command "Get-Date -Format 'yyyyMMdd_HHmmss'" 2^>nul') do set "TIMESTAMP=%%i"
if not defined TIMESTAMP (
    for /f "tokens=2 delims==" %%i in ('wmic os get localdatetime /value 2^>nul') do set "dt=%%i"
    if defined dt set "TIMESTAMP=!dt:~0,8!_!dt:~8,6!"
)
if not defined TIMESTAMP (
    set "TIMESTAMP=%DATE:~-4%%DATE:~3,2%%DATE:~0,2%_%TIME:~0,2%%TIME:~3,2%%TIME:~6,2%"
    set "TIMESTAMP=!TIMESTAMP: =0!"
    set "TIMESTAMP=!TIMESTAMP:/=-!"
    set "TIMESTAMP=!TIMESTAMP::=-!"
    set "TIMESTAMP=!TIMESTAMP:.=-!"
)
set "LOG_FILE=%LOG_DIR%\maintain_%TIMESTAMP%.log"
set "LOG_SEQ=1"
:ensure_unique_log
if exist "!LOG_FILE!" (
    set "LOG_FILE=%LOG_DIR%\maintain_%TIMESTAMP%_!LOG_SEQ!.log"
    set /a LOG_SEQ+=1
    goto :ensure_unique_log
)
exit /b 0

:: ---------------------------------------------------------------------------
:init_optional_defaults
set "INSTALL_OPENCLAW=0"
set "INSTALL_OPENROUTER=0"
if exist "%SCRIPT_DIR%config\optional-apps.list" (
    for /f "usebackq tokens=1 delims=|" %%a in ("%SCRIPT_DIR%config\optional-apps.list") do (
        set "OPTIONAL_FLAG=%%a"
        if not "!OPTIONAL_FLAG:~0,1!"=="#" if not "%%a"=="" set "%%a=0"
    )
)
if exist "%SCRIPT_DIR%config\optional-cli.list" (
    for /f "usebackq tokens=1 delims=|" %%a in ("%SCRIPT_DIR%config\optional-cli.list") do (
        set "OPTIONAL_FLAG=%%a"
        if not "!OPTIONAL_FLAG:~0,1!"=="#" if not "%%a"=="" set "%%a=0"
    )
)
exit /b 0

:: ---------------------------------------------------------------------------
:load_project_config
if not exist "%PROJECT_FILE%" exit /b 0

for /f "usebackq eol=# tokens=1,* delims==" %%a in ("%PROJECT_FILE%") do (
    set "KEY=%%a"
    set "VAL=%%b"
    if defined KEY (
        for /f "tokens=1" %%K in ("!KEY!") do set "KEY=%%K"
        if defined VAL (
            for /f "tokens=1 delims=#" %%V in ("!VAL!") do set "VAL=%%V"
            set "VAL=!VAL: =!"
        )
        if /i "!KEY!"=="WINGET_SCOPE" if not "!WINGET_SCOPE_CLI!"=="1" set "WINGET_SCOPE=!VAL!"
        if /i "!KEY!"=="VERSION" if defined VAL set "PROJECT_VERSION=!VAL!"
    )
)
exit /b 0

:: ---------------------------------------------------------------------------
:init_winget_scope
set "WINGET_SCOPE_ARGS="
set "SCOPE_VALID=0"
for %%S in (machine user auto) do if /i "!WINGET_SCOPE!"=="%%S" set "SCOPE_VALID=1"
if "!SCOPE_VALID!"=="0" (
    call :log "!I18N_maintain_winget_scope_invalid!"
    exit /b 2
)
if /i "!WINGET_SCOPE!"=="machine" set "WINGET_SCOPE_ARGS=--scope machine"
if /i "!WINGET_SCOPE!"=="user" set "WINGET_SCOPE_ARGS=--scope user"
if /i "!WINGET_SCOPE!"=="auto" set "WINGET_SCOPE=auto"
if "!WINGET_SCOPE!"=="" set "WINGET_SCOPE=machine" & set "WINGET_SCOPE_ARGS=--scope machine"
call :log "!I18N_maintain_winget_scope!"
if /i "!WINGET_SCOPE!"=="machine" (
    net session >nul 2>&1
    if !ERRORLEVEL! neq 0 call :log "!I18N_maintain_winget_scope_admin!"
)
exit /b 0

:: ---------------------------------------------------------------------------
:load_optional_config
if not exist "%OPTIONAL_FILE%" exit /b 0

for /f "usebackq eol=# tokens=1,* delims==" %%a in ("%OPTIONAL_FILE%") do (
    set "KEY=%%a"
    set "VAL=%%b"
    if defined KEY (
        for /f "tokens=1" %%K in ("!KEY!") do set "KEY=%%K"
        if defined VAL (
            for /f "tokens=1 delims=#" %%V in ("!VAL!") do set "VAL=%%V"
            set "VAL=!VAL: =!"
        )
        if /i "!KEY:~0,8!"=="INSTALL_" (
            call set "CURRENT_OPTIONAL_VALUE=%%!KEY!%%"
            if not "!CURRENT_OPTIONAL_VALUE!"=="1" set "!KEY!=!VAL!"
        )
        if /i "!KEY!"=="OPENCLAW_ONBOARD" if "!OPENCLAW_ONBOARD!"=="0" set "OPENCLAW_ONBOARD=!VAL!"
        if /i "!KEY!"=="OPENCLAW_INSTALL_METHOD" if not "!OPENCLAW_INSTALL_METHOD_CLI!"=="1" set "OPENCLAW_INSTALL_METHOD=!VAL!"
        if /i "!KEY!"=="OPENROUTER_CLI_PACKAGE" set "OPENROUTER_CLI_PACKAGE=!VAL!"
    )
)
exit /b 0

:: ---------------------------------------------------------------------------
:run_optional_ai
call "%SCRIPT_DIR%lib\optional-ai.cmd" install
if !ERRORLEVEL! neq 0 set /a RUN_ERRORS+=1
exit /b 0

:: ---------------------------------------------------------------------------
:run_optional_apps
call "%SCRIPT_DIR%lib\optional-apps.cmd" install
if !ERRORLEVEL! neq 0 set /a RUN_ERRORS+=1
call :refresh_path
exit /b 0

:: ---------------------------------------------------------------------------
:run_optional_cli
call "%SCRIPT_DIR%lib\optional-cli.cmd" install
if !ERRORLEVEL! neq 0 set /a RUN_ERRORS+=1
call :refresh_path
exit /b 0

:: ---------------------------------------------------------------------------
:enable_all_ai_apps
for /f "usebackq tokens=1 delims=|" %%a in ("%SCRIPT_DIR%config\optional-apps.list") do (
    set "OPTIONAL_FLAG=%%a"
    if not "!OPTIONAL_FLAG:~0,1!"=="#" if not "%%a"=="" set "%%a=1"
)
for /f "usebackq tokens=1 delims=|" %%a in ("%SCRIPT_DIR%config\optional-cli.list") do (
    set "OPTIONAL_FLAG=%%a"
    if not "!OPTIONAL_FLAG:~0,1!"=="#" if not "%%a"=="" set "%%a=1"
)
exit /b 0

:: ---------------------------------------------------------------------------
:compute_optional_requirements
set "NEED_OPTIONAL=0"
if "!INSTALL_OPENCLAW!"=="1" set "NEED_OPTIONAL=1"
if "!INSTALL_OPENROUTER!"=="1" set "NEED_OPTIONAL=1"
set "NEED_OPTIONAL_APPS=0"
for /f "usebackq tokens=1 delims=|" %%a in ("%SCRIPT_DIR%config\optional-apps.list") do call :mark_optional_enabled "%%a" NEED_OPTIONAL_APPS
set "NEED_OPTIONAL_CLI=0"
for /f "usebackq tokens=1 delims=|" %%a in ("%SCRIPT_DIR%config\optional-cli.list") do call :mark_optional_enabled "%%a" NEED_OPTIONAL_CLI
exit /b 0

:mark_optional_enabled
set "OPTIONAL_FLAG=%~1"
if "%OPTIONAL_FLAG%"=="" exit /b 0
if "%OPTIONAL_FLAG:~0,1%"=="#" exit /b 0
call set "OPTIONAL_ENABLED=%%%OPTIONAL_FLAG%%%"
if "%OPTIONAL_ENABLED%"=="1" set "%~2=1"
exit /b 0

:: ---------------------------------------------------------------------------
:refresh_path
call :log "!I18N_maintain_path_refresh!"

set "MERGED_PATH="
where powershell >nul 2>&1
if !ERRORLEVEL! == 0 (
    for /f delims^=^ eol^= %%P in ('powershell -NoProfile -Command "$seen = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase); $out = New-Object 'System.Collections.Generic.List[string]'; foreach ($src in @([Environment]::GetEnvironmentVariable('Path', 'Machine'), [Environment]::GetEnvironmentVariable('Path', 'User'), $env:SESSION_BASE_PATH)) { if (-not $src) { continue }; foreach ($part in ($src -split ';')) { $p = $part.Trim(); if (-not $p) { continue }; $p = [Environment]::ExpandEnvironmentVariables($p); $key = $p.TrimEnd('\'); if ($seen.Add($key)) { [void]$out.Add($p) } } }; [Console]::Out.Write(($out -join ';'))" 2^>nul') do set "MERGED_PATH=%%P"
)

if defined MERGED_PATH (
    set "PATH=!MERGED_PATH!"
    exit /b 0
)

set "SYSPATH="
set "USERPATH="
set "SESSIONPATH=!SESSION_BASE_PATH!"

for /f "tokens=2*" %%a in ('reg query "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Environment" /v Path 2^>nul') do set "SYSPATH=%%b"
for /f "tokens=2*" %%a in ('reg query "HKCU\Environment" /v Path 2^>nul') do set "USERPATH=%%b"

set "MERGED_PATH=!SYSPATH!"
if defined USERPATH (
    if defined MERGED_PATH (
        set "MERGED_PATH=!MERGED_PATH!;!USERPATH!"
    ) else (
        set "MERGED_PATH=!USERPATH!"
    )
)
if defined SESSIONPATH (
    if defined MERGED_PATH (
        set "MERGED_PATH=!MERGED_PATH!;!SESSIONPATH!"
    ) else (
        set "MERGED_PATH=!SESSIONPATH!"
    )
)
if defined MERGED_PATH set "PATH=!MERGED_PATH!"
exit /b 0

:: ---------------------------------------------------------------------------
:run_winget_maintenance
call :log ""
call :log "!I18N_maintain_winget_processing!"

set "PKG_OK=0"
set "PKG_FAIL=0"
set "PKG_SKIP=0"

for /f "usebackq tokens=1-4 delims=|" %%a in ("%CONFIG_FILE%") do (
    set "LINE=%%a"
    if not "!LINE:~0,1!"=="#" if not "%%a"=="" (
        call :process_package "%%a" "%%b" "%%c" "%%d"
    )
)
exit /b 0

:process_package
set "ACTION=%~1"
set "PKG_ID=%~2"
set "PKG_NAME=%~3"
set "PKG_PROBE=%~4"

if "%ACTION%"=="" exit /b 0
if "%PKG_ID%"=="" exit /b 0

if /i "%ACTION%"=="ensure" (
    if not "%PKG_PROBE%"=="" (
        call :probe_tool_ok "%PKG_PROBE%"
        if "!PROBE_OK!"=="1" (
            call :log ""
            call :log "!I18N_maintain_winget_ensure_skip!"
            set /a PKG_SKIP+=1
            exit /b 0
        )
    )
    set "ACTION=install"
)

call :log ""
call :log "!I18N_maintain_winget_package!"

if "%DRY_RUN%"=="1" (
    call :log "!I18N_maintain_winget_dry_run!"
    set /a PKG_SKIP+=1
    exit /b 0
)

set "WG_UP_TO_DATE=0"
if /i "%ACTION%"=="upgrade" (
    call :winget_do upgrade "%PKG_ID%"
) else if /i "%ACTION%"=="install" (
    call :winget_do install "%PKG_ID%"
) else (
    call :log_i18n I18N_maintain_winget_unknown
    set /a PKG_SKIP+=1
    exit /b 0
)

if !ERRORLEVEL! neq 0 (
    call :log "!I18N_maintain_winget_warn!"
    set /a PKG_FAIL+=1
) else if "!WG_UP_TO_DATE!"=="1" (
    call :log "!I18N_maintain_winget_up_to_date!"
    set /a PKG_OK+=1
) else (
    call :log "!I18N_maintain_winget_ok!"
    set /a PKG_OK+=1
)

call :refresh_path
exit /b 0

:: winget install/upgrade with preferred scope; fallback without --scope if needed.
:winget_do
set "WG_ACTION=%~1"
set "WG_ID=%~2"
set "WG_UP_TO_DATE=0"
if /i "%WG_ACTION%"=="upgrade" (
    winget upgrade --id "%WG_ID%" --exact !WINGET_SCOPE_ARGS! --accept-source-agreements --accept-package-agreements --disable-interactivity >> "%LOG_FILE%" 2>&1
) else (
    winget install --id "%WG_ID%" --exact !WINGET_SCOPE_ARGS! --accept-source-agreements --accept-package-agreements --disable-interactivity >> "%LOG_FILE%" 2>&1
)
set "WG_RC=!ERRORLEVEL!"
if !WG_RC! == 0 exit /b 0
if "!WG_RC!"=="-1978335189" set "WG_UP_TO_DATE=1" & exit /b 0
if "!WG_RC!"=="-1978335135" set "WG_UP_TO_DATE=1" & exit /b 0
if "!WINGET_SCOPE_ARGS!"=="" exit /b !WG_RC!
call :log "!I18N_maintain_winget_scope_fallback!"
if /i "%WG_ACTION%"=="upgrade" (
    winget upgrade --id "%WG_ID%" --exact --accept-source-agreements --accept-package-agreements --disable-interactivity >> "%LOG_FILE%" 2>&1
) else (
    winget install --id "%WG_ID%" --exact --accept-source-agreements --accept-package-agreements --disable-interactivity >> "%LOG_FILE%" 2>&1
)
set "WG_RC=!ERRORLEVEL!"
if !WG_RC! == 0 exit /b 0
if "!WG_RC!"=="-1978335189" set "WG_UP_TO_DATE=1" & exit /b 0
if "!WG_RC!"=="-1978335135" set "WG_UP_TO_DATE=1" & exit /b 0
exit /b !WG_RC!

:: Probe must exist and actually run (avoids WindowsApps store stubs).
:probe_tool_ok
set "PROBE_OK=0"
set "PROBE_NAME=%~1"
if "%PROBE_NAME%"=="" exit /b 0
where %PROBE_NAME% >nul 2>&1
if !ERRORLEVEL! neq 0 exit /b 0
if /i "%PROBE_NAME%"=="py" (
    py -3 -c "import sys" >nul 2>&1
    if !ERRORLEVEL! == 0 set "PROBE_OK=1"
    exit /b 0
)
if /i "%PROBE_NAME%"=="php" (
    php -v >nul 2>&1
    if !ERRORLEVEL! == 0 set "PROBE_OK=1"
    exit /b 0
)
if /i "%PROBE_NAME%"=="python" (
    call :resolve_python
    if "!PYTHON_OK!"=="1" set "PROBE_OK=1"
    exit /b 0
)
set "PROBE_OK=1"
exit /b 0

:: ---------------------------------------------------------------------------
:run_npm_maintenance
call :log ""
call :log "!I18N_maintain_npm_check!"

where node >nul 2>&1
if !ERRORLEVEL! neq 0 (
    call :log "!I18N_maintain_npm_skip!"
    exit /b 0
)

where npm.cmd >nul 2>&1
if !ERRORLEVEL! neq 0 (
    call :log "!I18N_maintain_npm_cli_broken!"
    exit /b 0
)
call npm.cmd --version >nul 2>&1
if !ERRORLEVEL! neq 0 (
    call :log "!I18N_maintain_npm_cli_broken!"
    exit /b 0
)

for /f "delims=" %%v in ('node --version 2^>nul') do call :log "[info] node %%v"
for /f "delims=" %%v in ('npm.cmd --version 2^>nul') do call :log "[info] npm %%v"

if "%DRY_RUN%"=="1" (
    call :log "!I18N_maintain_npm_dry1!"
    call :log "!I18N_maintain_npm_dry2!"
    call :log "!I18N_maintain_npm_dry3!"
    exit /b 0
)

call :log "!I18N_maintain_npm_update_self!"
call npm.cmd install -g npm@latest >> "%LOG_FILE%" 2>&1
if !ERRORLEVEL! neq 0 call :log "!I18N_maintain_npm_update_self_warn!"

call :log "!I18N_maintain_npm_update_global!"
call npm.cmd update -g >> "%LOG_FILE%" 2>&1
if !ERRORLEVEL! neq 0 call :log "!I18N_maintain_npm_update_global_warn!"

call :log "!I18N_maintain_npm_doctor!"
call npm.cmd doctor >> "%LOG_FILE%" 2>&1
if !ERRORLEVEL! neq 0 (
    call :log "!I18N_maintain_npm_doctor_warn!"
) else (
    call :log "!I18N_maintain_npm_doctor_ok!"
)
exit /b 0

:: ---------------------------------------------------------------------------
:run_pip_maintenance
call :log ""
call :log "!I18N_maintain_pip_check!"

call :resolve_python
if "!PYTHON_OK!"=="0" (
    call :log "!I18N_maintain_pip_skip!"
    exit /b 0
)

call :pip_cmd -m pip --version >nul 2>&1
if !ERRORLEVEL! neq 0 (
    call :log "!I18N_maintain_pip_missing!"
    exit /b 0
)

if "!USE_PY_LAUNCHER!"=="1" (
    for /f "delims=" %%v in ('py -3 --version 2^>nul') do call :log "[info] %%v !I18N_maintain_pip_via_py!"
    for /f "delims=" %%v in ('py -3 -m pip --version 2^>nul') do call :log "[info] %%v"
) else (
    for /f "delims=" %%v in ('"!PYTHON_EXE!" --version 2^>nul') do call :log "[info] %%v"
    for /f "delims=" %%v in ('"!PYTHON_EXE!" -m pip --version 2^>nul') do call :log "[info] %%v"
)

if "%DRY_RUN%"=="1" (
    call :log "!I18N_maintain_pip_dry1!"
    call :log "!I18N_maintain_pip_dry2!"
    call :log "!I18N_maintain_pip_dry3!"
    exit /b 0
)

call :log "!I18N_maintain_pip_upgrade!"
call :pip_cmd -m pip install --upgrade pip >> "%LOG_FILE%" 2>&1
if !ERRORLEVEL! neq 0 call :log "!I18N_maintain_pip_upgrade_warn!"

call :log "!I18N_maintain_pip_outdated!"
if "!USE_PY_LAUNCHER!"=="1" (
    for /f "tokens=1 delims==" %%p in ('py -3 -m pip list --outdated --format=freeze 2^>nul') do (
        if not "%%p"=="" call :upgrade_pip_package "%%p"
    )
) else (
    for /f "tokens=1 delims==" %%p in ('"!PYTHON_EXE!" -m pip list --outdated --format=freeze 2^>nul') do (
        if not "%%p"=="" call :upgrade_pip_package "%%p"
    )
)

call :log "!I18N_maintain_pip_check_run!"
call :pip_cmd -m pip check >> "%LOG_FILE%" 2>&1
if !ERRORLEVEL! neq 0 (
    call :log "!I18N_maintain_pip_check_warn!"
) else (
    call :log "!I18N_maintain_pip_check_ok!"
)
exit /b 0

:: Prefer py launcher (Python Install Manager); else a real python.exe outside WindowsApps stub.
:resolve_python
set "PYTHON_OK=0"
set "USE_PY_LAUNCHER=0"
set "PYTHON_EXE="

where py >nul 2>&1
if !ERRORLEVEL! == 0 (
    py -3 -c "import sys" >nul 2>&1
    if !ERRORLEVEL! == 0 (
        set "USE_PY_LAUNCHER=1"
        set "PYTHON_OK=1"
        exit /b 0
    )
)

for /f "delims=" %%P in ('where python 2^>nul') do (
    set "CAND=%%P"
    echo(!CAND!| findstr /i "\\WindowsApps\\" >nul
    if !ERRORLEVEL! neq 0 (
        "!CAND!" -c "import sys" >nul 2>&1
        if !ERRORLEVEL! == 0 (
            set "PYTHON_EXE=!CAND!"
            set "USE_PY_LAUNCHER=0"
            set "PYTHON_OK=1"
            exit /b 0
        )
    )
)
exit /b 0

:pip_cmd
if "%USE_PY_LAUNCHER%"=="1" (
    py -3 %*
) else (
    "!PYTHON_EXE!" %*
)
exit /b !ERRORLEVEL!

:upgrade_pip_package
set "PKG=%~1"
if "%PKG%"=="" exit /b 0
if "!PKG:~0,1!"=="-" exit /b 0
echo(!PKG!| findstr /r "^[A-Za-z0-9][A-Za-z0-9._-]*$" >nul 2>&1
if !ERRORLEVEL! neq 0 exit /b 0
call :log "!I18N_maintain_pip_upgrading!"
call :pip_cmd -m pip install --upgrade "%PKG%" >> "%LOG_FILE%" 2>&1
if !ERRORLEVEL! neq 0 call :log "!I18N_maintain_pip_pkg_warn!"
exit /b 0

:: ---------------------------------------------------------------------------
:run_health_checks
call :log ""
call :log "!I18N_maintain_health_title!"

call :report_python_health
call :report_pip_version
call :report_tool "node" "node --version"
call :report_tool "npm" "npm --version"
call :report_tool "git" "git --version"
call :report_tool "go" "go version"
call :report_tool "php" "php -v"
call :report_tool "pwsh" "pwsh --version"
call :report_tool "gh" "gh --version"
call :report_tool "code" "code --version"
call :report_tool "openclaw" "openclaw --version"
call :report_tool "openrouter" "openrouter --version"
call :run_optional_apps_health
call :run_optional_cli_health

if defined OPENROUTER_API_KEY (
    call :log "!I18N_maintain_openrouter_key_session!"
) else (
    reg query "HKCU\Environment" /v OPENROUTER_API_KEY >nul 2>&1
    if !ERRORLEVEL! == 0 (
        call :log "!I18N_maintain_openrouter_key_stored!"
    )
)

where gh >nul 2>&1
if !ERRORLEVEL! == 0 (
    gh auth status >> "%LOG_FILE%" 2>&1
    if !ERRORLEVEL! neq 0 (
        call :log "!I18N_maintain_gh_auth_action!"
    ) else (
        call :log "!I18N_maintain_gh_auth_ok!"
    )
)
exit /b 0

:report_tool
set "TOOL=%~1"
set "CMD=%~2"
set "TOOL_REPORTED=0"
where %TOOL% >nul 2>&1
if !ERRORLEVEL! neq 0 (
    call :log "!I18N_maintain_tool_not_installed!"
) else (
    for /f "delims=" %%o in ('%CMD% 2^>nul') do (
        set "TOOL_REPORTED=1"
        call :log "  %TOOL%: %%o"
        goto :report_done
    )
    if "!TOOL_REPORTED!"=="0" call :log "!I18N_maintain_tool_failed!"
)
:report_done
exit /b 0

:report_python_health
call :resolve_python
if "!PYTHON_OK!"=="0" (
    set "TOOL=python"
    call :log "!I18N_maintain_tool_not_installed!"
    exit /b 0
)
if "!USE_PY_LAUNCHER!"=="1" (
    for /f "delims=" %%o in ('py -3 --version 2^>nul') do (
        call :log "  py: %%o"
        goto :report_python_health_done
    )
) else (
    for /f "delims=" %%o in ('"!PYTHON_EXE!" --version 2^>nul') do (
        call :log "  python: %%o"
        goto :report_python_health_done
    )
)
:report_python_health_done
exit /b 0

:report_pip_version
call :resolve_python
if "!PYTHON_OK!"=="0" (
    call :log "!I18N_maintain_pip_not_installed!"
    exit /b 0
)
if "!USE_PY_LAUNCHER!"=="1" (
    for /f "delims=" %%o in ('py -3 -m pip --version 2^>nul') do (
        call :log "  pip: %%o !I18N_maintain_pip_via_py!"
        exit /b 0
    )
) else (
    for /f "delims=" %%o in ('"!PYTHON_EXE!" -m pip --version 2^>nul') do (
        call :log "  pip: %%o"
        exit /b 0
    )
)
call :log "!I18N_maintain_pip_not_installed!"
exit /b 0

:: ---------------------------------------------------------------------------
:run_optional_apps_health
call "%SCRIPT_DIR%lib\optional-apps.cmd" health
exit /b 0

:run_optional_cli_health
call "%SCRIPT_DIR%lib\optional-cli.cmd" health
exit /b 0

:: ---------------------------------------------------------------------------
:print_summary
call :log ""
call :log "!I18N_maintain_summary_winget!"
exit /b 0

:: ---------------------------------------------------------------------------
:print_i18n
set "MSG="
for /f delims^=^ eol^= %%M in ("!%~1!") do set "MSG=%%M"
echo(!MSG!
exit /b 0

:log_i18n
set "MSG="
for /f delims^=^ eol^= %%M in ("!%~1!") do set "MSG=%%M"
if not defined MSG (
    echo.
    if defined LOG_FILE echo.>> "%LOG_FILE%"
) else (
    echo(!MSG!
    if defined LOG_FILE echo(!MSG!>> "%LOG_FILE%"
)
exit /b 0

:log
set "MSG=%~1"
if not defined MSG (
    echo.
    if defined LOG_FILE echo.>> "%LOG_FILE%"
) else (
    echo(!MSG!
    if defined LOG_FILE echo(!MSG!>> "%LOG_FILE%"
)
exit /b 0
