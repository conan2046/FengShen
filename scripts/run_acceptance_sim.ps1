$ErrorActionPreference = 'Stop'
$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$node = 'D:\nodejs\node.exe'
$maker = 'C:\Users\Admin\.taptap-maker\mcp-runtime\0.0.34\dist\maker.js'
$projectConfig = Join-Path $projectRoot '.project\project.json'
$original = [IO.File]::ReadAllText($projectConfig, [Text.Encoding]::UTF8)
try {
    $json = $original | ConvertFrom-Json
    $json.entry = 'mechanic_acceptance.lua'
    [IO.File]::WriteAllText($projectConfig, ($json | ConvertTo-Json -Depth 100), (New-Object Text.UTF8Encoding($false)))
    & $node $maker preview start --target-dir $projectRoot --json
    if ($LASTEXITCODE -ne 0) { throw "验收预览启动失败，退出码=$LASTEXITCODE" }
    Start-Sleep -Seconds 3
    & $node $maker preview logs --target-dir $projectRoot --json
} finally {
    [IO.File]::WriteAllText($projectConfig, $original, (New-Object Text.UTF8Encoding($false)))
}
