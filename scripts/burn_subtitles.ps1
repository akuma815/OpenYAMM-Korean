<#
.SYNOPSIS
    Hardsubs MM6, MM7, and MM8 cutscenes with Korean SRT subtitles using NanumMyeongjo
    and outputs official OpenYAMM language-pack OGV overlays under languages/ko/worlds/<world>/videos/Cutscenes/.
#>
[CmdletBinding()]
param(
    [string]$WorkspaceRoot = (Split-Path -Parent $PSScriptRoot)
)

$ErrorActionPreference = "Stop"

$ffmpeg = Join-Path $WorkspaceRoot "tools\ffmpeg\bin\ffmpeg.exe"
if (-not (Test-Path $ffmpeg)) { throw "ffmpeg.exe not found at $ffmpeg" }

$fontWorkDir = Join-Path $WorkspaceRoot "work\subtitles\font"
New-Item -ItemType Directory -Force -Path $fontWorkDir | Out-Null
Copy-Item (Join-Path $WorkspaceRoot "languages\ko\engine\fonts\truetype\korean.ttf") (Join-Path $fontWorkDir "korean.ttf") -Force

$fontDirEsc = ($fontWorkDir -replace '\\', '/') -replace ':', '\:'
$style = "FontName=NanumMyeongjo,FontSize=17,PrimaryColour=&H00FFFFFF,OutlineColour=&H00000000,BackColour=&H80000000,BorderStyle=1,Outline=1.6,Shadow=0.8,Alignment=2,MarginV=14"

$srts = Get-ChildItem (Join-Path $WorkspaceRoot "work\subtitles\srt_raw") -Recurse -Filter "*.srt" | Sort-Object FullName
$done = 0
foreach ($srt in $srts) {
    $world = $srt.Directory.Name
    $stem = [System.IO.Path]::GetFileNameWithoutExtension($srt.Name)
    $srcOgv = Join-Path $WorkspaceRoot "work\subtitles\ogv_src\$world\$stem.ogv"
    if (-not (Test-Path $srcOgv)) {
        Write-Warning "Missing source OGV: $srcOgv"
        continue
    }
    $outDir = Join-Path $WorkspaceRoot "languages\ko\worlds\$world\videos\Cutscenes"
    New-Item -ItemType Directory -Force -Path $outDir | Out-Null
    $outOgv = Join-Path $outDir "$stem.ogv"

    $srtEsc = ($srt.FullName -replace '\\', '/') -replace ':', '\:' -replace "'", "\'"
    $vf = "scale=640:480:flags=lanczos,subtitles='${srtEsc}':fontsdir='${fontDirEsc}':charenc=UTF-8:force_style='${style}'"

    Write-Host ("[{0,2}/{1}] Encoding {2}/{3}.ogv ..." -f ($done + 1), $srts.Count, $world, $stem)
    & $ffmpeg -y -hide_banner -loglevel error -i $srcOgv -vf $vf -c:v libtheora -q:v 7 -c:a copy $outOgv
    if ($LASTEXITCODE -ne 0) { throw "ffmpeg failed on $world/$stem.ogv" }
    $done++
}

Write-Host "Completed encoding $done cutscenes."
