import 'package:shared_preferences/shared_preferences.dart';

import '../domain/game_mode.dart';

/// 난이도별 연습 최고 기록.
class PracticeBest {
  const PracticeBest({
    required this.brainScore,
    required this.correctCount,
    required this.comboMax,
  });

  static const PracticeBest none = PracticeBest(brainScore: 0, correctCount: 0, comboMax: 0);

  final int brainScore;
  final int correctCount;
  final int comboMax;

  bool get isEmpty => brainScore <= 0;
}

/// 연습 기록 저장소. 기기 안에만 보관하고 서버로 보내지 않습니다.
abstract class PracticeRecordStore {
  Future<Map<GameMode, PracticeBest>> loadAll();

  Future<void> save(GameMode mode, PracticeBest best);
}

/// 테스트와 저장소를 쓸 수 없는 환경에서 쓰는 메모리 저장소.
class InMemoryPracticeRecordStore implements PracticeRecordStore {
  InMemoryPracticeRecordStore([Map<GameMode, PracticeBest>? initial])
      : _records = <GameMode, PracticeBest>{...?initial};

  final Map<GameMode, PracticeBest> _records;

  @override
  Future<Map<GameMode, PracticeBest>> loadAll() async => Map<GameMode, PracticeBest>.of(_records);

  @override
  Future<void> save(GameMode mode, PracticeBest best) async {
    _records[mode] = best;
  }
}

/// 기기 저장소(shared_preferences)에 남기는 구현.
///
/// 플러그인이 없는 환경(일부 테스트, 데스크톱 미설정)에서는 예외를 삼키고
/// 메모리에만 남깁니다. 기록을 못 남겨도 게임은 계속돼야 합니다.
class DevicePracticeRecordStore implements PracticeRecordStore {
  DevicePracticeRecordStore();

  static const String _prefix = 'practice.best.v1.';
  final InMemoryPracticeRecordStore _fallback = InMemoryPracticeRecordStore();

  @override
  Future<Map<GameMode, PracticeBest>> loadAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final result = <GameMode, PracticeBest>{};
      for (final mode in GameMode.values) {
        final values = prefs.getStringList('$_prefix${mode.name}');
        if (values == null || values.length != 3) continue;
        final parsed = values.map(int.tryParse).toList();
        if (parsed.any((value) => value == null)) continue;
        result[mode] = PracticeBest(
          brainScore: parsed[0]!,
          correctCount: parsed[1]!,
          comboMax: parsed[2]!,
        );
      }
      return result;
    } catch (_) {
      return _fallback.loadAll();
    }
  }

  @override
  Future<void> save(GameMode mode, PracticeBest best) async {
    await _fallback.save(mode, best);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('$_prefix${mode.name}', <String>[
        '${best.brainScore}',
        '${best.correctCount}',
        '${best.comboMax}',
      ]);
    } catch (_) {
      // 저장 실패는 조용히 넘깁니다.
    }
  }
}
