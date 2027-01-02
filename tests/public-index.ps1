# Inspect only the staged snapshot, including renamed reports. Do not print
# paths, matching lines or personal data in local output or public CI logs.
function Test-PublicIndex {
    param([string]$Root)
    $base = @('--no-optional-locks','-C',$Root,'-c','core.fsmonitor=false')
    $ignored = & git @base ls-files --cached --ignored --exclude-from=.gitignore
    if ($LASTEXITCODE -ne 0 -or $ignored) { return $false }
    $search = @('grep','--cached','--no-textconv','-I','-E','--quiet')
    $private = @(
        '-----BEGIN ([A-Z0-9 ]+ )?PRIVATE KEY-----'
        'https?://[^/[:space:]@]+@'
        'ssh://[^/@[:space:]]+:[^/@[:space:]]+@'
        # Windows PowerShell 5.1 strips embedded quotes from native arguments.
        # Match delimiters like the audit guard, regardless of JSON key order.
        '[[:punct:]]developerProfile(Version|Sources)[[:punct:]][[:space:]]*:'
        '<[!]-- private-developer-profile -->'
        '[a-z]:[\\/]+users[\\/]+[[:alnum:]_]'
        '(^|[^0-9])(10\.[0-9]{1,3}|192\.168|172\.(1[6-9]|2[0-9]|3[01]))\.[0-9]{1,3}\.[0-9]{1,3}([^0-9]|$)'
    )
    $pattern = $private -join '|'
    & git @base @search --ignore-case -e $pattern -- .
    if ($LASTEXITCODE -ne 1) { return $false }
    & git @base @search --all-match -e 'schemaVersion[[:punct:]][[:space:]]*:' -e 'startedAtUtc[[:punct:]][[:space:]]*:' -e 'repositories[[:punct:]][[:space:]]*:' -- .
    return ($LASTEXITCODE -eq 1)
}
