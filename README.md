# OpenYAMM Korean Localization (`languages/ko`)

[OpenYAMM](https://github.com/pjasicek/openyamm) 공식 다국어 언어 팩(`.po` + UTF-8 TrueType 폰트 + 컷신 자막 오버레이) 규격으로 제작된 **한국어 패치** 저장소입니다.  
엔진 바이너리 수정 없이 공식 OpenYAMM 3.10+ 빌드에 그대로 적용되며, 공식 자동 업데이터와 충돌하지 않습니다.

## 설치 방법 (플레이어용)

1. [Releases](../../releases)에서 최신 **`OpenYAMM-KR-Core-v*.zip`** 파일(약 3.4 MB)을 다운로드합니다.
2. OpenYAMM 설치 폴더(`OpenYAMM.exe`와 `settings.ini`가 있는 경로)에 압축을 풀어 `languages\ko\` 폴더가 위치하도록 합니다.
3. *(선택 — MM6~MM9 컷신 한국어 자막)* OpenYAMM 설치 폴더에 풀린 **`Apply-CutsceneSubtitles.bat`**을 더블클릭합니다.
   - 별도의 190 MB 영상 다운로드 없이, PC에 이미 설치된 `assets\packs\` 원본 컷신에 동봉된 22개 한국어 `.srt` 자막을 나눔명조 폰트로 로컬에서 자동 합성합니다. (시스템에 `ffmpeg`가 없으면 임시 폴더에 휴대용 `ffmpeg`를 자동 다운로드 후 작업 완료 시 정리합니다.)
4. `settings.ini`의 `[gameplay]` 섹션에 아래 줄을 추가하고 게임을 실행합니다. (또는 게임 내 `Settings → Interface → Language`에서 `한국어` 선택 후 재시작)
   ```ini
   [gameplay]
   language=ko
   ```

## 지원 범위

- **공용 엔진 / UI / 설정 / MAW / MMMerge**: `engine.po` (100%)
- **Might and Magic VI / VII / VIII / IX / Hesper / World of Xeen**: `mm6.po`, `mm7.po`, `mm8.po`, `mm9.po`, `hesper.po`, `xeen.po` (전체 100%, 총 35,006건)
- **컷신 영상 한국어 자막**: MM6(3) · MM7(10) · MM8(6) · MM9(3) 전체 22개 완료 (나눔명조 하드서브)
- **폰트**: 나눔명조 (`NanumMyeongjo-Regular.ttf`, SIL OFL 1.1, `glyph_scale: 0.80`)

## 유지보수 워크플로우 (관리자용)

### 1) OpenYAMM 신규 버전 대응 (`.pot` 증분 병합)
```powershell
.\scripts\sync_upstream.ps1 -Ref main
# 또는 특정 태그 지정: .\scripts\sync_upstream.ps1 -Ref 3.11
```
기존 번역을 모두 보존한 채 새로 추가되거나 변경된 문자열만 `languages/ko/text/*.po`에 반영합니다.

### 2) 미번역 추출 / 반영 / 문자셋 갱신 / 로컬 배포
```powershell
.\scripts\po_tools.ps1 -Action stats
.\scripts\po_tools.ps1 -Action export -Domain engine -File "work\new\todo" -BatchSize 200
.\scripts\po_tools.ps1 -Action apply -Domain engine -File "work\new\done_batch*.json"
.\scripts\po_tools.ps1 -Action charset
.\scripts\po_tools.ps1 -Action deploy -DeployTarget "E:\OpenYAMM\languages\ko"
```

### 3) 릴리즈 패키지 생성
```powershell
# 텍스트 + 폰트 코어 패치만 빌드
.\scripts\build_release.ps1 -Version "v3.10-kr.1"

# 컷신 영상 패치까지 함께 빌드 (dist/ 생성)
.\scripts\build_release.ps1 -Version "v3.10-kr.1" -IncludeCutscenes
```
GitHub에 `v*` 태그(예: `v3.10-kr.1`)를 푸시하면 GitHub Actions(`.github/workflows/release.yml`)가 자동으로 `OpenYAMM-KR-Core-<tag>.zip`과 `SHA256SUMS.txt`를 빌드해 Release를 게시합니다.

## 크레딧 및 라이선스
자세한 출처와 폰트 라이선스(SIL OFL 1.1)는 [CREDITS.md](CREDITS.md)를 참고하세요.
