# Pre-installs the Gradle distribution into GRADLE_USER_HOME (project-local via gradlew.bat)
# so the Wrapper does not hold the zip lock during a long download (avoids Flutter's quick
# retry spawning a second Wrapper and hitting the 120s exclusive-access timeout).
# Idempotent: safe to run multiple times.
#
# If services.gradle.org resets the connection, downloads try mirrors (Aliyun, Tencent, ...).
# Optional env:
#   GRADLE_DISTRIBUTION_URL     = full URL to the same zip (properties must still match version)
#   FITGENIE_GRADLE_MIRROR_FIRST= 1  try mirrors before the official URL

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

function ConvertTo-Base36([System.Numerics.BigInteger]$n) {
    $chars = '0123456789abcdefghijklmnopqrstuvwxyz'
    if ($n -eq 0) { return '0' }
    $s = ''
    while ($n -gt 0) {
        $rem = [int][System.Numerics.BigInteger]::Remainder($n, 36)
        $s = $chars.Substring($rem, 1) + $s
        $n = [System.Numerics.BigInteger]::Divide($n, 36)
    }
    return $s
}

function Get-GradleWrapperUrlHash([string]$distributionUrl) {
    $md5 = [System.Security.Cryptography.MD5]::Create().ComputeHash(
        [System.Text.Encoding]::UTF8.GetBytes($distributionUrl))
    $rev = $md5[15..0] + [byte]0
    $bi = [System.Numerics.BigInteger]::new($rev)
    return (ConvertTo-Base36 $bi)
}

function Get-GradleMirrorUrls([string]$zipName) {
    $mirrors = New-Object System.Collections.Generic.List[string]
    if ($zipName -match '^gradle-(.+)-(bin|all)\.zip$') {
        $ver = $Matches[1]
        [void]$mirrors.Add("https://mirrors.aliyun.com/gradle/distributions/v$ver/$zipName")
        [void]$mirrors.Add("https://mirrors.aliyun.com/github/releases/gradle/gradle-distributions/v$ver/$zipName")
        [void]$mirrors.Add("https://mirrors.cloud.tencent.com/gradle/$zipName")
    }
    return $mirrors
}

function Get-GradleDownloadUrlList([string]$primaryUrl, [string]$zipName) {
    $ordered = New-Object System.Collections.Generic.List[string]
    $override = $env:GRADLE_DISTRIBUTION_URL
    if ($override -and $override.Trim().Length -gt 0) {
        [void]$ordered.Add($override.Trim())
    }
    $mirrors = Get-GradleMirrorUrls $zipName
    $mirrorFirst = $env:FITGENIE_GRADLE_MIRROR_FIRST
    if ($mirrorFirst -eq '1' -or $mirrorFirst -ieq 'true') {
        foreach ($m in $mirrors) { [void]$ordered.Add($m) }
        [void]$ordered.Add($primaryUrl)
    } else {
        [void]$ordered.Add($primaryUrl)
        foreach ($m in $mirrors) { [void]$ordered.Add($m) }
    }
    $seen = @{}
    $out = New-Object System.Collections.Generic.List[string]
    foreach ($u in $ordered) {
        if (-not $seen.ContainsKey($u)) {
            $seen[$u] = $true
            [void]$out.Add($u)
        }
    }
    return $out
}

function Save-UrlToFile([string]$url, [string]$destFile, [int]$timeoutSec) {
    try {
        Invoke-WebRequest -Uri $url -OutFile $destFile -UseBasicParsing -TimeoutSec $timeoutSec
        return $true
    } catch {
        Write-Host "[bootstrap] Invoke-WebRequest failed: $($_.Exception.Message)"
    }
    $curl = Get-Command curl.exe -ErrorAction SilentlyContinue
    if (-not $curl) {
        return $false
    }
    & curl.exe -fsSL --connect-timeout 30 --retry 2 --retry-delay 5 --max-time $timeoutSec -o $destFile $url
    return ($LASTEXITCODE -eq 0)
}

$androidDir = $PSScriptRoot
$propsPath = Join-Path $androidDir 'gradle\wrapper\gradle-wrapper.properties'
if (-not (Test-Path -LiteralPath $propsPath)) {
    Write-Error "Missing $propsPath"
    exit 1
}

$urlLine = Get-Content -LiteralPath $propsPath | Where-Object { $_ -match '^\s*distributionUrl\s*=' } | Select-Object -First 1
if (-not $urlLine) {
    Write-Error "Could not parse distributionUrl in gradle-wrapper.properties"
    exit 1
}
$distributionUrl = ($urlLine -replace '^\s*distributionUrl\s*=\s*', '').Trim()
$distributionUrl = $distributionUrl -replace '\\:', ':'

$uri = [Uri]$distributionUrl
$zipName = [System.IO.Path]::GetFileName($uri.LocalPath)
if (-not $zipName.EndsWith('.zip')) {
    Write-Error "Unexpected distribution file name: $zipName"
    exit 1
}
$distName = $zipName.Substring(0, $zipName.Length - 4)
$urlHash = Get-GradleWrapperUrlHash $distributionUrl

$gradleUserHome = Join-Path $androidDir '.gradle-user-home'
$destDir = Join-Path $gradleUserHome "wrapper\dists\$distName\$urlHash"
$marker = Join-Path $destDir ($zipName + '.ok')

function Test-GradleDistReady([string]$dir, [string]$markerPath) {
    if (-not (Test-Path -LiteralPath $markerPath)) { return $false }
    $subdirs = Get-ChildItem -LiteralPath $dir -Directory -ErrorAction SilentlyContinue
    if ($null -eq $subdirs -or $subdirs.Count -ne 1) { return $false }
    $gradleHome = $subdirs[0].FullName
    return (Test-Path -LiteralPath (Join-Path $gradleHome 'bin\gradle.bat'))
}

if (Test-GradleDistReady $destDir $marker) {
    Write-Host "[bootstrap] Gradle dist already present: $destDir"
    exit 0
}

# File lock (not a named Mutex): Mutex.WaitOne can misbehave across concurrent PowerShell /
# abandoned handles; a file opened with FileShare.None matches "one bootstrap at a time".
$lockPath = Join-Path $destDir '.gradle-bootstrap.lock'
New-Item -ItemType Directory -Path $destDir -Force | Out-Null

$lockStream = $null
$waitDeadline = [DateTime]::UtcNow.AddMinutes(45)
while ($null -eq $lockStream) {
    if (Test-GradleDistReady $destDir $marker) {
        Write-Host "[bootstrap] Gradle dist already present (while waiting for lock): $destDir"
        exit 0
    }

    if (Test-Path -LiteralPath $lockPath) {
        $age = [DateTime]::UtcNow - (Get-Item -LiteralPath $lockPath).LastWriteTimeUtc
        if ($age -gt [TimeSpan]::FromMinutes(35)) {
            Write-Host "[bootstrap] Removing stale lock file (older than 35 min): $lockPath"
            Remove-Item -LiteralPath $lockPath -Force -ErrorAction SilentlyContinue
        }
    }

    if ([DateTime]::UtcNow -gt $waitDeadline) {
        Write-Error '[bootstrap] Timeout waiting for file lock (another bootstrap still running, or delete the stale .gradle-bootstrap.lock under the dist folder).'
        exit 1
    }

    try {
        $lockStream = [System.IO.File]::Open(
            $lockPath,
            [System.IO.FileMode]::OpenOrCreate,
            [System.IO.FileAccess]::ReadWrite,
            [System.IO.FileShare]::None)
        break
    } catch {
        Start-Sleep -Milliseconds 500
    }
}

try {
    if (Test-GradleDistReady $destDir $marker) {
        Write-Host "[bootstrap] Gradle dist already present (after lock): $destDir"
        return
    }

    Write-Host "[bootstrap] Preparing Gradle dist under:"
    Write-Host "  $destDir"

    # Clean partial installs (safe: we hold exclusive lock)
    Get-ChildItem -LiteralPath $destDir -Force -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -ne '.gradle-bootstrap.lock' } |
        ForEach-Object {
            Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction SilentlyContinue
        }

    $tmpZip = Join-Path ([System.IO.Path]::GetTempPath()) ('gradle-bootstrap-{0}-{1}' -f ([Guid]::NewGuid().ToString('n')), $zipName)
    $downloadUrls = Get-GradleDownloadUrlList $distributionUrl $zipName
    $timeoutSec = 900
    $ok = $false
    foreach ($tryUrl in $downloadUrls) {
        Write-Host "[bootstrap] Trying download: $tryUrl"
        Remove-Item -LiteralPath $tmpZip -Force -ErrorAction SilentlyContinue
        if (Save-UrlToFile $tryUrl $tmpZip $timeoutSec) {
            if ((Test-Path -LiteralPath $tmpZip) -and (Get-Item $tmpZip).Length -gt 1MB) {
                $ok = $true
                break
            }
        }
        Write-Host "[bootstrap] This URL failed or file too small, trying next..."
    }
    if (-not $ok) {
        throw @"
[bootstrap] Could not download $zipName from any URL.
Fix: set env GRADLE_DISTRIBUTION_URL to a full zip URL you can open in a browser,
  or set FITGENIE_GRADLE_MIRROR_FIRST=1 to try Aliyun/Tencent before services.gradle.org.
Example (PowerShell): `$env:FITGENIE_GRADLE_MIRROR_FIRST='1'; flutter run`
"@
    }

    # Extract to a short path under the project drive root to reduce Windows MAX_PATH issues (-all zips are especially deep).
    Write-Host "[bootstrap] Extracting..."
    $driveRoot = [System.IO.Path]::GetPathRoot([System.IO.Path]::GetFullPath($androidDir))
    if ([string]::IsNullOrWhiteSpace($driveRoot)) {
        $driveRoot = $env:SystemDrive + '\'
    }
    $extractRoot = Join-Path $driveRoot ('.fitgenie-gradle-x-' + [Guid]::NewGuid().ToString('n').Substring(0, 16))
    New-Item -ItemType Directory -Path $extractRoot -Force | Out-Null
    $extracted = $false
    try {
        $tar = Get-Command tar.exe -ErrorAction SilentlyContinue
        if ($null -ne $tar) {
            Write-Host '[bootstrap] Using tar.exe to extract...'
            & tar.exe -xf ([System.IO.Path]::GetFullPath($tmpZip)) -C ([System.IO.Path]::GetFullPath($extractRoot))
            if ($LASTEXITCODE -eq 0) {
                $extracted = $true
            } else {
                Write-Host "[bootstrap] tar.exe failed (exit $LASTEXITCODE), trying ZipFile..."
            }
        }
        if (-not $extracted) {
            Add-Type -AssemblyName System.IO.Compression.FileSystem
            [System.IO.Compression.ZipFile]::ExtractToDirectory(
                [System.IO.Path]::GetFullPath($tmpZip),
                [System.IO.Path]::GetFullPath($extractRoot))
            $extracted = $true
        }
    } catch {
        Remove-Item -LiteralPath $extractRoot -Recurse -Force -ErrorAction SilentlyContinue
        throw
    }

    $top = @(Get-ChildItem -LiteralPath $extractRoot -Directory -Force)
    if ($top.Count -ne 1) {
        Remove-Item -LiteralPath $extractRoot -Recurse -Force -ErrorAction SilentlyContinue
        throw "Expected exactly one top-level directory in the zip, got $($top.Count)"
    }
    $movedName = $top[0].Name
    $destGradle = Join-Path $destDir $movedName
    Remove-Item -LiteralPath $destGradle -Recurse -Force -ErrorAction SilentlyContinue
    Move-Item -LiteralPath $top[0].FullName -Destination $destDir -Force
    Remove-Item -LiteralPath $extractRoot -Recurse -Force -ErrorAction SilentlyContinue

    Remove-Item -LiteralPath $tmpZip -Force -ErrorAction SilentlyContinue

    $subdirs = Get-ChildItem -LiteralPath $destDir -Directory
    if ($subdirs.Count -ne 1) {
        throw "Expected exactly one directory in $destDir after extract, got $($subdirs.Count)"
    }
    if (-not (Test-Path -LiteralPath (Join-Path $subdirs[0].FullName 'bin\gradle.bat'))) {
        throw 'Extracted folder does not look like a Gradle distribution (missing bin\gradle.bat).'
    }

    New-Item -ItemType File -Path $marker -Force | Out-Null
    Write-Host "[bootstrap] Done. Marker: $marker"
    return
} finally {
    if ($null -ne $lockStream) {
        $lockStream.Dispose()
    }
    Remove-Item -LiteralPath $lockPath -Force -ErrorAction SilentlyContinue
}
