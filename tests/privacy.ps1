# Test only synthetic data. Never print a matching file or its contents.
$privacyFixture = New-FixtureDirectory (Join-Path $sandbox 'public index')
Invoke-FixtureGit $privacyFixture @('init','-q','-b','main')
[IO.File]::Copy((Join-Path $project '.gitignore'), (Join-Path $privacyFixture '.gitignore'))
foreach ($item in @('workspace-audit.json','workspace-audit-snapshot.csv','audit-results/report.md',
                     'developer-profile.json','developer-profile.previous.json','developer-profile.sources.json',
                     'developer-profile.restore.md','config/developer-profile.json.tmp',
                     'data/developer-profile.backup.zip','developer-profile.csv','workspace-audit.txt','config/audit-tools.local.list',
                     '.env.local','.ssh/config','config/secrets.env','id_ed25519','local.key')) {
    & git -C $privacyFixture check-ignore --quiet --no-index -- $item
    Assert-Audit ($LASTEXITCODE -eq 0) "local file should be ignored: $item"
}
& git -C $privacyFixture check-ignore --quiet --no-index -- config/secrets.env.example
Assert-Audit ($LASTEXITCODE -eq 1) 'documented configuration template can still be tracked'
. (Join-Path $PSScriptRoot 'public-index.ps1')
$samplePath = Join-Path $privacyFixture 'sample.txt'
[IO.File]::WriteAllText($samplePath,'safe placeholder', $utf8)
Invoke-FixtureGit $privacyFixture @('add','sample.txt')
Assert-Audit (Test-PublicIndex $privacyFixture) 'safe index'
foreach ($sensitive in @(
    ('-----BEGIN ' + 'OPENSSH PRIVATE' + ' KEY-----'),
    (@{ schemaVersion=1; startedAtUtc='test'; fetchRequested=$false; repositories=@() } | ConvertTo-Json),
    (@{ developerProfileVersion=1; entries=@() } | ConvertTo-Json),
    (@{ developerProfileSources=1; roots=@{} } | ConvertTo-Json -Compress),
    ([ordered]@{ roots=@{}; developerProfileSources=1 } | ConvertTo-Json -Compress),
    ('<!-- private-' + 'developer-profile -->'),
    ('https://fixture:placeholder' + '@example.invalid/sample.git'),
    ('https://placeholder' + '@example.invalid/sample.git'),
    ('C:\Users\' + 'sample\project'),
    ('192.' + '168.0.10')
)) {
    [IO.File]::WriteAllText($samplePath,$sensitive, $utf8)
    Invoke-FixtureGit $privacyFixture @('add','sample.txt')
    [IO.File]::WriteAllText($samplePath,'safe placeholder', $utf8)
    Assert-Audit (-not (Test-PublicIndex $privacyFixture)) 'detect sensitive staged content under an unrelated name'
}
Invoke-FixtureGit $privacyFixture @('add','sample.txt')
[IO.File]::WriteAllText((Join-Path $privacyFixture 'workspace-audit.json'),'{}', $utf8)
Invoke-FixtureGit $privacyFixture @('add','--force','workspace-audit.json')
Assert-Audit (-not (Test-PublicIndex $privacyFixture)) 'force-added ignored files must fail the public index check'
