# OpenYAMM 한국어 이식 및 커버리지 분석 보고서

- **업스트림 템플릿 기준**: `pjasicek/openyamm` `main` (`assets_dev/languages/templates/*.pot`)
- **기존 번역 소스**: `munument1/MightAndMagic678-OpenYAMM-KR` (`korean-localization` 브랜치 `korean/translations/ko.po`)
- **생성된 한글 문자셋 크기**: 1409자 (`languages/ko/engine/fonts/truetype/korean.charset.txt`)

## 1. 도메인별 매칭률 요약

| 도메인 | 전체 항목 | 이식 완료 (정확) | 이식 완료 (공백정규화) | 미번역 | 번역률 | 토큰 불일치 제외 | 다중 번역 충돌 |
|---|---:|---:|---:|---:|---:|---:|---:|
| `engine.po` | 18,286 | 13,513 | 425 | 4,348 | 76.2% | 0 | 327 |
| `mm6.po` | 513 | 321 | 0 | 192 | 62.6% | 0 | 0 |
| `mm7.po` | 218 | 105 | 1 | 112 | 48.6% | 0 | 0 |
| `mm8.po` | 199 | 151 | 0 | 48 | 75.9% | 0 | 0 |
| `mm9.po` | 7,130 | 8 | 0 | 7,122 | 0.1% | 0 | 0 |
| `xeen.po` | 7,521 | 10 | 1 | 7,510 | 0.1% | 0 | 0 |
| `hesper.po` | 828 | 0 | 0 | 828 | 0.0% | 0 | 0 |
| **합계** | **34,695** | **14,108** | **427** | **20,160** | **41.9%** | **0** | **327** |

## 2. `engine.po` 미번역 영역별 분포

| 영역 | 미번역 항목 수 |
|---|---:|
| C++ (game/engine) | 2,574 |
| Rulesets (MAW/MMMerge) | 849 |
| UI & Settings YAML | 499 |
| Data Tables | 400 |
| Lua Events | 26 |

## 3. 생성된 검토 파일

- `reports/conflicts.tsv`: 기존 번역에서 동일 영어 원문에 서로 다른 번역이 2개 이상 존재했던 항목 (최빈값 자동 선택됨)
- `reports/rejected_token_mismatches.tsv`: 플레이스홀더(`{...}`), printf(`%s`/`%d`), 스토리 코드(`%01`), 색상 코드(`00000`) 불일치로 안전하게 제외된 항목
