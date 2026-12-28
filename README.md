# 여우와 잊힌 글자

언니가 부르던 자장가가 끊어진 밤, 작은 여우가 되어 달빛 숲과 뒤바뀐 집, 촛불 지하실, 시계탑을 헤매는 어두운 동화 메트로브레이니아입니다. 얻는 능력이 없습니다. 모든 행동은 처음부터 되고, 길을 여는 것은 알게 된 것뿐입니다.

**해 보기:** https://foxletter.vercel.app (방 16개, 키보드·터치·게임패드)

## 조작

| 키 | 하는 일 |
|---|---|
| A / D | 이동 |
| Space | 점프 |
| J | 공격 |
| E | 살펴보기, 말 걸기 |
| M | 지도 |
| B | 수첩 |
| Esc | 일시정지 |

K와 C는 직접 눌러 보며 알아 가는 키입니다. 설정에서 바꿀 수 있습니다.

## 저장소 안내

| 위치 | 내용 |
|---|---|
| `scripts/mv/` | 이 게임의 코드(Godot 4.7.2, GDScript) |
| `data/rooms/` | 방 16개의 배치 |
| `localization/` | 화면 문구 |
| `assets/fox/` | 이 게임의 그림과 소리 |
| `test/` | 자동 시험 |
| `docs/KNOWLEDGE_DESIGN.md` | 퍼즐 설계. **풀이가 들어 있습니다** |
| `docs/MANUS_TEMPLATE.md` | 게임을 시작할 때 쓴 Manus 견본의 설명서(영어) |

`assets/template/`과 `scripts/`의 나머지 파일은 견본에서 온 것이고, 그중 일부를 이 게임도 씁니다.

## 켜기와 시험

Godot 4.7.2로 `project.godot`을 엽니다. 자동 시험은 Godot 4.7.2와 Node.js 22 환경에서 다음처럼 실행합니다.

```sh
npm run test:checks
npm run test:contract
npm run test:audio
npm run test:audio-completion
```

`test:contract`는 현재 메트로브레이니아의 방 진행, 지식 잠금, 지름길과 보스 규칙을 검증합니다.

## 웹에 올리기

사이트는 `main`이 아니라 `vercel` 가지에서 나갑니다. `vercel` 가지에는 Godot의 Web 내보내기 결과만 있습니다. `main`을 고친 뒤 다시 내보내서 `vercel` 가지에 넣어야 사이트가 바뀝니다. `main`에 올릴 때 Vercel에 뜨는 실패 표시는 게임 사이트에 영향을 주지 않습니다.

## 알아 둘 점

개발은 AI와 함께 했습니다. Godot 엔진의 이용 조건은 `site/THIRD_PARTY_NOTICES.txt`에, 글꼴의 이용 조건은 글꼴 옆 `*-OFL.txt`에 있습니다.
