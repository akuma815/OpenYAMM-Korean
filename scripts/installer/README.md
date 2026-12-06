# OpenYAMM 3.10 한국어 검토판

64비트 Windows에서 `OpenYAMM-3.10-Korean-Review-Setup.exe`를 실행하고 `app` 폴더가 있는 OpenYAMM 3.10 설치 위치를 선택합니다. 설치가 끝나면 설치 폴더에 생긴 **OpenYAMM 한국어 검토판** 바로가기로 실행합니다.

설치 프로그램에는 한국어 번역 카탈로그 8개, 한글 글꼴, MM6~MM9 컷신 자막 22개가 들어 있습니다. 컷신은 설치된 영상에서 자막판을 생성합니다. 기존 FFmpeg를 선택하면 오프라인으로 설치할 수 있습니다. 자동 다운로드는 Gyan.dev의 FFmpeg 9.1을 사용하고, 내려받은 파일의 SHA-256을 확인합니다. [FFmpeg 배포처](https://www.gyan.dev/ffmpeg/builds/#release-builds)

검토판은 설치 폴더의 `KoreanReview-3.10`에 번역과 검토용 설정·저장을 둡니다. 같은 검토 프로필에 다시 설치하면 이전 한국어 팩은 `patch-backups`에 보관되고 기존 설정을 사용합니다. 검토 프로필의 언어를 바꾼 경우 게임 설정에서 한국어를 선택할 수 있습니다. 게임은 설치된 공식 3.10 엔진을 실행하므로 별도 패치 엔진이 필요한 지도 핀, 이름 조합 등의 수정은 이 검토판의 범위 밖입니다.

설치 경로에 한글 등 비ASCII 문자가 있으면 전용 실행 도구가 게임이 실행되는 동안만 빈 드라이브 문자를 사용합니다. 이는 공식 3.10 엔진의 Windows 경로 처리를 위한 것입니다.

## 설치 프로그램 다시 만들기

작업 폴더에서 Windows PowerShell로 실행합니다.

```powershell
.\scripts\build_review_setup.ps1
```

결과는 `dist/OpenYAMM-3.10-Korean-Review-Setup.exe`이며 빌드 스크립트가 SHA-256을 출력합니다. 최신 검토본을 만들 때는 `languages/ko`의 PO와 `work/subtitles/srt_raw`의 SRT를 갱신한 뒤 다시 빌드합니다.

검증 자동화에서는 다음과 같이 전체 설치를 실행할 수 있습니다. `--ffmpeg`를 생략하면 검토자가 보는 자동 다운로드 경로를 사용합니다.

```powershell
$setup = (Resolve-Path .\dist\OpenYAMM-3.10-Korean-Review-Setup.exe).Path
Start-Process $setup -ArgumentList '--install "D:\OpenYAMM" --log "D:\review-install.log"' -Wait -PassThru
```
