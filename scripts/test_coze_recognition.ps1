# Local test for Coze /run (keep Token out of this file; use env or -Token)
# Usage:
#   $env:COZE_TOKEN = '<paste token>'
#   .\scripts\test_coze_recognition.ps1
#
# Response is read as UTF-8 and saved to scripts/coze_last_response.json (Chinese displays correctly in VS Code / Notepad).

param(
    [string] $Token = $env:COZE_TOKEN,
    [string] $Url = "https://prmtzghgsk.coze.site/run"
)

$ErrorActionPreference = "Stop"
if (-not $Token) {
    Write-Error "Set COZE_TOKEN or pass -Token (do not commit tokens)."
    exit 1
}

# 32x32 PNG (Coze vision requires min ~14px per side)
$minimalPngB64 = "iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAYAAABzenr0AAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAAvSURBVFhH7c6hAQAACMMwTt/n4DkATERNVSpJf1Z7XAcAAAAAAAAAAAAAAAAAADCNr/yI3Q4QQgAAAABJRU5ErkJggg=="
$bodyObj = [ordered]@{
    image_base64 = $minimalPngB64
    mime_type    = "image/png"
}
$bodyJson = $bodyObj | ConvertTo-Json -Compress
$utf8 = [System.Text.Encoding]::UTF8
$bodyBytes = $utf8.GetBytes($bodyJson)

Write-Host "POST $Url" -ForegroundColor Cyan

try {
    $request = [System.Net.WebRequest]::Create($Url)
    $request.Method = "POST"
    $request.ContentType = "application/json; charset=utf-8"
    $request.Headers.Add("Authorization", "Bearer " + $Token.Trim())
    $request.ContentLength = $bodyBytes.Length
    $reqStream = $request.GetRequestStream()
    $reqStream.Write($bodyBytes, 0, $bodyBytes.Length)
    $reqStream.Close()

    $webResponse = $request.GetResponse()
    $readStream = New-Object System.IO.StreamReader($webResponse.GetResponseStream(), $utf8)
    $text = $readStream.ReadToEnd()
    $readStream.Close()
    $webResponse.Close()

    $outPath = Join-Path $PSScriptRoot "coze_last_response.json"
    $noBom = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllText($outPath, $text, $noBom)

    Write-Host "OK. UTF-8 response saved: $outPath" -ForegroundColor Green
    Write-Host ""
    Write-Host $text
}
catch {
    Write-Host $_.Exception.Message -ForegroundColor Red
    if ($_.Exception.Response) {
        $errStream = $_.Exception.Response.GetResponseStream()
        if ($errStream) {
            $errReader = New-Object System.IO.StreamReader($errStream, $utf8)
            Write-Host $errReader.ReadToEnd() -ForegroundColor Yellow
            $errReader.Close()
        }
    }
    exit 1
}
