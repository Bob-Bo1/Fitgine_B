# 开发调试：带 Coze Token 运行 App
# 用法 1（推荐）：复制 tool/recognition_secrets.json.example 为 tool/recognition_secrets.json，填入 Token，然后：
#   .\scripts\run_dev_with_coze.ps1
# 用法 2：
#   $env:RECOGNITION_API_KEY = '粘贴你的Token'
#   .\scripts\run_dev_with_coze.ps1
#
# 可选指定设备：.\scripts\run_dev_with_coze.ps1 -DeviceId <设备ID>

param(
    [string] $DeviceId = ""
)

$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $PSScriptRoot
if (-not (Test-Path (Join-Path $root "pubspec.yaml"))) {
    $root = (Get-Location).Path
}

$secretsFile = Join-Path $root "tool\recognition_secrets.json"
$useFile = Test-Path $secretsFile

if (-not $useFile -and -not $env:RECOGNITION_API_KEY) {
    Write-Host "请任选其一：" -ForegroundColor Yellow
    Write-Host "  1) 创建 tool\recognition_secrets.json（复制 recognition_secrets.json.example 并填 Token）" -ForegroundColor Cyan
    Write-Host "  2) 或: `$env:RECOGNITION_API_KEY = '你的Token'" -ForegroundColor Cyan
    exit 1
}

Push-Location $root
try {
    $args = @("run")
    if ($useFile) {
        Write-Host "Using --dart-define-from-file=tool/recognition_secrets.json" -ForegroundColor Green
        $args += "--dart-define-from-file=tool/recognition_secrets.json"
    }
    else {
        $args += "--dart-define=RECOGNITION_API_KEY=$($env:RECOGNITION_API_KEY)"
    }
    if ($DeviceId) {
        $args += "-d", $DeviceId
    }
    & flutter @args
}
finally {
    Pop-Location
}
