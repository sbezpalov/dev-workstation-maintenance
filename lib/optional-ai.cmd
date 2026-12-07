@echo off
setlocal EnableExtensions EnableDelayedExpansion

:: Optional AI services module — called from maintain-dev-workstation.cmd

if /i not "%~1"=="install" exit /b 1

call :log "!I18N_openclaw_optional_block!"

set "AI_FAIL=0"

if "!INSTALL_OPENCLAW!"=="1" call :install_openclaw
if "!INSTALL_OPENROUTER!"=="1" call :install_openrouter

if !AI_FAIL! gtr 0 exit /b 1
exit /b 0

:: ---------------------------------------------------------------------------
:install_openclaw
call :log ""
if /i not "!OPENCLAW_INSTALL_METHOD!"=="npm" (
    call :install_openclaw_official
) else (
    call :install_openclaw_npm
)
exit /b 0

:install_openclaw_official
call :log "!I18N_openclaw_install_official!"

where powershell >nul 2>&1
if !ERRORLEVEL! neq 0 (
    call :log "!I18N_openclaw_ps_missing!"
    call :install_openclaw_npm
    exit /b 0
)

if "!DRY_RUN!"=="1" (
    if "!OPENCLAW_ONBOARD!"=="1" (
        call :log_i18n I18N_openclaw_dry_full
    ) else (
        call :log_i18n I18N_openclaw_dry_quick
    )
    exit /b 0
)

if "!OPENCLAW_ONBOARD!"=="1" (
    powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference = 'Stop'; [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12; $script = Invoke-RestMethod -UseBasicParsing 'https://openclaw.ai/install.ps1'; if ([string]::IsNullOrWhiteSpace($script)) { throw 'Empty installer response' }; & ([scriptblock]::Create($script)); if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE }" >> "!LOG_FILE!" 2>&1
) else (
    powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference = 'Stop'; [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12; $script = Invoke-RestMethod -UseBasicParsing 'https://openclaw.ai/install.ps1'; if ([string]::IsNullOrWhiteSpace($script)) { throw 'Empty installer response' }; & ([scriptblock]::Create($script)) -NoOnboard; if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE }" >> "!LOG_FILE!" 2>&1
)

if !ERRORLEVEL! neq 0 (
    call :log "!I18N_openclaw_warn_fallback!"
    call :install_openclaw_npm
    exit /b 0
)

call :log "!I18N_openclaw_ok_official!"
call :verify_openclaw
exit /b 0

:install_openclaw_npm
call :log "!I18N_openclaw_install_npm!"

where node >nul 2>&1
if !ERRORLEVEL! neq 0 (
    call :log "!I18N_openclaw_skip_no_node!"
    exit /b 0
)

if "!DRY_RUN!"=="1" (
    call :log "!I18N_openclaw_dry_npm!"
    if "!OPENCLAW_ONBOARD!"=="1" call :log "!I18N_openclaw_dry_onboard!"
    exit /b 0
)

call npm.cmd install -g openclaw@latest >> "!LOG_FILE!" 2>&1
if !ERRORLEVEL! neq 0 (
    call :log "!I18N_openclaw_warn_npm_fail!"
    set /a AI_FAIL+=1
    exit /b 0
)

call :log "!I18N_openclaw_ok_npm!"
call :verify_openclaw

if "!OPENCLAW_ONBOARD!"=="1" (
    call :log "!I18N_openclaw_onboard_start!"
    call openclaw onboard --install-daemon
)
exit /b 0

:verify_openclaw
where openclaw >nul 2>&1
if !ERRORLEVEL! == 0 (
    for /f "delims=" %%v in ('openclaw --version 2^>nul') do call :log "[info] openclaw %%v"
    call openclaw doctor --non-interactive >> "!LOG_FILE!" 2>&1
) else (
    call :log "!I18N_openclaw_not_in_path!"
)
exit /b 0

:: ---------------------------------------------------------------------------
:install_openrouter
call :log ""
call :log "!I18N_openrouter_configuring!"

if not defined OPENROUTER_API_KEY (
    call :load_secret OPENROUTER_API_KEY
)

if not defined OPENROUTER_API_KEY (
    call :log "!I18N_openrouter_skip_no_key!"
    exit /b 0
)

if "!DRY_RUN!"=="1" (
    call :log "!I18N_openrouter_dry_store_env!"
    call :log "!I18N_openrouter_dry_install_cli!"
    exit /b 0
)

set "ENV_SAVE_FAIL=0"
set "TMP_VAL=!OPENROUTER_API_KEY!"
call :set_user_env "OPENROUTER_API_KEY" "TMP_VAL" || set /a ENV_SAVE_FAIL+=1
set "TMP_VAL=https://openrouter.ai/api"
call :set_user_env "ANTHROPIC_BASE_URL" "TMP_VAL" || set /a ENV_SAVE_FAIL+=1
set "TMP_VAL=!OPENROUTER_API_KEY!"
call :set_user_env "ANTHROPIC_AUTH_TOKEN" "TMP_VAL" || set /a ENV_SAVE_FAIL+=1
set "TMP_VAL="
call :set_user_env "ANTHROPIC_API_KEY" "TMP_VAL" || set /a ENV_SAVE_FAIL+=1
if !ENV_SAVE_FAIL! == 0 (
    call :log "!I18N_openrouter_ok_env_saved!"
) else (
    call :log "!I18N_openrouter_warn_env_failed!"
    set /a AI_FAIL+=1
)

set "OPENROUTER_API_KEY=!OPENROUTER_API_KEY!"
set "ANTHROPIC_BASE_URL=https://openrouter.ai/api"
set "ANTHROPIC_AUTH_TOKEN=!OPENROUTER_API_KEY!"
set "ANTHROPIC_API_KEY="

where node >nul 2>&1
if !ERRORLEVEL! neq 0 (
    call :log "!I18N_openrouter_warn_no_node!"
    exit /b 0
)

if not defined OPENROUTER_CLI_PACKAGE set "OPENROUTER_CLI_PACKAGE=@openrouter/cli"
call :validate_npm_package_name OPENROUTER_CLI_PACKAGE
if !ERRORLEVEL! neq 0 (
    call :log "!I18N_openrouter_warn_pkg_invalid!"
    set /a AI_FAIL+=1
    exit /b 0
)
call :log "!I18N_openrouter_installing_cli!"
call npm.cmd install -g "!OPENROUTER_CLI_PACKAGE!" >> "!LOG_FILE!" 2>&1
if !ERRORLEVEL! neq 0 (
    call :log "!I18N_openrouter_warn_cli_failed!"
    set /a AI_FAIL+=1
) else (
    call :log "!I18N_openrouter_ok_cli_installed!"
    where openrouter >nul 2>&1
    if !ERRORLEVEL! == 0 (
        for /f "delims=" %%v in ('openrouter --version 2^>nul') do call :log "[info] openrouter %%v"
    )
)
exit /b 0

:validate_npm_package_name
set "NPM_PKG_VAR=%~1"
where powershell >nul 2>&1
if !ERRORLEVEL! == 0 (
    powershell -NoProfile -Command "$v = [Environment]::GetEnvironmentVariable($env:NPM_PKG_VAR); if ($v -match '^(@[a-zA-Z0-9._-]+/)?[a-zA-Z0-9._-]+(@[a-zA-Z0-9._-]+)?$') { exit 0 } else { exit 1 }" >nul 2>&1
    exit /b !ERRORLEVEL!
)
exit /b 0

:: ---------------------------------------------------------------------------
:load_secret
set "SECRET_NAME=%~1"
set "SECRETS_FILE=%SCRIPT_DIR%config\secrets.env"
if not exist "!SECRETS_FILE!" exit /b 0

setlocal DisableDelayedExpansion
set "FOUND_VAL="
for /f "usebackq eol=# tokens=1,* delims==" %%a in ("%SECRETS_FILE%") do (
    set "RAW_K=%%a"
    set "RAW_V=%%b"
    call :match_secret_line
)
if not defined FOUND_VAL (
    endlocal
    exit /b 0
)
set "SAFE_VAL=%FOUND_VAL:^=^^%"
set "SAFE_VAL=%SAFE_VAL:!=^!%"
for /f delims^=^ eol^= %%S in ("%SAFE_VAL%") do (
    endlocal
    set "%SECRET_NAME%=%%S"
)
exit /b 0

:match_secret_line
set "TRIM_K="
for /f "tokens=1" %%T in ("%RAW_K%") do set "TRIM_K=%%T"
if /i not "%TRIM_K%"=="%SECRET_NAME%" exit /b 0
if not defined RAW_V exit /b 0
:trim_secret_v_lead
if "%RAW_V:~0,1%"==" " (
    set "RAW_V=%RAW_V:~1%"
    goto :trim_secret_v_lead
)
if "%RAW_V:~0,1%"=="	" (
    set "RAW_V=%RAW_V:~1%"
    goto :trim_secret_v_lead
)
if not defined RAW_V exit /b 0
for /f "delims=" %%Q in ("%RAW_V%") do set "RAW_V=%%~Q"
if not defined RAW_V exit /b 0
if "%RAW_V:~0,1%"=="'" if "%RAW_V:~-1%"=="'" set "RAW_V=%RAW_V:~1,-1%"
set "FOUND_VAL=%RAW_V%"
exit /b 0

:: ---------------------------------------------------------------------------
:set_user_env
set "ENV_NAME=%~1"
set "ENV_VAR_NAME=%~2"
set "ENV_VALUE="
if defined ENV_VAR_NAME set "ENV_VALUE=!%ENV_VAR_NAME%!"
:: Do not redirect reg output to LOG_FILE — /d may contain secrets (API keys).
reg add "HKCU\Environment" /v "!ENV_NAME!" /t REG_SZ /d "!ENV_VALUE!" /f >nul 2>&1
set "REG_RC=!ERRORLEVEL!"
if !REG_RC! == 0 (
    call :log "[ok] user env set: !ENV_NAME!"
) else (
    call :log "[warn] failed to set user env: !ENV_NAME! (reg exit !REG_RC!)"
)
exit /b !REG_RC!

:: ---------------------------------------------------------------------------
:log_i18n
set "MSG="
for /f delims^=^ eol^= %%M in ("!%~1!") do set "MSG=%%M"
if not defined MSG (
    echo.
    if defined LOG_FILE echo.>> "!LOG_FILE!"
) else (
    echo(!MSG!
    if defined LOG_FILE echo(!MSG!>> "!LOG_FILE!"
)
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
