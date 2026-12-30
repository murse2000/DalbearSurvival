# Credits

## DALBEAR: Earth Defense / 달베어: 지구를 지켜라

- **기획·세계관·도메인**: [dalbear.com](https://dalbear.com)
- **엔진**: [Godot Engine 4.7.1](https://godotengine.org) (MIT License)
- **제작 연도**: 2026

---

## 아트

### 게임 전용 아트
- 플레이어 곰 '달베어' 스프라이트 및 애니메이션
- 달빛 수호대 선택 화면의 달베어, 별곰, 서리곰, 불꽃곰, 그림자곰 (`assets/art/ui/heroes.png`)
- 외계인과 중간·최종 보스, 챕터별 적 스프라이트 200장 (`assets/art/char/chapter_enemies/`)
- 8방향 플레이어 시트(정면·정면 대각·측면·후면 대각·후면)
- 파괴 가능 지형 29종 (기존 9종 + 신규 전선 전용 유물 20종)
- 20개 전선 환경: 달빛 숲, 군체 분화구, 모선 심장부, 잿빛 균열, 달의 뒷면,
  붉은 사막, 얼어붙은 호수, 독성 수렁, 강철 폐허, 달빛 성채, 심연 해구,
  태양 흑점, 성운 미궁, 종말 궤도, 새벽의 문, 거울 성운, 시간의 회랑,
  별의 무덤, 달빛 심장, 태초의 새벽
- 월드 타일, 수목, 바위, 외계 크리스탈, 크레이터/작물 원, 잔해, 표지판, 군체/모선 프롭
- 투사체/젬/하트/충격파/레벨 업 링 등 VFX 텍스처, 산성탄
- HUD/강화 카드 아이콘 34종 (진화 무기 8종 + 대시/궁극기 + 장비 8종 포함)
- 전선 선택 화면의 배경 그림 모음 (`assets/art/ui/fronts.png`, `assets/art/ui/cosmos.png`)
- 가로·세로 로비 배경 (`assets/art/ui/lobby.png`, `assets/art/ui/lobby_vertical.png`)
- 전투와 전장 정보에 쓰이는 적 스프라이트 모음 (`assets/art/char/invaders.png`)
- 와이드/폴드 화면용 블러 메뉴 배경 (타이틀 원화에서 파생)

생성 스크립트: `tools/gen_characters.py`, `tools/gen_aliens.py`, `tools/gen_expansion.py`,
`tools/gen_world.py`, `tools/gen_fx_ui.py`, `tools/gen_evo_icons.py`, `tools/gen_ability_icons.py`,
`tools/gen_equipment_icons.py`, `tools/gen_friends.py`, `tools/gen_new_stages.py`,
`tools/gen_new_content.py`, `tools/gen_relics.py`, `tools/gen_stage_thumbs.py`,
`tools/gen_menu_backdrop.py`, `tools/gen_chapter_enemies.py`
(Python + Pillow로 절차 생성, 결과물은 `assets/art/`)

### 이미지 생성 도구
- OpenAI ImageGen을 이용해 달곰과 적, 로비, 전선의 픽셀 아트를 제작했습니다.
- 게임의 달곰 로비 원화를 바탕으로 OpenAI ImageGen으로 아이콘과 홍보 배너를 제작했습니다.
- Windows 아이콘, Android 런처 아이콘과 Google Play 아이콘은 같은 달곰 얼굴을 사용합니다.
- 스토어 스크린샷은 Godot에서 실행한 게임 화면입니다.

### Kenney UI Pack - Pixel Adventure (CC0 1.0)
- 제작: [Kenney](https://kenney.nl/assets/ui-pack-pixel-adventure)
- 버튼과 패널 테두리용 타일의 색상을 조정했습니다.
- 라이선스: `assets/ui/pixel_adventure/LICENSE.txt`

### Kenney Particle Pack (CC0 1.0)
- 제작: Kenney Vleugels ([kenney.nl](https://kenney.nl/assets/particle-pack))
- 사용 파일: star, spark, flare, magic, circle, smoke, muzzle, slash, dirt, symbol 등
- 위치: `assets/particles/`
- 라이선스: `assets/particles/LICENSE_kenney.txt` (CC0 1.0)
- 감사: Indigo Ray, Craig Nisbet, Zoltan Erdokovy, Heliagon, ThreeDee, Killst4r, Tim2501

---

## 폰트

### Galmuri11 (SIL Open Font License 1.1)
- 제작: Lee Minseo (quiple) · [github.com/quiple/galmuri](https://github.com/quiple/galmuri)
- 파일: `assets/fonts/Galmuri11.ttf`
- 라이선스 전문: `assets/fonts/OFL.md`
- 한국어 픽셀 UI에 사용했습니다.

---

## 2D 조명

### Lit - 2D Lighting Engine (MIT License)
- 제작: Shawn Deprey / Fading Lantern Games · [github.com/shawndeprey/lit](https://github.com/shawndeprey/lit)
- 위치: `addons/lit/`
- 라이선스 전문: `addons/lit/LICENSE`
- Windows Forward+ 빌드의 광원·그림자·라이트 버스트에 사용했습니다.
- Android GL Compatibility 빌드는 엔진 내장 `CanvasModulate`/`PointLight2D` 폴백을 사용합니다.

---

## 사운드

- OpenAI Sound로 이 프로젝트를 위해 새로 만든 음악과 효과음을 사용합니다. 반복 구간과 음량을 편집하고 일부 효과음은 여러 소리를 겹쳐 구성했습니다.
- **캠프 · 달빛 모닥불** — 50초 루프
- **일반 전투 · 별사탕 추격전** — 64초 루프
- **얼음과 별빛 전장 · 유리별 미로** — 48초 루프
- **사막과 폐허 전장 · 태양의 톱니** — 48초 루프
- **전투 타악기 · 달리는 발자국** — 16초 루프. 적이 접근하거나 체력이 낮을 때 전장 음악에 합류합니다.
- **달곰별 인사와 치명타** — 달베어, 별곰, 서리곰, 불꽃곰, 그림자곰 인사와 치명타 효과음.
- **보스전 · 달숲의 수호자** — 40초 루프
- **효과음**: 발사, 타격, 처치, 픽업, 회복, 피격, 레벨 업, 클릭, 레이저, 펄스, 보스, 승리, 패배, 대시, 궁극기.
- **전투 기술 효과음**: 성운 연쇄, 생명 회로, 유성 낙하와 착탄, 중력 흡인과 폭발, 참격 파동.
- **위험 알림**: 자폭, 돌진, 산성탄, 나선 탄막, 광선, 피격 임박, 지중 출현, 순간 이동, 내려찍기, 소환, 일제 사격, 저체력 심박음.
- **심박음**: 체력 30%와 10% 경고는 `assets/audio/warn_heart.wav`의 재생 속도와 음량을 달리해 구분합니다.
- **소환 연출음**: 차지 상승음, 개봉음, 전설 등급 전용 개봉음.

---

## Android 게임 서비스

- GodotPlayGameServices 3.4.0 (MIT License), Copyright (c) 2023 Jacob Ibáñez Sánchez
- 라이선스 전문은 `addons/GodotPlayGameServices/LICENSE`에 있습니다.

## 기타

- 게임 코드, 원본 아트, 원본 사운드: © 2026 dalbear.com.
- 외부 에셋과 플러그인에는 각각 위에 명시된 CC0, OFL, MIT 라이선스가 적용됩니다.
- Godot 엔진과 그 기본 리소스는 Godot Engine의 MIT 라이선스를 따릅니다.

전체 제3자 라이선스 고지는 `THIRD_PARTY_NOTICES.md`를 참고하세요.
