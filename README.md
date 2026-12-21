![OpenYAMM Korean](Title.png)

# OpenYAMM 한국어 패치 (`OpenYAMM-Korean`)

> **배포 페이지 (우리들의 작은 게임방)**: https://akuma815.github.io/games/OpenYAMM-Korean/

> [!IMPORTANT]
> **🎉 OpenYAMM 3.21부터 한국어 번역과 컷신 자막 22개가 공식 내장되었습니다! ([PR #171](https://github.com/pjasicek/openyamm/pull/171))**  
> **OpenYAMM 3.21 이상**을 사용 중이라면 **별도의 패치를 설치할 필요가 없습니다.**  
> 게임 내 **Settings → Interface → Language**에서 **`한국어`**를 선택하면 공식 업데이터가 한국어 팩과 자막 컷신을 자동으로 내려받아 적용합니다.  
> *(이 저장소는 OpenYAMM 3.20 이하 구버전용 설치기 보관 및 향후 공식 업스트림 오역 수정·윤문 기여용으로 유지됩니다.)*

[OpenYAMM](https://github.com/pjasicek/openyamm) 공식 다국어 언어 팩(`.po` + UTF-8 TrueType 폰트 + 로컬 컷신 자막 합성) 규격으로 제작된 **한국어 패치**입니다.  
게임 실행 파일(`OpenYAMM.exe`)을 개조하지 않으므로 공식 업데이터와 충돌 없이 안전하게 사용할 수 있습니다.

---

## 설치 방법 (OpenYAMM 3.20 이하 구버전용)

1. [**Releases**](../../releases) 페이지에서 최신 **`OpenYAMM-KR-Setup-v*.exe`**(약 3.5 MB)를 다운로드하여 실행합니다.
2. **OpenYAMM 설치 폴더**(`OpenYAMM.exe`와 `app` 폴더가 있는 경로)를 확인하거나 `찾아보기`로 선택합니다.
3. **컷신 영상 한국어 자막 옵션**을 선택합니다:
   - **체크 (기본값)**: PC에 이미 설치된 MM6–MM9 원본 컷신 22개에 한국어 자막(나눔명조)을 로컬에서 자동 합성합니다. (별도 190 MB 영상 다운로드 불필요, FFmpeg 미설치 시 약 120 MB 휴대용 도구를 자동 다운로드 후 정리)
   - **체크 해제**: 컷신 합성을 건너뛰고 게임 텍스트·UI·나눔명조 폰트만 2초 만에 빠르게 설치합니다. (이미 합성된 컷신이 있으면 그대로 보존)
4. **`설치`**를 누르면 기존 세이브와 설정을 유지한 채 `<OpenYAMM>\languages\ko\`에 직접 설치되며, 평소처럼 **`OpenYAMM.exe`**를 실행하시면 바로 한국어로 플레이할 수 있습니다.

---

## 번역 및 기능 지원 범위 (OpenYAMM 3.20 기준)

> [!NOTE]
> 본 패치는 기존 커뮤니티 번역본을 기반으로 **AI 번역을 활용해 누락분 번역과 문체 윤문을 진행**한 결과물입니다.  
> 아래 표의 **100%는 번역 누락(미번역 항목)이 없다는 의미**이며, 모든 대사가 완벽히 검수 완료되었다는 뜻은 아닙니다. 대사 전체에 대한 지속적인 인게임 검수가 필요하며, 오역이나 어색한 표현을 발견하시면 [Issues](../../issues)로 제보해 주세요.

| 항목 | 커버리지 (누락 기준) | 세부 내용 |
|---|---:|---|
| **공용 엔진 / UI / 설정 / MAW / MMMerge** | **100%** (누락 0) | `engine.po` (19,704건, 바의 부상 시나리오·신규 4개 직업·비전/소환 마법·둠폴·MM6 복원 주문 통합) — 정중한 판타지 존댓말체 1차 윤문 |
| **Might and Magic VI – IX** | **100%** (누락 0) | `mm6.po` · `mm7.po` · `mm8.po` · `mm9.po` (총 8,121건, 퍼즐·암호 보존) |
| **World of Xeen / Hesper** | **100%** (누락 0) | `xeen.po` (7,791건) · `hesper.po` (832건) |
| **컷신 영상 한국어 자막** | **22 / 22** | MM6(3) · MM7(10) · MM8(6) · MM9(3) — 원본 오디오 기준 누락 보완 완료 |
| **한글 폰트** | **적용 완료** | 나눔명조 (`NanumMyeongjo-Regular.ttf`, SIL OFL 1.1, `glyph_scale: 0.80`) |

### 알려진 사항
- 공식 OpenYAMM 3.20 이하 구버전에서는 엔진 구조상 대사/전투 로그에 동적 삽입되는 일부 기본 파티원 이름 및 MM8 여관 고용 화면의 이름란이 영문으로 표시될 수 있습니다. (**OpenYAMM 3.26 이상에서 공식 해결 완료** — [Issue #84](https://github.com/pjasicek/openyamm/issues/84))

---

## 유지보수 워크플로우 (관리자용)

### 1) OpenYAMM 신규 버전 대응 (`.pot` 증분 병합)
```powershell
.\scripts\sync_upstream.ps1 -Ref main
# 특정 버전 태그 지정 예: .\scripts\sync_upstream.ps1 -Ref 3.11
```
기존 번역을 100% 유지하면서 새로 추가·변경된 문자열만 `languages/ko/text/*.po`에 반영합니다.

### 2) 미번역 추출 / 반영 / 문자셋 갱신
```powershell
.\scripts\po_tools.ps1 -Action stats
.\scripts\po_tools.ps1 -Action export -Domain engine -File "work\new\todo" -BatchSize 200
.\scripts\po_tools.ps1 -Action apply -Domain engine -File "work\new\done_batch*.json"
.\scripts\po_tools.ps1 -Action charset
```

### 3) 로컬 EXE 인스톨러 빌드 및 자동 릴리즈
```powershell
.\scripts\build_review_setup.ps1 -Version "v3.20-kr.1"
```
GitHub에 `v*` 태그를 푸시하면 GitHub Actions(`.github/workflows/release.yml`)가 자동으로 **`OpenYAMM-KR-Setup-<tag>.exe`**와 `SHA256SUMS.txt`를 빌드해 Release에 게시합니다.

---

## 크레딧 및 라이선스
기반 번역 출처 및 폰트 라이선스(SIL OFL 1.1)는 [CREDITS.md](CREDITS.md)를 참고하세요.
