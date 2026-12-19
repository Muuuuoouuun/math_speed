import 'package:brain_math/features/game/application/game_session_controller.dart';
import 'package:brain_math/features/game/data/practice_record_store.dart';
import 'package:brain_math/features/game/domain/game_mode.dart';
import 'package:brain_math/features/game/domain/practice_rules.dart';
import 'package:brain_math/features/game/presentation/widgets/game_pieces.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 정답을 직접 입력해서 제출합니다.
void _answerCorrectly(GameSessionController controller) {
  controller.updateManualFallback('${controller.currentProblem!.answer}');
  expect(controller.submitCurrentProblem(), isTrue);
}

void main() {
  group('연속 정답 배율', () {
    test('5연속부터 1.25배, 10연속부터 1.5배', () {
      expect(PracticeRules.bonusMultiplierFor(0), 1.0);
      expect(PracticeRules.bonusMultiplierFor(4), 1.0);
      expect(PracticeRules.bonusMultiplierFor(5), 1.25);
      expect(PracticeRules.bonusMultiplierFor(9), 1.25);
      expect(PracticeRules.bonusMultiplierFor(10), 1.5);
      expect(PracticeRules.bonusMultiplierFor(30), 1.5);
    });

    test('5번째 연속 정답부터 회복 시간이 늘어난다', () {
      final controller = GameSessionController();
      addTearDown(controller.dispose);
      controller.startRound(mode: GameMode.simpleCalculation, seed: 21);
      final base = controller.gameModeConfig.bonusTimeMs;

      for (var i = 0; i < 4; i++) {
        _answerCorrectly(controller);
        expect(controller.lastBonusAwardedMs, base);
        expect(controller.fireLevel, 0);
      }
      expect(controller.nextBonusMultiplier, 1.25);

      _answerCorrectly(controller);
      expect(controller.currentCombo, 5);
      expect(controller.fireLevel, 1);
      expect(controller.lastBonusMultiplier, 1.25);
      expect(controller.lastBonusAwardedMs, (base * 1.25).round());
    });

    test('회복 시간은 최대 시간을 넘지 않는다', () {
      final controller = GameSessionController();
      addTearDown(controller.dispose);
      controller.startRound(mode: GameMode.simpleCalculation, seed: 5);

      for (var i = 0; i < 30; i++) {
        _answerCorrectly(controller);
        expect(controller.timeLeftMs, lessThanOrEqualTo(controller.gameModeConfig.maxTimeMs));
      }
      expect(controller.fireLevel, 2);
    });

    test('틀리면 불꽃이 꺼진다', () {
      final controller = GameSessionController();
      addTearDown(controller.dispose);
      controller.startRound(mode: GameMode.simpleCalculation, seed: 8);
      for (var i = 0; i < 6; i++) {
        _answerCorrectly(controller);
      }
      expect(controller.fireLevel, 1);

      controller.updateManualFallback('${controller.currentProblem!.answer + 1}');
      controller.submitCurrentProblem();

      expect(controller.fireLevel, 0);
      expect(controller.lastBonusMultiplier, 1);
      expect(controller.lastBonusAwardedMs, 0);
    });
  });

  group('자동 채점 판단', () {
    test('정답과 같을 때만 자동으로 넘어갈 수 있다', () {
      final controller = GameSessionController();
      addTearDown(controller.dispose);
      controller.startRound(mode: GameMode.doubleDigit, seed: 13);
      final answer = controller.currentProblem!.answer;

      expect(controller.inputMatchesAnswer, isFalse);

      controller.updateRecognitionPreview('${answer + 1}');
      expect(controller.inputMatchesAnswer, isFalse);

      controller.updateRecognitionPreview('$answer.');
      expect(controller.inputMatchesAnswer, isTrue);
    });

    test('손글씨가 있으면 직접 입력보다 손글씨를 본다', () {
      final controller = GameSessionController();
      addTearDown(controller.dispose);
      controller.startRound(mode: GameMode.simpleCalculation, seed: 2);
      final answer = controller.currentProblem!.answer;

      controller.updateManualFallback('$answer');
      controller.updateRecognitionPreview('${answer + 3}');
      expect(controller.inputMatchesAnswer, isFalse);
    });

    test('판이 끝나면 자동 채점 대상이 없다', () {
      final controller = GameSessionController();
      addTearDown(controller.dispose);
      expect(controller.inputMatchesAnswer, isFalse);
    });
  });

  group('넘기기', () {
    test('오답으로 기록하고 2초를 깎는다', () {
      final controller = GameSessionController();
      addTearDown(controller.dispose);
      controller.startRound(mode: GameMode.fourOperations, seed: 4);
      _answerCorrectly(controller);
      final problem = controller.currentProblem!;
      final before = controller.timeLeftMs;

      expect(controller.passCurrentProblem(), isTrue);

      expect(controller.timeLeftMs, before - PracticeRules.passPenaltyMs);
      expect(controller.currentCombo, 0);
      expect(controller.lastAttemptCorrect, isFalse);
      expect(controller.lastWasPass, isTrue);
      expect(controller.passCount, 1);
      expect(controller.attemptCount, 2);
      expect(controller.missedProblems.single.prompt, problem.prompt);
      expect(controller.missedProblems.single.expected, problem.answer);
      expect(controller.missedProblems.single.passed, isTrue);
      expect(controller.currentProblem, isNot(same(problem)));
    });

    test('시간이 바닥나면 판이 끝나고 결과 콜백이 한 번 불린다', () {
      var finished = 0;
      final controller = GameSessionController(onRoundFinished: (_) => finished++);
      addTearDown(controller.dispose);
      controller.startRound(mode: GameMode.simpleCalculation, seed: 9);

      while (controller.isRunning) {
        controller.passCurrentProblem();
      }

      expect(controller.phase, RoundPhase.finished);
      expect(controller.timeLeftMs, 0);
      expect(finished, 1);
      expect(controller.passCurrentProblem(), isFalse);
    });
  });

  test('틀린 답은 내가 쓴 답과 함께 기록된다', () {
    final controller = GameSessionController();
    addTearDown(controller.dispose);
    controller.startRound(mode: GameMode.simpleCalculation, seed: 31);
    final problem = controller.currentProblem!;

    controller.updateManualFallback('${problem.answer + 2}');
    controller.submitCurrentProblem();

    final missed = controller.missedProblems.single;
    expect(missed.passed, isFalse);
    expect(missed.submitted, '${problem.answer + 2}');
    expect(missed.expected, problem.answer);

    controller.restart();
    expect(controller.missedProblems, isEmpty);
    expect(controller.passCount, 0);
  });

  test('같은 문제가 연달아 나오지 않는다', () {
    for (final mode in GameMode.values) {
      for (var seed = 1; seed <= 20; seed++) {
        final controller = GameSessionController();
        controller.startRound(mode: mode, seed: seed);
        var previous = controller.currentProblem!.prompt;
        for (var i = 0; i < 60; i++) {
          controller.passCurrentProblem();
          if (!controller.isRunning) controller.startRound(mode: mode, seed: seed + 1000 + i);
          final next = controller.currentProblem!.prompt;
          expect(next, isNot(previous), reason: '$mode seed $seed #$i');
          previous = next;
        }
        controller.dispose();
      }
    }
  });

  group('연습 기록 저장소', () {
    test('메모리 저장소는 저장한 값을 돌려준다', () async {
      final store = InMemoryPracticeRecordStore();
      await store.save(
        GameMode.doubleDigit,
        const PracticeBest(brainScore: 1200, correctCount: 14, comboMax: 6),
      );
      final all = await store.loadAll();
      expect(all[GameMode.doubleDigit]?.brainScore, 1200);
      expect(all[GameMode.simpleCalculation], isNull);
    });

    test('기기 저장소는 다시 열어도 기록이 남는다', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await DevicePracticeRecordStore().save(
        GameMode.tripleDigit,
        const PracticeBest(brainScore: 3456, correctCount: 9, comboMax: 4),
      );

      final reloaded = await DevicePracticeRecordStore().loadAll();
      expect(reloaded[GameMode.tripleDigit]?.brainScore, 3456);
      expect(reloaded[GameMode.tripleDigit]?.correctCount, 9);
      expect(reloaded[GameMode.tripleDigit]?.comboMax, 4);
    });

    test('깨진 값은 건너뛴다', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'practice.best.v1.simpleCalculation': <String>['abc', '1', '2'],
      });
      final loaded = await DevicePracticeRecordStore().loadAll();
      expect(loaded, isEmpty);
    });
  });

  test('정답 안내의 조사가 숫자 읽기에 맞는다', () {
    expect(wasAnswer(6), '6이었어요');
    expect(wasAnswer(4), '4였어요');
    expect(wasAnswer(10), '10이었어요');
    expect(wasAnswer(12), '12였어요');
    expect(wasAnswer(23), '23이었어요');
    expect(wasAnswer(0), '0이었어요');
  });

  test('천 단위 쉼표를 찍는다', () {
    expect(formatThousands(1234567), '1,234,567');
    expect(formatThousands(999), '999');
    expect(formatThousands(-1200), '-1,200');
  });
}
