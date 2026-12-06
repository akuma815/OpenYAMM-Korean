[CmdletBinding()]
param(
    [string]$Version = 'v3.10-kr.1',
    [string]$OutputPath
)

$ErrorActionPreference = 'Stop'
$workspace = Split-Path -Parent $PSScriptRoot
$installer = Join-Path $PSScriptRoot 'installer'
if (-not $OutputPath) {
    $OutputPath = Join-Path $workspace "dist/OpenYAMM-KR-Setup-$Version.exe"
}
$OutputPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)
if ([IO.Path]::GetExtension($OutputPath) -ne '.exe') {
    throw 'OutputPath must end with .exe.'
}
$lang = Join-Path $workspace 'languages/ko'
$subtitles = Join-Path $lang 'subtitles'
if (-not (Test-Path -LiteralPath $subtitles)) {
    $subtitles = Join-Path $workspace 'work/subtitles/srt_raw'
}
$font = Join-Path $lang 'engine/fonts/truetype/korean.ttf'
if ((Get-FileHash -LiteralPath $font).Hash -ne '7ED9E8653A8ED04285D51DC343FFEA6EB3D9C73AFC27383EA8929EE4FFD03205') {
    throw 'The Korean font differs from the verified Nanum Myeongjo release. Check the font and its license before updating this hash.'
}
$po = @(Get-ChildItem -LiteralPath (Join-Path $lang 'text') -Filter '*.po' -File)
$srt = @(Get-ChildItem -LiteralPath $subtitles -Filter '*.srt' -File -Recurse)
$expected = @{ mm6 = 3; mm7 = 10; mm8 = 6; mm9 = 3 }
if ($po.Count -ne 8 -or $srt.Count -ne 22) {
    throw "Expected 8 PO files and 22 SRT files. Found $($po.Count) PO files and $($srt.Count) SRT files."
}
foreach ($group in ($srt | Group-Object { $_.Directory.Name })) {
    if ($expected[$group.Name] -ne $group.Count) {
        throw "Unexpected subtitle count for $($group.Name): $($group.Count)."
    }
}

Add-Type -AssemblyName System.IO.Compression,System.IO.Compression.FileSystem
$temp = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
$stage = Join-Path $temp ('OpenYammReviewBuilder-' + [Guid]::NewGuid().ToString('N'))
$csc = Join-Path $env:WINDIR 'Microsoft.NET/Framework64/v4.0.30319/csc.exe'
if (-not (Test-Path -LiteralPath $csc -PathType Leaf)) {
    throw '.NET Framework 4.x 64-bit C# compiler is required to build the installer.'
}

New-Item -ItemType Directory -Path $stage | Out-Null
try {
    $payload = Join-Path $stage 'payload.zip'
    $archive = [IO.Compression.ZipFile]::Open($payload, [IO.Compression.ZipArchiveMode]::Create)
    try {
        $payloadFiles = @(
            [pscustomobject]@{ Source = (Join-Path $lang 'language.yml'); Entry = 'ko/language.yml' }
            [pscustomobject]@{ Source = (Join-Path $installer 'NanumMyeongjo-OFL.txt'); Entry = 'ko/NanumMyeongjo-OFL.txt' }
            [pscustomobject]@{ Source = (Join-Path $installer 'NOTICE.txt'); Entry = 'ko/NOTICE.txt' }
        )
        foreach ($file in $po) {
            $payloadFiles += [pscustomobject]@{ Source = $file.FullName; Entry = "ko/text/$($file.Name)" }
        }
        foreach ($file in (Get-ChildItem -LiteralPath (Join-Path $lang 'engine/fonts/truetype') -File)) {
            $payloadFiles += [pscustomobject]@{ Source = $file.FullName; Entry = "ko/engine/fonts/truetype/$($file.Name)" }
        }
        foreach ($file in $srt) {
            $payloadFiles += [pscustomobject]@{ Source = $file.FullName; Entry = "subtitles/$($file.Directory.Name)/$($file.Name)" }
        }
        foreach ($file in ($payloadFiles | Sort-Object Entry)) {
            [IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                $archive, $file.Source, $file.Entry, [IO.Compression.CompressionLevel]::Optimal
            ) | Out-Null
        }
    } finally {
        $archive.Dispose()
    }

    $launcher = Join-Path $stage 'OpenYAMM-Korean-Review-Launcher.exe'
    & $csc /nologo /target:winexe /platform:x64 /optimize+ /codepage:65001 "/out:$launcher" /r:System.Windows.Forms.dll (Join-Path $installer 'ReviewLauncher.cs')
    if ($LASTEXITCODE -ne 0) {
        throw "Review launcher compilation failed (exit code $LASTEXITCODE)."
    }
    $binary = Join-Path $stage 'setup.exe'
    $args = @(
        '/nologo', '/target:winexe', '/platform:x64', '/optimize+', '/codepage:65001',
        "/out:$binary", "/resource:$payload,OpenYAMM.KoreanReview.Payload.zip",
        "/resource:$launcher,OpenYAMM-Korean-Review-Launcher.exe",
        '/r:System.dll', '/r:System.Core.dll', '/r:System.Drawing.dll', '/r:System.Windows.Forms.dll',
        '/r:System.IO.Compression.dll', '/r:System.IO.Compression.FileSystem.dll',
        '/r:System.Web.Extensions.dll', '/r:Microsoft.CSharp.dll',
        (Join-Path $installer 'ReviewInstall.cs'), (Join-Path $installer 'ReviewSetup.cs')
    )
    & $csc @args
    if ($LASTEXITCODE -ne 0) {
        throw "Installer compilation failed (exit code $LASTEXITCODE)."
    }
    New-Item -ItemType Directory -Path (Split-Path -Parent $OutputPath) -Force | Out-Null
    Copy-Item -LiteralPath $binary -Destination $OutputPath -Force
    $hash = (Get-FileHash -LiteralPath $OutputPath -Algorithm SHA256).Hash.ToLowerInvariant()
    $sumFile = Join-Path (Split-Path -Parent $OutputPath) 'SHA256SUMS.txt'
    [System.IO.File]::WriteAllText($sumFile, "$hash  $(Split-Path -Leaf $OutputPath)`n", (New-Object System.Text.UTF8Encoding($false)))
    Write-Host ("Built {0} ({1:F2} MB) SHA256={2}" -f (Split-Path -Leaf $OutputPath), ((Get-Item $OutputPath).Length / 1MB), $hash)
} finally {
    $resolved = [IO.Path]::GetFullPath((Get-Item -LiteralPath $stage).FullName)
    if ($resolved -eq $stage -and [IO.Path]::GetDirectoryName($resolved) -eq $temp.TrimEnd('\', '/')) {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
