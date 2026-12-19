import 'package:brain_math/core/bootstrap/app_environment.dart';
import 'package:brain_math/core/theme/app_theme.dart';
import 'package:brain_math/features/game/data/practice_record_store.dart';
import 'package:brain_math/features/game/domain/game_mode.dart';
import 'package:brain_math/features/game/presentation/brain_training_page.dart';
import 'package:brain_math/features/profile/domain/player_profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 화면 크기를 바꿔 가며 확인합니다. RenderFlex 오버플로가 나면 테스트가
/// 곧바로 실패하므로, 이 목록이 레이아웃 회귀를 막아 줍니다.
const List<Size> _screens = <Size>[
  Size(320, 568), // 작은 폰
  Size(430, 932), // 큰 폰
  Size(834, 1194), // 태블릿
];

/// 라운드 타이머는 프레임이 아니라 실제 시계를 보기 때문에, 결과 화면까지 가려면
/// 시계를 갈아 끼워야 합니다.
class _FakeClock {
  DateTime value = DateTime.utc(2026, 1, 1, 9);
  DateTime call() => value;
  void advance(Duration duration) => value = value.add(duration);
}

Widget _app({
  bool online = false,
  PlayerProfile? profile,
  _FakeClock? clock,
  PracticeRecordStore? store,
}) {
  return MaterialApp(
    theme: AppTheme.light(),
    home: BrainTrainingPage(
      environment: AppEnvironment(firebaseReady: online),
      profile: profile,
      clock: clock?.call,
      recordStore: store ?? InMemoryPracticeRecordStore(),
    ),
  );
}

/// 화면에 보이는 문제("7 + 5" 같은 단순계산)를 읽어 정답을 계산합니다.
int _visibleAnswer(WidgetTester tester) {
  final pattern = RegExp(r'^(\d+) ([+-]) (\d+)$');
  for (final widget in tester.widgetList<Text>(find.byType(Text))) {
    final match = pattern.firstMatch(widget.data ?? '');
    if (match == null) continue;
    final a = int.parse(match.group(1)!);
    final b = int.parse(match.group(3)!);
    return match.group(2) == '+' ? a + b : a - b;
  }
  throw StateError('문제를 찾지 못했어요');
}

Future<void> _typeAnswer(WidgetTester tester, String value) async {
  final field = find.byType(TextField);
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
  await tester.pump();
}

const PlayerProfile _profile = PlayerProfile(
  uid: 'uid-1',
  displayName: '연필이',
  schoolId: 'seoul-junior',
  regionCode: 'KR-11',
  grade: 4,
);

Future<void> _setScreen(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

/// 마스코트가 계속 흔들리기 때문에 pumpAndSettle은 영영 끝나지 않습니다.
/// 대신 필요한 만큼만 프레임을 진행시킵니다.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

/// 목록을 위로 밀어 [finder]가 만들어질 때까지 찾습니다.
/// (ListView는 보이는 항목만 만들기 때문에 작은 화면에서는 필수입니다.)
Future<void> _reveal(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 10 && finder.evaluate().isEmpty; i++) {
    final size = tester.view.physicalSize / tester.view.devicePixelRatio;
    await tester.dragFrom(Offset(size.width / 2, 120), const Offset(0, -240));
    await tester.pump(const Duration(milliseconds: 400));
  }
  expect(finder, findsOneWidget);
}

/// 목록을 맨 위로 되돌립니다.
Future<void> _scrollToTop(WidgetTester tester) async {
  final size = tester.view.physicalSize / tester.view.devicePixelRatio;
  for (var i = 0; i < 10; i++) {
    await tester.dragFrom(Offset(size.width / 2, 120), const Offset(0, 240));
    await tester.pump(const Duration(milliseconds: 200));
  }
  await tester.pump(const Duration(milliseconds: 400));
}

/// 화면을 비워서 페이지가 dispose되게 합니다. 남아 있는 타이머 정리에 필요합니다.
Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
}

Future<void> _startRound(WidgetTester tester) async {
  await _reveal(tester, find.textContaining('시작하기'));
  await tester.tap(find.textContaining('시작하기'));
  await tester.pump();

  expect(find.text('연필 준비!'), findsOneWidget);
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(milliseconds: 700));
  }
  await _settle(tester);
}

void main() {
  for (final size in _screens) {
    testWidgets('${size.width.toInt()}x${size.height.toInt()} 시작 화면이 넘치지 않는다',
        (tester) async {
      await _setScreen(tester, size);
      await tester.pumpWidget(_app());
      await _settle(tester);

      expect(find.text('연필 계산'), findsOneWidget);

      await _reveal(tester, find.text('난이도를 골라요'));
      expect(find.text('단순계산'), findsOneWidget);

      await _reveal(tester, find.textContaining('시작하기'));

      await _unmount(tester);
    });
  }

  testWidgets('난이도를 고르면 시작 버튼 문구가 따라 바뀐다', (tester) async {
    await _setScreen(tester, const Size(430, 932));
    await tester.pumpWidget(_app());
    await _settle(tester);

    await _reveal(tester, find.textContaining('시작하기'));
    expect(find.text('단순계산 시작하기'), findsOneWidget);

    await _scrollToTop(tester);
    await _reveal(tester, find.text('세자리수'));
    await tester.tap(find.text('세자리수'));
    await _settle(tester);

    await _reveal(tester, find.textContaining('시작하기'));
    expect(find.text('세자리수 시작하기'), findsOneWidget);

    await _unmount(tester);
  });

  for (final size in _screens) {
    testWidgets('${size.width.toInt()}x${size.height.toInt()} 카운트다운 뒤 플레이 화면이 뜬다',
        (tester) async {
      await _setScreen(tester, size);
      await tester.pumpWidget(_app());
      await _settle(tester);

      await _startRound(tester);

      expect(find.text('연필 준비!'), findsNothing);
      expect(find.text('남은 시간'), findsOneWidget);
      expect(find.text('그만두기'), findsOneWidget);

      await _reveal(tester, find.text('정답 확인'));
      expect(find.text('연습장'), findsOneWidget);

      await _unmount(tester);
    });
  }

  testWidgets('그만두기를 누르면 시작 화면으로 돌아간다', (tester) async {
    await _setScreen(tester, const Size(430, 932));
    await tester.pumpWidget(_app());
    await _settle(tester);

    await _startRound(tester);
    await tester.tap(find.text('그만두기'));
    await _settle(tester);

    await _reveal(tester, find.text('난이도를 골라요'));

    await _unmount(tester);
  });

  testWidgets('오프라인이면 랭크전이 잠기고 이유를 알려 준다', (tester) async {
    await _setScreen(tester, const Size(430, 932));
    await tester.pumpWidget(_app());
    await _settle(tester);

    await _reveal(tester, find.text('랭크전'));
    await _reveal(tester, find.text('지금은 오프라인이라 랭크전을 열 수 없어요.'));
    expect(find.text('랭크전 들어가기'), findsNothing);

    await _unmount(tester);
  });

  testWidgets('프로필이 있으면 랭크전에 들어갈 수 있다', (tester) async {
    await _setScreen(tester, const Size(430, 932));
    await tester.pumpWidget(_app(online: true, profile: _profile));
    await _settle(tester);

    await _reveal(tester, find.text('랭크전 들어가기'));
    expect(find.text('난이도 1'), findsOneWidget);

    // 난이도를 바꾸면 표시가 따라옵니다.
    await tester.ensureVisible(find.text('7'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('7'));
    await _settle(tester);
    expect(find.text('난이도 7'), findsOneWidget);

    await _unmount(tester);
  });

  for (final size in _screens) {
    testWidgets('${size.width.toInt()}x${size.height.toInt()} 시간이 다 되면 결과 화면이 뜬다',
        (tester) async {
      await _setScreen(tester, size);
      final clock = _FakeClock();
      await tester.pumpWidget(_app(clock: clock));
      await _settle(tester);

      await _startRound(tester);
      expect(find.text('남은 시간'), findsOneWidget);

      // 판 시간을 넘겨 버립니다. 타이머는 100ms마다 실제 시계를 다시 봅니다.
      clock.advance(const Duration(seconds: 90));
      await tester.pump(const Duration(milliseconds: 100));
      await _settle(tester);

      expect(find.text('오늘의 등급'), findsOneWidget);
      await _reveal(tester, find.text('브레인 점수'));
      await _reveal(tester, find.text('이번 판 기록'));
      await _reveal(tester, find.text('한 판 더 하기'));

      await _unmount(tester);
    });
  }

  testWidgets('결과 화면에서 한 판 더 하면 다시 플레이로 돌아간다', (tester) async {
    await _setScreen(tester, const Size(430, 932));
    final clock = _FakeClock();
    await tester.pumpWidget(_app(clock: clock));
    await _settle(tester);

    await _startRound(tester);
    clock.advance(const Duration(seconds: 90));
    await tester.pump(const Duration(milliseconds: 100));
    await _settle(tester);

    await _reveal(tester, find.text('한 판 더 하기'));
    await tester.tap(find.text('한 판 더 하기'));
    await _settle(tester);

    expect(find.text('남은 시간'), findsOneWidget);

    await _unmount(tester);
  });

  testWidgets('정답을 쓰면 버튼을 누르지 않아도 넘어간다', (tester) async {
    await _setScreen(tester, const Size(430, 932));
    await tester.pumpWidget(_app());
    await _settle(tester);
    await _startRound(tester);

    await _typeAnswer(tester, '${_visibleAnswer(tester)}');
    expect(find.text('잘했어요!'), findsNothing);

    await tester.pump(const Duration(milliseconds: 300));
    await _settle(tester);
    expect(find.text('잘했어요!'), findsOneWidget);

    await _unmount(tester);
  });

  testWidgets('틀린 답은 자동으로 채점하지 않는다', (tester) async {
    await _setScreen(tester, const Size(430, 932));
    await tester.pumpWidget(_app());
    await _settle(tester);
    await _startRound(tester);

    await _typeAnswer(tester, '${_visibleAnswer(tester) + 1}');
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('아쉬워요'), findsNothing);

    await tester.ensureVisible(find.text('정답 확인'));
    await tester.tap(find.text('정답 확인'));
    await _settle(tester);
    await _scrollToTop(tester);
    await _reveal(tester, find.text('아쉬워요'));

    await _unmount(tester);
  });

  testWidgets('넘기기를 누르면 넘긴 문제로 표시된다', (tester) async {
    await _setScreen(tester, const Size(430, 932));
    await tester.pumpWidget(_app());
    await _settle(tester);
    await _startRound(tester);

    await tester.ensureVisible(find.text('넘기기 −2초'));
    await tester.tap(find.text('넘기기 −2초'));
    await _settle(tester);
    await _scrollToTop(tester);
    await _reveal(tester, find.text('넘겼어요'));

    await _unmount(tester);
  });

  for (final size in _screens) {
    testWidgets('${size.width.toInt()}x${size.height.toInt()} 첫 기록과 다시 볼 문제가 결과에 나온다',
        (tester) async {
      await _setScreen(tester, size);
      final clock = _FakeClock();
      final store = InMemoryPracticeRecordStore();
      await tester.pumpWidget(_app(clock: clock, store: store));
      await _settle(tester);
      await _startRound(tester);

      // 한 문제는 맞히고, 한 문제는 넘깁니다.
      await _typeAnswer(tester, '${_visibleAnswer(tester)}');
      await tester.pump(const Duration(milliseconds: 300));
      await _settle(tester);
      await tester.ensureVisible(find.text('넘기기 −2초'));
      await tester.tap(find.text('넘기기 −2초'));
      await _settle(tester);

      clock.advance(const Duration(seconds: 90));
      await tester.pump(const Duration(milliseconds: 100));
      await _settle(tester);

      await _reveal(tester, find.text('첫 기록이에요!'));
      await _reveal(tester, find.text('다시 볼 문제'));
      await _reveal(tester, find.text('넘김'));

      final saved = await store.loadAll();
      expect(saved.values.single.brainScore, greaterThan(0));

      // 시작 화면으로 돌아가면 난이도 카드에 최고 기록이 붙습니다.
      await _reveal(tester, find.text('난이도 다시 고르기'));
      await tester.tap(find.text('난이도 다시 고르기'));
      await _settle(tester);
      await _reveal(tester, find.textContaining('최고 '));

      await _unmount(tester);
    });
  }

  testWidgets('기록을 넘지 못하면 지난 최고 점수를 보여 준다', (tester) async {
    await _setScreen(tester, const Size(430, 932));
    final clock = _FakeClock();
    final store = InMemoryPracticeRecordStore(<GameMode, PracticeBest>{
      GameMode.simpleCalculation: const PracticeBest(brainScore: 99999, correctCount: 80, comboMax: 40),
    });
    await tester.pumpWidget(_app(clock: clock, store: store));
    await _settle(tester);
    await _reveal(tester, find.text('최고 99,999점'));
    await _startRound(tester);

    clock.advance(const Duration(seconds: 90));
    await tester.pump(const Duration(milliseconds: 100));
    await _settle(tester);

    await _reveal(tester, find.text('최고 기록 99,999'));
    expect(find.text('최고 기록 경신!'), findsNothing);

    await _unmount(tester);
  });
}
