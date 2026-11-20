param(
    [switch]$InstallRuntime,
    [switch]$Wait
)

$ErrorActionPreference = 'Stop'
$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$node = 'D:\nodejs\node.exe'
$maker = 'C:\Users\Admin\.taptap-maker\mcp-runtime\0.0.34\dist\maker.js'

if (-not (Test-Path -LiteralPath $node)) { throw "找不到 Node：$node" }
if (-not (Test-Path -LiteralPath $maker)) { throw "找不到 Maker：$maker" }

if ($InstallRuntime) {
    & $node $maker preview install --target-dir $projectRoot --json
    if ($LASTEXITCODE -ne 0) { throw "本地运行时安装失败，退出码=$LASTEXITCODE" }
}

$projectConfig = Join-Path $projectRoot '.project\project.json'
$original = [IO.File]::ReadAllText($projectConfig, [Text.Encoding]::UTF8)
try {
    $json = $original | ConvertFrom-Json
    $json.entry = 'local_balance_sim.lua'
    $updated = $json | ConvertTo-Json -Depth 100
    [IO.File]::WriteAllText($projectConfig, $updated, (New-Object Text.UTF8Encoding($false)))

    Write-Host '正在启动本地战斗模拟，运行期间不远程构建、不上传。'
    & $node $maker preview start --target-dir $projectRoot --json
    if ($LASTEXITCODE -ne 0) { throw "本地预览启动失败，退出码=$LASTEXITCODE" }

    # start 返回时窗口进程可能还没完成入口读取；确认进程真正存活后再恢复项目入口，避免竞态。
    $started = $false
    for ($i = 0; $i -lt 30; $i++) {
        Start-Sleep -Seconds 1
        $statusText = & $node $maker preview status --target-dir $projectRoot --json | Out-String
        $status = $statusText | ConvertFrom-Json -ErrorAction SilentlyContinue
        if ($status -and $status.process_alive -eq $true) { $started = $true; break }
    }
    if (-not $started) { Write-Warning '本地运行时未确认存活，保留原配置并交给状态接口继续诊断。' }
}
finally {
    [IO.File]::WriteAllText($projectConfig, $original, (New-Object Text.UTF8Encoding($false)))
}

if ($Wait) {
    Write-Host '等待本地模拟结束……'
    $deadline = (Get-Date).AddMinutes(30)
    do {
        Start-Sleep -Seconds 5
        $statusJson = & $node $maker preview status --target-dir $projectRoot --json | Out-String
        $status = $statusJson | ConvertFrom-Json -ErrorAction SilentlyContinue
        $alive = $status.process_alive -eq $true
    } while ($alive -and (Get-Date) -lt $deadline)
}

Write-Host '本地模拟日志：'
& $node $maker preview logs --target-dir $projectRoot --json
