<#
.SYNOPSIS
    Validates all Korean .po files, rebuilds korean.charset.txt, and packages release ZIPs under dist/.
    - OpenYAMM-KR-Core-<Version>.zip      (text + font + descriptors + license, ~6 MB)
    - OpenYAMM-KR-Cutscenes-<Version>.zip (optional, with -IncludeCutscenes, ~190 MB)
#>
[CmdletBinding()]
param(
    [string]$Version = "v3.10-kr.1",
    [switch]$IncludeCutscenes,
    [string]$WorkspaceRoot = (Split-Path -Parent $PSScriptRoot)
)

$ErrorActionPreference = "Stop"

# 1. Validate all .po files for token consistency and rebuild charset
Write-Host "=== Step 1: Rebuilding charset & checking stats ==="
& (Join-Path $PSScriptRoot "po_tools.ps1") -Action charset -WorkspaceRoot $WorkspaceRoot
& (Join-Path $PSScriptRoot "po_tools.ps1") -Action stats -WorkspaceRoot $WorkspaceRoot

# 2. Prepare dist/
$distDir = Join-Path $WorkspaceRoot "dist"
$stageCore = Join-Path $distDir "_stage_core"
New-Item -ItemType Directory -Force -Path $distDir | Out-Null
if (Test-Path $stageCore) { Remove-Item $stageCore -Recurse -Force }
New-Item -ItemType Directory -Force -Path "$stageCore\languages\ko\text", "$stageCore\languages\ko\engine\fonts\truetype" | Out-Null

Copy-Item (Join-Path $WorkspaceRoot "languages\ko\language.yml") "$stageCore\languages\ko\language.yml" -Force
Copy-Item (Join-Path $WorkspaceRoot "languages\ko\text\*.po") "$stageCore\languages\ko\text\" -Force
Copy-Item (Join-Path $WorkspaceRoot "languages\ko\engine\fonts\truetype\*") "$stageCore\languages\ko\engine\fonts\truetype\" -Force
if (Test-Path (Join-Path $WorkspaceRoot "languages\ko\subtitles")) {
    Copy-Item (Join-Path $WorkspaceRoot "languages\ko\subtitles") "$stageCore\languages\ko\subtitles" -Recurse -Force
}
if (Test-Path (Join-Path $WorkspaceRoot "scripts\Apply-CutsceneSubtitles.ps1")) {
    Copy-Item (Join-Path $WorkspaceRoot "scripts\Apply-CutsceneSubtitles.ps1") "$stageCore\languages\ko\Apply-CutsceneSubtitles.ps1" -Force
}
if (Test-Path (Join-Path $WorkspaceRoot "scripts\Apply-CutsceneSubtitles.bat")) {
    Copy-Item (Join-Path $WorkspaceRoot "scripts\Apply-CutsceneSubtitles.bat") "$stageCore\Apply-CutsceneSubtitles.bat" -Force
}
if (Test-Path (Join-Path $WorkspaceRoot "CREDITS.md")) {
    Copy-Item (Join-Path $WorkspaceRoot "CREDITS.md") "$stageCore\CREDITS.md" -Force
}

$installTxt = @"
OpenYAMM Korean Patch ($Version)
================================

1. Extract this ZIP directly into your OpenYAMM installation folder (where OpenYAMM.exe and settings.ini are located),
   so that 'languages\ko\' sits next to OpenYAMM.exe.
2. Open 'settings.ini' and add 'language=ko' under the [gameplay] section
   (or select Korean in Settings -> Interface -> Language and restart).
3. Optional (Korean Cutscene Subtitles for MM6-MM9):
   Double-click 'Apply-CutsceneSubtitles.bat' in your OpenYAMM folder.
   It locally extracts your installed cutscene videos and burns the bundled Korean SRT subtitles
   using NanumMyeongjo—no 190 MB video download required!
"@
[System.IO.File]::WriteAllText("$stageCore\INSTALL_KR.txt", $installTxt, (New-Object System.Text.UTF8Encoding($false)))

$coreZip = Join-Path $distDir "OpenYAMM-KR-Core-$Version.zip"
if (Test-Path $coreZip) { Remove-Item $coreZip -Force }
Add-Type -AssemblyName System.IO.Compression.FileSystem
[System.IO.Compression.ZipFile]::CreateFromDirectory($stageCore, $coreZip, [System.IO.Compression.CompressionLevel]::Optimal, $false)
Remove-Item $stageCore -Recurse -Force
Write-Host ("Created: {0} ({1:F2} MB)" -f (Split-Path -Leaf $coreZip), ((Get-Item $coreZip).Length / 1MB))

$archives = @($coreZip)

if ($IncludeCutscenes) {
    $stageVid = Join-Path $distDir "_stage_cutscenes"
    if (Test-Path $stageVid) { Remove-Item $stageVid -Recurse -Force }
    foreach ($w in @("mm6","mm7","mm8","mm9")) {
        $src = Join-Path $WorkspaceRoot "languages\ko\worlds\$w\videos\Cutscenes"
        if (Test-Path $src) {
            $dst = "$stageVid\languages\ko\worlds\$w\videos\Cutscenes"
            New-Item -ItemType Directory -Force -Path $dst | Out-Null
            Copy-Item "$src\*.ogv" -Destination $dst -Force
        }
    }
    $vidZip = Join-Path $distDir "OpenYAMM-KR-Cutscenes-$Version.zip"
    if (Test-Path $vidZip) { Remove-Item $vidZip -Force }
    [System.IO.Compression.ZipFile]::CreateFromDirectory($stageVid, $vidZip, [System.IO.Compression.CompressionLevel]::NoCompression, $false)
    Remove-Item $stageVid -Recurse -Force
    Write-Host ("Created: {0} ({1:F2} MB)" -f (Split-Path -Leaf $vidZip), ((Get-Item $vidZip).Length / 1MB))
    $archives += $vidZip
}

# 3. Write SHA256SUMS.txt
$sums = foreach ($a in $archives) {
    $h = (Get-FileHash -Path $a -Algorithm SHA256).Hash.ToLowerInvariant()
    "$h  $(Split-Path -Leaf $a)"
}
[System.IO.File]::WriteAllLines((Join-Path $distDir "SHA256SUMS.txt"), $sums, (New-Object System.Text.UTF8Encoding($false)))
Write-Host "Wrote dist/SHA256SUMS.txt"
