/// 연습 모드에만 쓰는 게임 규칙.
///
/// 랭크전 채점(서버)과 무관한 로컬 규칙이라 여기서 자유롭게 조정해도
/// `functions/`와 맞출 필요가 없습니다.
class PracticeRules {
  const PracticeRules._();

  /// 넘기기를 누르면 깎이는 시간.
  static const int passPenaltyMs = 2000;

  /// 불꽃 상태가 시작되는 연속 정답 수.
  static const int fireComboThreshold = 5;

  /// 더 센 불꽃 상태가 시작되는 연속 정답 수.
  static const int blazeComboThreshold = 10;

  /// 연속 정답 수에 따른 회복 시간 배율.
  ///
  /// 정확하게 이어 가는 흐름을 시간으로 보상해서, 서두르다 틀리는 것보다
  /// 또박또박 맞히는 편이 오래 버티도록 만듭니다.
  static double bonusMultiplierFor(int combo) {
    if (combo >= blazeComboThreshold) return 1.5;
    if (combo >= fireComboThreshold) return 1.25;
    return 1.0;
  }

  /// 같은 문제가 연달아 나오면 다시 뽑는 최대 횟수.
  static const int maxRerolls = 4;

  /// 손글씨가 정답과 같을 때 자동으로 넘어가기까지 기다리는 시간.
  ///
  /// 너무 짧으면 "1"을 쓰는 순간 "12"를 쓰려던 손이 끊기고, 너무 길면
  /// 손을 멈춘 채 기다리는 느낌이 납니다.
  static const Duration autoSubmitDelay = Duration(milliseconds: 220);

  /// 결과 화면에서 다시 보여 줄 틀린 문제 최대 개수.
  static const int maxReviewItems = 8;
}

/// 틀렸거나 넘긴 문제 한 개.
class MissedProblem {
  const MissedProblem({
    required this.prompt,
    required this.expected,
    required this.submitted,
  });

  final String prompt;
  final int expected;

  /// 넘긴 문제라면 null.
  final String? submitted;

  bool get passed => submitted == null;
}
