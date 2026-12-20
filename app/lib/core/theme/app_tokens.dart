import 'package:flutter/material.dart';

/// 색 팔레트 — "숫자 팡팡 × 연필 계산".
///
/// 바탕과 글자, 버튼은 숫자 팡팡(edu_arcade_game_1 아케이드)의 라벤더·보라·토마토
/// 주황을 그대로 쓰고, 연습장(괘선·여백선)처럼 손글씨에 필요한 요소만 연필 계산에서
/// 가져왔습니다. 이름은 예전 종이 테마와 같게 두어서, 화면 코드는 고치지 않고
/// 값만 바꿔 톤을 옮겼습니다.
class AppPalette {
  const AppPalette._();

  // 바탕(라벤더 페이지)과 카드
  static const paper = Color(0xFFF7F5FC);
  static const paperDeep = Color(0xFFECE5FB);
  static const card = Color(0xFFFFFFFF);
  static const cardSunk = Color(0xFFF5F1FE);

  // 글자(보라 잉크)
  static const ink = Color(0xFF2C173F);
  static const graphite = Color(0xFF4B3866);
  static const muted = Color(0xFF756296);
  static const faint = Color(0xFFB2A5CB);

  // 선 — 연습장 괘선은 라벤더, 여백선은 주황
  static const line = Color(0xFFE4DAF8);
  static const lineSoft = Color(0xFFEFE9FC);
  static const rule = Color(0xFFE2D7FC);
  static const margin = Color(0xFFFF8A6B);

  // 숫자 팡팡 브랜드
  static const purple = Color(0xFF8051E9);
  static const purpleDeep = Color(0xFF5B2FC9);
  static const lavender = Color(0xFFE2D7FC);
  static const orange = Color(0xFFFF481D);
  static const peach = Color(0xFFFFDACB);
  static const butter = Color(0xFFFFF0A6);

  // 강조색. 테두리·글자에도 쓰기 때문에 아케이드 파스텔보다 한 단계 진하게 잡았습니다.
  static const mint = Color(0xFF2DBE8C);
  static const sky = Color(0xFF3F95F2);
  static const apricot = Color(0xFFFF8A3D);
  static const blush = Color(0xFFF2545B);
  static const gold = Color(0xFFFFB31A);
  static const lilac = purple;

  static const shadow = Color(0x1A5B2FC9);
  static const shadowSoft = Color(0x0D2C173F);

  /// 게임 모드 순서대로 쓰는 강조색. 첫 모드는 브랜드 보라.
  static const List<Color> crayons = <Color>[purple, sky, apricot, mint];
}

/// 여백 스케일.
///
/// 화면이 넉넉해 보이도록 섹션 사이는 [xl] 이상을 기본으로 씁니다.
class AppSpacing {
  const AppSpacing._();

  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 22;
  static const double xl = 28;
  static const double xxl = 40;

  /// 화면 좌우 기본 여백.
  static const double gutter = 24;

  /// 넓은 화면에서 한 줄이 지나치게 길어지지 않도록 잡는 상한.
  static const double maxContentWidth = 620;
}

class AppRadius {
  const AppRadius._();

  static const double xs = 12;
  static const double sm = 16;
  static const double md = 22;
  static const double lg = 28;
  static const double xl = 34;
  static const double pill = 999;
}

class AppDuration {
  const AppDuration._();

  static const Duration quick = Duration(milliseconds: 160);
  static const Duration base = Duration(milliseconds: 280);
  static const Duration slow = Duration(milliseconds: 460);
  static const Duration stamp = Duration(milliseconds: 620);
}

/// 남은 시간 비율에 따라 달라지는 강조색.
///
/// 여유 → 보라, 중간 → 주황, 촉박 → 붉은 톤으로 자연스럽게 넘어갑니다.
Color urgencyColor(double ratio) {
  if (ratio > 0.55) return AppPalette.purple;
  if (ratio > 0.28) {
    final t = ((0.55 - ratio) / 0.27).clamp(0.0, 1.0);
    return Color.lerp(AppPalette.purple, AppPalette.apricot, t) ?? AppPalette.apricot;
  }
  final t = ((0.28 - ratio) / 0.28).clamp(0.0, 1.0);
  return Color.lerp(AppPalette.apricot, AppPalette.blush, t) ?? AppPalette.blush;
}
