import 'package:brain_math/core/bootstrap/app_environment.dart';
import 'package:brain_math/core/theme/app_theme.dart';
import 'package:brain_math/features/game/data/practice_record_store.dart';
import 'package:brain_math/features/game/domain/game_mode.dart';
import 'package:brain_math/features/game/presentation/brain_training_page.dart';
import 'package:brain_math/features/game/presentation/widgets/stage_kit.dart';
import 'package:brain_math/features/ink/application/digital_ink_service.dart';
import 'package:brain_math/features/ink/domain/ink_models.dart';
import 'package:brain_math/features/ink/presentation/ink_canvas.dart';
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

/// 정해 둔 글자를 읽어 주는 인식기. [text]가 null이면 인식에 실패합니다.
class _FakeInk implements DigitalInkService {
  _FakeInk([this.text]);

  String? text;

  @override
  Future<void> ensureModelDownloaded() async {}

  @override
  Future<RecognitionPreview?> recognize(
    List<InkStrokeData> strokes, {
    double writingAreaWidth = 320,
    double writingAreaHeight = 180,
  }) async {
    final value = text;
    if (value == null) throw StateError('모델 없음');
    return RecognitionPreview(text: value, score: 1);
  }

  @override
  Future<void> dispose() async {}
}

Widget _app({
  DigitalInkService? ink,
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
      digitalInkService: ink ?? _FakeInk(),
      recordStore: store ?? InMemoryPracticeRecordStore(),
    ),
  );
}

/// 화면에 보이는 문제("7 + 5" 같은 단순계산)를 읽어 정답을 계산합니다.
int _visibleAnswer(WidgetTester tester) {
  final pattern = RegExp(r'^(\d+) ([+-]) (\d+)$');
  // 직전 문제가 사라지는 중일 수 있어, 나중에 그려진 것부터 봅니다.
  for (final widget in tester.widgetList<Text>(find.byType(Text)).toList().reversed) {
    final match = pattern.firstMatch(widget.data ?? '');
    if (match == null) continue;
    final a = int.parse(match.group(1)!);
    final b = int.parse(match.group(3)!);
    return match.group(2) == '+' ? a + b : a - b;
  }
  throw StateError('문제를 찾지 못했어요');
}

String _prompt(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((widget) => widget.data ?? '')
    .lastWhere(RegExp(r'^\d+ [+-] \d+$').hasMatch);

Future<void> _typeAnswer(WidgetTester tester, String value) async {
  final field = find.byType(TextField);
  if (field.evaluate().isEmpty) {
    await tester.tap(find.byTooltip('키보드로 입력'));
    await tester.pump();
  }
  await tester.enterText(field, value);
  await tester.pump();
}

/// 쓰는 칸에 세로획 하나를 긋습니다.
Future<void> _drawStroke(WidgetTester tester) async {
  final gesture = await tester.startGesture(tester.getCenter(find.byType(InkCanvas)));
  for (var i = 0; i < 6; i++) {
    await gesture.moveBy(const Offset(0, 8));
  }
  await gesture.up();
  await tester.pump(const Duration(milliseconds: 100));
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

/// 화면을 비워서 페이지가 dispose되게 합니다. 남아 있는 타이머 정리에 필요합니다.
Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
}

Future<void> _startRound(WidgetTester tester) async {
  await tester.tap(find.text('시작하기'));
  await tester.pump();

  expect(find.byKey(const Key('countdown-number')), findsOneWidget);
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(milliseconds: 700));
  }
  await _settle(tester);
}

/// 답 칸에 들어 있는 글자.
String _slot(WidgetTester tester) =>
    tester.widget<AnswerSlot>(find.byType(AnswerSlot)).text;

/// 스크롤하지 않아도 위젯 전체가 화면 안에 들어와 있는지.
void _expectOnScreen(WidgetTester tester, Finder finder) {
  final size = tester.view.physicalSize / tester.view.devicePixelRatio;
  final rect = tester.getRect(finder);
  expect(rect.top, greaterThanOrEqualTo(0));
  expect(rect.bottom, lessThanOrEqualTo(size.height));
}

void main() {
  for (final size in _screens) {
    testWidgets('${size.width.toInt()}x${size.height.toInt()} 시작 화면이 스크롤 없이 다 보인다',
        (tester) async {
      await _setScreen(tester, size);
      await tester.pumpWidget(_app());
      await _settle(tester);

      for (final text in <String>['연필 계산', '단순계산', '세자리수', '시작하기', '규칙', '랭크전']) {
        _expectOnScreen(tester, find.text(text));
      }

      await _unmount(tester);
    });
  }

  testWidgets('난이도를 고르면 그 난이도 설명만 보인다', (tester) async {
    await _setScreen(tester, const Size(430, 932));
    await tester.pumpWidget(_app());
    await _settle(tester);
    expect(find.text('한 자리 덧셈과 뺄셈 · 45초'), findsOneWidget);

    await tester.tap(find.text('세자리수'));
    await _settle(tester);
    expect(find.text('한 자리 덧셈과 뺄셈 · 45초'), findsNothing);
    expect(find.text('세 자리 수 중심 연산 · 70초'), findsOneWidget);

    await _unmount(tester);
  });

  testWidgets('규칙은 누를 때만 올라온다', (tester) async {
    await _setScreen(tester, const Size(320, 568));
    await tester.pumpWidget(_app());
    await _settle(tester);
    expect(find.textContaining('5연속부터 불꽃'), findsNothing);

    await tester.tap(find.text('규칙'));
    await _settle(tester);
    expect(find.textContaining('5연속부터 불꽃'), findsOneWidget);

    await _unmount(tester);
  });

  for (final size in _screens) {
    testWidgets('${size.width.toInt()}x${size.height.toInt()} 플레이 화면이 스크롤 없이 다 보인다',
        (tester) async {
      await _setScreen(tester, size);
      await tester.pumpWidget(_app());
      await _settle(tester);

      await _startRound(tester);

      _expectOnScreen(tester, find.byTooltip('그만두기'));
      _expectOnScreen(tester, find.text('정답 확인'));
      _expectOnScreen(tester, find.byType(InkCanvas));
      // 쓰는 칸이 화면에서 가장 큰 자리를 차지합니다.
      expect(tester.getSize(find.byType(InkCanvas)).height, greaterThan(size.height * 0.4));

      await _unmount(tester);
    });
  }

  testWidgets('그만두기를 누르면 시작 화면으로 돌아간다', (tester) async {
    await _setScreen(tester, const Size(430, 932));
    await tester.pumpWidget(_app());
    await _settle(tester);

    await _startRound(tester);
    await tester.tap(find.byTooltip('그만두기'));
    await _settle(tester);

    expect(find.text('시작하기'), findsOneWidget);

    await _unmount(tester);
  });

  testWidgets('오프라인이면 랭크전이 잠기고 이유를 알려 준다', (tester) async {
    await _setScreen(tester, const Size(430, 932));
    await tester.pumpWidget(_app());
    await _settle(tester);

    await tester.tap(find.text('랭크전'));
    await _settle(tester);
    expect(find.text('지금은 오프라인이라 랭크전을 열 수 없어요.'), findsOneWidget);
    expect(find.text('랭크전 들어가기'), findsNothing);

    await _unmount(tester);
  });

  testWidgets('프로필이 있으면 랭크전에 들어갈 수 있다', (tester) async {
    await _setScreen(tester, const Size(430, 932));
    await tester.pumpWidget(_app(online: true, profile: _profile));
    await _settle(tester);

    await tester.tap(find.text('랭크전'));
    await _settle(tester);
    expect(find.text('랭크전 들어가기'), findsOneWidget);
    expect(find.text('난이도 1'), findsOneWidget);

    // 난이도를 바꾸면 표시가 따라옵니다.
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
      expect(find.byTooltip('그만두기'), findsOneWidget);

      // 판 시간을 넘겨 버립니다. 타이머는 100ms마다 실제 시계를 다시 봅니다.
      clock.advance(const Duration(seconds: 90));
      await tester.pump(const Duration(milliseconds: 100));
      await _settle(tester);

      expect(find.text('거북이'), findsOneWidget);
      expect(find.text(' / 0 맞힘'), findsOneWidget);
      _expectOnScreen(tester, find.text('한 판 더!'));
      _expectOnScreen(tester, find.byTooltip('난이도 다시 고르기'));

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

    await tester.tap(find.text('한 판 더!'));
    await _settle(tester);

    expect(find.byTooltip('그만두기'), findsOneWidget);

    await _unmount(tester);
  });

  testWidgets('정답을 쓰면 버튼을 누르지 않아도 넘어간다', (tester) async {
    await _setScreen(tester, const Size(430, 932));
    await tester.pumpWidget(_app());
    await _settle(tester);
    await _startRound(tester);

    await _typeAnswer(tester, '${_visibleAnswer(tester)}');
    expect(find.textContaining('+1.7초'), findsNothing);

    await tester.pump(const Duration(milliseconds: 300));
    await _settle(tester);
    expect(find.textContaining('+1.7초'), findsOneWidget);

    await _unmount(tester);
  });

  testWidgets('손글씨로 정답을 쓰면 문제 옆에 뜨고 저절로 넘어간다', (tester) async {
    await _setScreen(tester, const Size(430, 932));
    final ink = _FakeInk('');
    await tester.pumpWidget(_app(ink: ink));
    await _settle(tester);
    await _startRound(tester);

    final answer = '${_visibleAnswer(tester)}';
    ink.text = answer;
    await _drawStroke(tester);
    expect(_slot(tester), answer);
    expect(tester.widget<AnswerSlot>(find.byType(AnswerSlot)).correct, isTrue);
    expect(find.byTooltip('지우기'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 300));
    await _settle(tester);
    expect(find.textContaining('+1.7초'), findsOneWidget);
    expect(find.byTooltip('지우기'), findsNothing);

    await _unmount(tester);
  });

  testWidgets('되돌리기로 획이 다 없어지면 읽은 답도 사라진다', (tester) async {
    await _setScreen(tester, const Size(430, 932));
    await tester.pumpWidget(_app(ink: _FakeInk('999')));
    await _settle(tester);
    await _startRound(tester);

    await _drawStroke(tester);
    expect(_slot(tester), '999');
    await tester.tap(find.byTooltip('되돌리기'));
    await _settle(tester);
    expect(_slot(tester), isEmpty);

    await _unmount(tester);
  });

  testWidgets('손글씨를 못 읽으면 키보드 입력으로 바뀐다', (tester) async {
    await _setScreen(tester, const Size(430, 932));
    await tester.pumpWidget(_app(ink: _FakeInk()));
    await _settle(tester);
    await _startRound(tester);

    await _drawStroke(tester);
    await _settle(tester);
    expect(find.byType(InkCanvas), findsNothing);
    expect(find.text('손글씨 인식을 준비하지 못했어요'), findsOneWidget);
    await _typeAnswer(tester, '${_visibleAnswer(tester)}');
    await tester.pump(const Duration(milliseconds: 300));
    await _settle(tester);
    expect(find.textContaining('+1.7초'), findsOneWidget);

    await _unmount(tester);
  });

  testWidgets('키보드가 올라와도 입력 칸과 버튼이 넘치지 않고 포커스가 남는다', (tester) async {
    await _setScreen(tester, const Size(320, 568));
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(_app());
    await _settle(tester);
    await _startRound(tester);
    await tester.tap(find.byTooltip('키보드로 입력'));
    await tester.pump();
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await _settle(tester);

    await tester.enterText(find.byType(TextField), '${_visibleAnswer(tester) + 1}');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await _settle(tester);
    expect(find.textContaining('아깝다!'), findsOneWidget);
    expect(tester.testTextInput.isVisible, isTrue);

    await _unmount(tester);
  });

  testWidgets('틀린 답은 자동으로 채점하지 않는다', (tester) async {
    await _setScreen(tester, const Size(430, 932));
    await tester.pumpWidget(_app());
    await _settle(tester);
    await _startRound(tester);

    await _typeAnswer(tester, '${_visibleAnswer(tester) + 1}');
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('아깝다!'), findsNothing);

    await tester.tap(find.text('정답 확인'));
    await _settle(tester);
    expect(find.textContaining('아깝다!'), findsOneWidget);

    await _unmount(tester);
  });

  testWidgets('넘기기를 누르면 넘긴 문제로 표시된다', (tester) async {
    await _setScreen(tester, const Size(430, 932));
    await tester.pumpWidget(_app());
    await _settle(tester);
    await _startRound(tester);

    final prompt = _prompt(tester);
    await tester.tap(find.byTooltip('넘기기'));
    await _settle(tester);
    // 이미 다음 문제가 떠 있으니, 넘긴 문제의 식까지 함께 보여 줍니다.
    expect(find.textContaining('넘김 $prompt = '), findsOneWidget);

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
      await tester.tap(find.byTooltip('넘기기'));
      await _settle(tester);

      clock.advance(const Duration(seconds: 90));
      await tester.pump(const Duration(milliseconds: 100));
      await _settle(tester);

      expect(find.text('첫 기록!'), findsOneWidget);
      expect(find.text('다시 볼 문제'), findsOneWidget);
      expect(find.text('넘김'), findsOneWidget);

      final saved = await store.loadAll();
      expect(saved.values.single.brainScore, greaterThan(0));

      // 시작 화면으로 돌아가면 난이도 카드에 최고 기록이 붙습니다.
      await tester.tap(find.byTooltip('난이도 다시 고르기'));
      await _settle(tester);
      expect(find.textContaining('최고 '), findsOneWidget);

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
    expect(find.text('최고 99,999점'), findsOneWidget);
    await _startRound(tester);

    clock.advance(const Duration(seconds: 90));
    await tester.pump(const Duration(milliseconds: 100));
    await _settle(tester);

    expect(find.text('최고 기록 99,999'), findsOneWidget);
    expect(find.text('최고 기록!'), findsNothing);

    await _unmount(tester);
  });
}
