# 打 Release APK（带 Coze Token）
# 用法 1：先创建 tool\recognition_secrets.json（同 run_dev_with_coze）
#   .\scripts\build_apk_release_with_coze.ps1
# 用法 2：
#   $env:RECOGNITION_API_KEY = '粘贴你的Token'
#   .\scripts\build_apk_release_with_coze.ps1

$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $PSScriptRoot
if (-not (Test-Path (Join-Path $root "pubspec.yaml"))) {
    $root = (Get-Location).Path
}

$secretsFile = Join-Path $root "tool\recognition_secrets.json"
$useFile = Test-Path $secretsFile

if (-not $useFile -and -not $env:RECOGNITION_API_KEY) {
    Write-Host "请先创建 tool\recognition_secrets.json 或设置 `$env:RECOGNITION_API_KEY" -ForegroundColor Yellow
    exit 1
}

Push-Location $root
try {
    if ($useFile) {
        Write-Host "Using --dart-define-from-file=tool/recognition_secrets.json" -ForegroundColor Green
        flutter build apk --release --dart-define-from-file=tool/recognition_secrets.json
    }
    else {
        flutter build apk --release `
            --dart-define=RECOGNITION_API_KEY=$($env:RECOGNITION_API_KEY)
    }
    Write-Host ""
    Write-Host "若成功，APK 通常在: build\app\outputs\flutter-apk\app-release.apk" -ForegroundColor Green
}
finally {
    Pop-Location
}
