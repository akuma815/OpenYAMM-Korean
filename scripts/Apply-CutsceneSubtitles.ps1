<#
.SYNOPSIS
    Locally extracts original OpenYAMM cutscene OGV videos from <OpenYAMM>\assets\packs\
    and burns Korean SRT subtitles (languages\ko\subtitles\) using NanumMyeongjo (korean.ttf)
    directly into <OpenYAMM>\languages\ko\worlds\<world>\videos\Cutscenes\.

.DESCRIPTION
    Eliminates the need to download a 190 MB pre-rendered video pack.
    Uses local ffmpeg if installed on PATH, or automatically downloads a portable ffmpeg build
    to a temporary folder for the duration of the patching process.
#>
[CmdletBinding()]
param(
    [string]$GameDir = "",
    [string]$FfmpegPath = "",
    [switch]$Force,
    [switch]$KeepTemp
)

$ErrorActionPreference = "Stop"

# 1. Resolve OpenYAMM installation folder
if ([string]::IsNullOrWhiteSpace($GameDir)) {
    $candidates = @(
        (Get-Location).Path,
        $PSScriptRoot,
        (Split-Path -Parent $PSScriptRoot)
    )
    foreach ($c in $candidates) {
        if ($c -and (Test-Path (Join-Path $c "assets\packs")) -and (Test-Path (Join-Path $c "languages\ko\subtitles"))) {
            $GameDir = $c
            break
        }
    }
}
if ([string]::IsNullOrWhiteSpace($GameDir) -or -not (Test-Path (Join-Path $GameDir "assets\packs"))) {
    Write-Host "OpenYAMM 설치 폴더(assets\packs)를 자동으로 찾지 못했습니다." -ForegroundColor Yellow
    $GameDir = Read-Host "OpenYAMM 설치 폴더 경로를 입력하세요 (예: E:\OpenYAMM)"
}
$GameDir = $GameDir.Trim().Trim('"')
if (-not (Test-Path (Join-Path $GameDir "assets\packs"))) {
    throw "올바른 OpenYAMM 폴더가 아닙니다: $GameDir (assets\packs 없음)"
}

$koDir = Join-Path $GameDir "languages\ko"
$srtRoot = Join-Path $koDir "subtitles"
$fontFile = Join-Path $koDir "engine\fonts\truetype\korean.ttf"
if (-not (Test-Path $srtRoot)) { throw "자막 폴더를 찾을 수 없습니다: $srtRoot" }
if (-not (Test-Path $fontFile)) { throw "한글 폰트를 찾을 수 없습니다: $fontFile" }

# 2. Locate or download portable ffmpeg
$tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("openyamm_kr_sub_" + [System.Guid]::NewGuid().ToString("N").Substring(0, 8))
New-Item -ItemType Directory -Force -Path $tempRoot | Out-Null

function Resolve-Ffmpeg {
    if (-not [string]::IsNullOrWhiteSpace($FfmpegPath) -and (Test-Path $FfmpegPath)) {
        return $FfmpegPath
    }
    $cmd = Get-Command ffmpeg -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }

    $localTool = Join-Path $GameDir "tools\ffmpeg\bin\ffmpeg.exe"
    if (Test-Path $localTool) { return $localTool }

    Write-Host "시스템에 ffmpeg가 없어 휴대용 ffmpeg를 임시 폴더에 내려받습니다 (최초 1회)..." -ForegroundColor Cyan
    $zipPath = Join-Path $tempRoot "ffmpeg.zip"
    $url = "https://github.com/BtbN/FFmpeg-Builds/releases/download/latest/ffmpeg-master-latest-win64-gpl.zip"
    & curl.exe -L --progress-bar "$url" -o "$zipPath"
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $zipPath)) {
        throw "ffmpeg 다운로드에 실패했습니다. 네트워크 상태를 확인하거나 ffmpeg를 직접 설치해 주세요."
    }

    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $binDir = Join-Path $tempRoot "ffmpeg_bin"
    New-Item -ItemType Directory -Force -Path $binDir | Out-Null
    $zip = [System.IO.Compression.ZipFile]::OpenRead($zipPath)
    foreach ($e in $zip.Entries) {
        if ($e.Name -eq "ffmpeg.exe") {
            [System.IO.Compression.ZipFileExtensions]::ExtractToFile($e, (Join-Path $binDir "ffmpeg.exe"), $true)
            break
        }
    }
    $zip.Dispose()
    Remove-Item $zipPath -Force -ErrorAction SilentlyContinue
    $exe = Join-Path $binDir "ffmpeg.exe"
    if (-not (Test-Path $exe)) { throw "ffmpeg.exe 추출에 실패했습니다." }
    return $exe
}

try {
    $ffmpeg = Resolve-Ffmpeg
    Write-Host "사용할 ffmpeg: $ffmpeg" -ForegroundColor Green

    # Prepare clean font directory (only korean.ttf so libass emits no warnings)
    $fontWorkDir = Join-Path $tempRoot "font"
    New-Item -ItemType Directory -Force -Path $fontWorkDir | Out-Null
    Copy-Item $fontFile (Join-Path $fontWorkDir "korean.ttf") -Force
    $fontDirEsc = ($fontWorkDir -replace '\\', '/') -replace ':', '\:'
    $style = "FontName=NanumMyeongjo,FontSize=17,PrimaryColour=&H00FFFFFF,OutlineColour=&H00000000,BackColour=&H80000000,BorderStyle=1,Outline=1.6,Shadow=0.8,Alignment=2,MarginV=14"

    $srts = Get-ChildItem $srtRoot -Recurse -Filter "*.srt" | Sort-Object FullName
    Write-Host "총 $($srts.Count)개 한국어 자막(.srt)을 로컬 컷신 영상에 적용합니다..." -ForegroundColor Cyan

    # Extract needed original OGVs from assets\packs\mm*.videos.*.zip
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $ogvSrcRoot = Join-Path $tempRoot "ogv_src"
    $packsDir = Join-Path $GameDir "assets\packs"

    $byWorld = $srts | Group-Object { $_.Directory.Name }
    foreach ($grp in $byWorld) {
        $world = $grp.Name
        $wanted = $grp.Group | ForEach-Object { [System.IO.Path]::GetFileNameWithoutExtension($_.Name) }
        $wSrcDir = Join-Path $ogvSrcRoot $world
        New-Item -ItemType Directory -Force -Path $wSrcDir | Out-Null

        $packZips = Get-ChildItem $packsDir -Filter "$world.videos.*.zip" -ErrorAction SilentlyContinue
        if (-not $packZips) {
            Write-Warning "[$world] 원본 영상 팩($world.videos.*.zip)을 찾지 못해 건너뜁니다."
            continue
        }
        foreach ($pz in $packZips) {
            $zip = [System.IO.Compression.ZipFile]::OpenRead($pz.FullName)
            foreach ($e in $zip.Entries) {
                if ($e.FullName -match '^Cutscenes/(.+)\.ogv$') {
                    $stem = $matches[1]
                    if ($wanted -contains $stem) {
                        [System.IO.Compression.ZipFileExtensions]::ExtractToFile($e, (Join-Path $wSrcDir "$stem.ogv"), $true)
                    }
                }
            }
            $zip.Dispose()
        }
    }

    # Burn subtitles into languages\ko\worlds\<world>\videos\Cutscenes\<stem>.ogv
    $idx = 0; $encoded = 0; $skipped = 0
    foreach ($srt in $srts) {
        $idx++
        $world = $srt.Directory.Name
        $stem = [System.IO.Path]::GetFileNameWithoutExtension($srt.Name)
        $srcOgv = Join-Path $ogvSrcRoot "$world\$stem.ogv"
        if (-not (Test-Path $srcOgv)) {
            Write-Warning ("[{0,2}/{1}] 원본 없음(건너뜀): {2}/{3}.ogv" -f $idx, $srts.Count, $world, $stem)
            $skipped++
            continue
        }

        $outDir = Join-Path $koDir "worlds\$world\videos\Cutscenes"
        New-Item -ItemType Directory -Force -Path $outDir | Out-Null
        $outOgv = Join-Path $outDir "$stem.ogv"

        if ((Test-Path $outOgv) -and -not $Force) {
            Write-Host ("[{0,2}/{1}] 이미 존재함(건너뜀): {2}/{3}.ogv" -f $idx, $srts.Count, $world, $stem) -ForegroundColor DarkGray
            $skipped++
            continue
        }

        # Copy SRT to temp ASCII-safe path to avoid any non-ASCII path issues in libass
        $tmpSrt = Join-Path $tempRoot ("sub_{0:D2}.srt" -f $idx)
        Copy-Item $srt.FullName $tmpSrt -Force
        $srtEsc = ($tmpSrt -replace '\\', '/') -replace ':', '\:'

        # MM6-MM8 are 320x240 -> upscale to 640x480 for crisp Korean subtitles; MM9 is already HD/SD native
        if ($world -eq "mm9") {
            $vf = "subtitles='${srtEsc}':fontsdir='${fontDirEsc}':charenc=UTF-8:force_style='${style}'"
        } else {
            $vf = "scale=640:480:flags=lanczos,subtitles='${srtEsc}':fontsdir='${fontDirEsc}':charenc=UTF-8:force_style='${style}'"
        }

        Write-Host ("[{0,2}/{1}] 자막 합성 중: {2}/{3}.ogv ..." -f $idx, $srts.Count, $world, $stem)
        & $ffmpeg -y -hide_banner -loglevel error -i $srcOgv -vf $vf -c:v libtheora -q:v 7 -c:a copy $outOgv
        if ($LASTEXITCODE -ne 0) {
            throw "ffmpeg 인코딩 실패: $world/$stem.ogv"
        }
        $encoded++
    }

    Write-Host ""
    Write-Host "완료! (합성: ${encoded}개, 건너뜀: ${skipped}개)" -ForegroundColor Green
    Write-Host "이제 OpenYAMM.exe를 실행하면 MM6~MM9 컷신에 한국어 자막이 출력됩니다." -ForegroundColor Green
}
finally {
    if (-not $KeepTemp -and (Test-Path $tempRoot)) {
        Remove-Item $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}
