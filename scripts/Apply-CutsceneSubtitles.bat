@echo off
chcp 65001 >nul
echo ============================================================
echo   OpenYAMM 한국어 컷신 자막 자동 합성 도구 (MM6 ~ MM9)
echo ============================================================
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0languages\ko\Apply-CutsceneSubtitles.ps1" -GameDir "%~dp0."
echo.
pause
