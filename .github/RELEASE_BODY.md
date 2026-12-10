## OpenYAMM 3.13 한국어 패치

[OpenYAMM](https://github.com/pjasicek/openyamm) 공식 다국어 언어 팩(`.po` + UTF-8 TrueType 폰트) 규격으로 제작된 **Windows용 원클릭 한국어 패치 설치 파일**입니다.  
게임 실행 파일(`OpenYAMM.exe`)을 개조하지 않으므로 공식 업데이터와 충돌 없이 기존 세이브·설정을 그대로 유지하며 사용할 수 있습니다.

> [!NOTE]
> 본 패치는 기존 커뮤니티 번역본을 기반으로 **AI 번역을 활용해 누락분 번역과 문체 윤문을 진행**한 결과물입니다.  
> 아래의 **100% 커버리지는 번역 누락(미번역 항목)이 없다는 의미**이며, 모든 대사의 번역 품질이 완벽히 검수 완료되었다는 뜻은 아닙니다. 대사 전체에 대한 지속적인 인게임 검수가 필요하며, 오역·어색한 표현을 발견하시면 [Issues](https://github.com/akuma815/OpenYAMM-Korean/issues)로 제보해 주세요.

---

### v3.13-kr.1 변경 사항
- **OpenYAMM 3.12 · 3.13 신규 문자열 343건 번역 추가**
  - `engine.po` (187건): 신규 10번째 마법 학파 **비전 마법(Arcane Magic)** 주문 11종·길드·교관·설명, 퀘스트 마커, HUD 크기·맵 음악 반복·시체 유지 설정, 게임패드 진동·퀵스펠·A/B 스왑, 상태 이상 팝업, 업데이터·MAW 크레딧, 음성 성격 태그
  - `xeen.po` (153건): v3.13에서 번역 가능하도록 열린 Xeen 고유 유물·장비 이름 및 설명, 보상 문구, 거울 답변 등
  - `mm7.po` (1건), `hesper.po` (2건) 추가 반영
- 한글 문자셋(`korean.charset.txt`) 1,916자 재생성

### 주요 포함 내용
- **전 월드 텍스트 미번역 0건 (총 35,504건 커버리지 100%)**
  - 공용 엔진 / UI / 설정 / MAW / MMMerge (`engine.po`)
  - **Might and Magic VI · VII · VIII · IX** (`mm6.po`, `mm7.po`, `mm8.po`, `mm9.po`)
  - **World of Xeen · Hesper** (`xeen.po`, `hesper.po`)
  - M&M 공식 세계관 용어 통일 및 NPC 대사(인사말·소문·본문 대화) **정중한 판타지 존댓말체** 1차 윤문
- **나눔명조 한글 폰트 적용** (`NanumMyeongjo-Regular.ttf`, SIL OFL 1.1, `glyph_scale: 0.80` 행간 최적화)
- **MM6–MM9 컷신 영상 한국어 자막 22개 자동 합성 지원 (선택 옵션)**
  - MM6(3) · MM7(10) · MM8(6) · MM9(3) — 원본 오디오 기준 누락 대사 보완 완료
  - 190 MB 대용량 영상 다운로드 없이 로컬 원본 컷신에 자막을 직접 입혀 설치

---

### 설치 방법
1. 아래 **Assets**에서 **`OpenYAMM-KR-Setup-*.exe`** (약 3.5 MB)를 다운로드해 실행합니다.
   *(Windows SmartScreen 경고가 뜨면 `추가 정보` → `실행`을 클릭하세요.)*
2. **OpenYAMM 설치 폴더**(`OpenYAMM.exe`와 `app` 폴더가 있는 경로)를 확인하거나 `찾아보기`로 선택합니다.
3. **컷신 자막 합성 옵션**을 선택합니다:
   - **체크 (기본값)**: MM6–MM9 컷신 22개에 한국어 자막을 로컬에서 자동 합성합니다. (최초 1회 약 3–5분 소요, FFmpeg 미설치 시 약 120 MB 휴대용 도구를 자동 다운로드 후 임시 파일 정리)
   - **체크 해제**: 컷신 합성을 건너뛰고 텍스트·폰트만 2초 만에 설치합니다. (이미 합성된 컷신이 있으면 보존)
4. **`설치`**를 누르면 `<OpenYAMM>\languages\ko\`에 직접 설치되고 `settings.ini`에 `language=ko`가 자동 반영됩니다.
5. 평소처럼 **`OpenYAMM.exe`**를 실행해 한국어로 플레이하시면 됩니다!

---

### 알려진 사항
- 공식 OpenYAMM 3.13 엔진 구조상 대사/전투 로그에 동적 삽입되는 일부 기본 파티원 이름 및 MM8 여관 고용 화면의 이름란은 영문으로 표시될 수 있습니다. (**공식 업스트림 [Issue #84](https://github.com/pjasicek/openyamm/issues/84)에 개선 제보 완료**)
- 영어로 되돌리려면 게임 내 **설정 → 인터페이스 → 언어**에서 `영어`를 선택하고 재시작하세요.

### 크레딧 & 라이선스
- 기반 번역 및 MM6–MM8 자막 원본: [`munument1/MightAndMagic678-OpenYAMM-KR`](https://github.com/munument1/MightAndMagic678-OpenYAMM-KR)
- 한글 폰트: 나눔명조 (Naver Corp., SIL Open Font License 1.1)
