@echo off
setlocal EnableExtensions EnableDelayedExpansion

set "OPTIONAL_CLI_FILE=%SCRIPT_DIR%config\optional-cli.list"

if /i "%~1"=="install" goto :install
if /i "%~1"=="health" goto :health
exit /b 1

:install
if not exist "%OPTIONAL_CLI_FILE%" (
    call :log "!I18N_optional_cli_config_missing!"
    exit /b 1
)

where node >nul 2>&1
if !ERRORLEVEL! neq 0 (
    call :log "!I18N_optional_cli_node_missing!"
    exit /b 1
)
where npm.cmd >nul 2>&1
if !ERRORLEVEL! neq 0 (
    call :log "!I18N_optional_cli_npm_missing!"
    exit /b 1
)

call :log "!I18N_optional_cli_header!"
set "CLI_OK=0"
set "CLI_FAIL=0"
set "CLI_SKIP=0"

for /f "usebackq tokens=1-5 delims=|" %%a in ("%OPTIONAL_CLI_FILE%") do (
    set "LINE=%%a"
    if not "!LINE:~0,1!"=="#" if not "%%a"=="" call :process_cli "%%a" "%%b" "%%c" "%%d" "%%e"
)

call :log "!I18N_optional_cli_summary!"
if !CLI_FAIL! gtr 0 exit /b 1
exit /b 0

:process_cli
set "CLI_FLAG=%~1"
set "CLI_PACKAGE=%~2"
set "CLI_NAME=%~3"
call set "CLI_ENABLED=%%%CLI_FLAG%%%"
if not "!CLI_ENABLED!"=="1" exit /b 0

call :log "!I18N_optional_cli_item!"
if "!DRY_RUN!"=="1" (
    call :log "!I18N_optional_cli_dry_run!"
    set /a CLI_SKIP+=1
    exit /b 0
)

call npm.cmd install -g "!CLI_PACKAGE!@latest" >> "!LOG_FILE!" 2>&1
if !ERRORLEVEL! neq 0 (
    call :log "!I18N_optional_cli_warn!"
    set /a CLI_FAIL+=1
) else (
    call :log "!I18N_optional_cli_ok!"
    set /a CLI_OK+=1
)
exit /b 0

:health
if not exist "%OPTIONAL_CLI_FILE%" exit /b 0
call :log ""
call :log "!I18N_optional_cli_health_title!"
for /f "usebackq tokens=1-5 delims=|" %%a in ("%OPTIONAL_CLI_FILE%") do (
    set "LINE=%%a"
    if not "!LINE:~0,1!"=="#" if not "%%a"=="" call :report_cli "%%c" "%%d" "%%e"
)
exit /b 0

:report_cli
set "CLI_NAME=%~1"
set "CLI_TOOL=%~2"
set "CLI_CMD=%~3"
where "!CLI_TOOL!" >nul 2>&1
if !ERRORLEVEL! neq 0 (
    call :log "!I18N_optional_cli_not_installed!"
    exit /b 0
)
set "CLI_REPORTED=0"
for /f "delims=" %%o in ('!CLI_CMD! 2^>nul') do (
    if "!CLI_REPORTED!"=="0" call :log "  !CLI_NAME!: %%o"
    set "CLI_REPORTED=1"
)
if "!CLI_REPORTED!"=="0" call :log "!I18N_optional_cli_failed!"
exit /b 0

:log
set "MSG=%~1"
if not defined MSG (
    echo.
    if defined LOG_FILE echo.>> "!LOG_FILE!"
) else (
    echo(!MSG!
    if defined LOG_FILE echo(!MSG!>> "!LOG_FILE!"
)
exit /b 0
