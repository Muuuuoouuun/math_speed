# Brain Math

닌텐도식 두뇌 트레이닝 감성과 Firebase 서버리스 아키텍처를 결합한 모바일 수학 훈련 앱의 초기 구현입니다.

## 구조

- `app/`: Flutter 클라이언트 코드
- `functions/`: Firebase Cloud Functions 2nd gen
- `docs/`: 아키텍처 및 데이터 설계 문서 (UI 규칙은 `docs/ui-design-system.md`, 시안 병합은 `docs/design-merge.md`)
- `firestore.rules`: Firestore 보안 규칙
- `firestore.indexes.json`: Firestore 인덱스 정의

## 현재 포함된 범위

- 난이도 1~10 수학 문제 생성 엔진
- 속도/정확도/콤보 기반 브레인 점수 계산기
- 손글씨 입력 캔버스와 ML Kit 연동용 서비스 래퍼 (답은 손글씨로만 냅니다. 객관식·키보드 입력 없음)
- 랭크 세션 생성 / 제출 / 집계 갱신용 Cloud Functions 골격
- 학교/지역/전체 리더보드 집계 스키마
- 숫자 팡팡의 무대 구조에 손글씨 입력을 합친 UI 디자인 시스템과 시작 → 플레이 → 결과 화면 흐름 ([병합 기록](docs/design-merge.md))
- 랭크전 진행 화면과 학교/지역/전체 리더보드 표시
- 4종 시간제 랭크전과 별도 시간제 순위
- 연습 모드: 맞게 쓰면 자동으로 다음 문제, 5연속부터 불꽃(회복 시간 증가), 넘기기, 난이도별 최고 기록, 결과의 다시 볼 문제

## 두 가지 랭크전

| 방식 | 서버 API | 규칙 | 전체 순위 묶음 |
| --- | --- | --- | --- |
| 10레벨 랭크전 | `createRankedSession` / `submitRankedSession` | 서버가 정한 문항 수를 모두 채점 | `all` |
| 시간제 랭크전 | `createTimeAttackSessionV2` / `submitTimeAttackSessionV2` | 4종 모드, 정답 시 시간 회복 | `time-attack-all` |

시간제 랭크전은 최대 400답안 또는 9분에 종료해 세션 만료 전에 제출합니다.
두 방식은 점수 계산과 최고점·순위 집계를 분리합니다. 연습 모드는 연결 없이도 사용할 수 있습니다.

## 주의: 문제 생성기는 서버와 클라이언트가 똑같아야 합니다

랭크전은 서버가 준 시드로 클라이언트가 문제를 만들고, 채점할 때 서버가 **같은
시드로 문제를 다시 만들어** 대조합니다. 두 구현이 한 글자라도 어긋나면 플레이어가
푼 문제와 서버가 채점하는 문제가 달라져 전부 오답 처리됩니다.

- 서버: `functions/src/mathEngine.ts`
- 클라이언트: `app/lib/features/game/domain/ranked_problem_generator.dart`

한쪽을 고치면 반드시 다른 쪽도 같이 고치고, 기준값을 다시 뽑아
`app/test/ranked_problem_generator_test.dart`를 갱신해 주세요.
이 테스트가 시드 12종 × 레벨 1~10, 1,700여 문제를 서버 출력과 1:1로 대조합니다.

시간제 엔진은 `functions/src/gameEngine.ts`와 앱의 `features/time_attack/domain/`에 있습니다.
`shared/engine_golden.json`을 양쪽 테스트에서 확인하며, 의도적으로 규칙을 바꿀 때만
`functions/`의 `npm run golden`으로 기준값을 다시 생성합니다.

기준값은 서버 코드를 그대로 실행해서 뽑습니다.

```bash
node --experimental-strip-types <러너>.mts   # generateSessionProblems를 호출해 JSON 출력
```

## 검증

```bash
cd app
flutter pub get
flutter analyze
flutter test
```

위젯 테스트는 작은 폰부터 태블릿까지 세 가지 화면 크기에서 화면을 그려 보며
레이아웃이 넘치지 않는지 확인합니다.

### 서버와 함께 확인하기

랭크전은 서버 없이는 반쪽만 검증됩니다. 에뮬레이터로 실제 Cloud Functions를 띄워
한 판을 돌려 볼 수 있습니다.

```bash
cd functions
npm ci
npm run build
npm test
npm run serve   # 빌드 후 에뮬레이터까지 띄웁니다 (firebase-tools는 npx로 받습니다)
```

Firestore 권한 규칙은 저장소 루트에서 로컬 에뮬레이터로 검증합니다.

```bash
npx firebase-tools emulators:exec --only firestore --project demo-brain-math-rules "node scripts/test-firestore-rules.mjs"
```

이 검증은 프로필 생성, 권한 필드 수정·삭제, 서버 점수 필드 추가가 차단되는지 확인합니다.

띄운 뒤 익명 로그인 → `upsertPlayerProfile` → `createRankedSession` →
`submitRankedSession` 순서로 호출하면 한 판이 그대로 재현됩니다. 이때 받은 응답을
붙여 넣은 계약 테스트가 `app/test/ranked_contract_test.dart`에 있어서, 서버가 필드
이름이나 타입을 바꾸면 클라이언트 테스트가 먼저 깨집니다.

## 다음 실행 권장 순서

1. `app/`에서 Flutter 네이티브 셸 생성 및 Firebase 연결
2. `functions/`에서 의존성 설치 후 Emulator로 서버 로직 검증
3. FlutterFire 설정 파일과 ML Kit 모델 선다운로드 플로우 추가

## 참고

이 워크스페이스는 비어 있는 상태에서 시작했기 때문에, 현재 커밋은 "실행 가능한 설계 골격 + 핵심 도메인 로직"에 집중했습니다.

