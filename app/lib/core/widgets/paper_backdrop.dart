import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

/// 화면 전체에 깔리는 배경.
///
/// 숫자 팡팡의 라벤더 페이지 위에, 연습장 느낌을 남기는 옅은 모눈 점과
/// 보라·복숭아빛 큰 얼룩 두 개를 겹칩니다. 얼룩 위치는 고정이라 리빌드마다
/// 흔들리지 않습니다.
class PaperBackdrop extends StatelessWidget {
  const PaperBackdrop({
    required this.child,
    this.showMarginLine = false,
    super.key,
  });

  final Widget child;

  /// 왼쪽 세로 여백선(공책의 줄)을 그릴지 여부. 기본은 그리지 않습니다.
  final bool showMarginLine;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: <Widget>[
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _PagePainter(showMarginLine: showMarginLine),
              isComplex: true,
              willChange: false,
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _PagePainter extends CustomPainter {
  const _PagePainter({required this.showMarginLine});

  final bool showMarginLine;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    // 1) 라벤더 바탕. 아래로 갈수록 아주 살짝 진해집니다.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[AppPalette.paper, AppPalette.paper, AppPalette.paperDeep],
          stops: <double>[0, 0.6, 1],
        ).createShader(rect),
    );

    // 2) 큰 색 얼룩 두 개. 오른쪽 위 보라, 왼쪽 아래 복숭아.
    void blob(Offset center, double radius, Color color) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: <Color>[color, color.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: center, radius: radius)),
      );
    }

    final unit = math.max(size.width, 360.0);
    blob(Offset(size.width * 0.95, size.height * 0.06), unit * 0.62,
        AppPalette.lavender.withValues(alpha: 0.75));
    blob(Offset(size.width * 0.02, size.height * 0.78), unit * 0.55,
        AppPalette.peach.withValues(alpha: 0.42));

    // 3) 모눈 점. 연습장 느낌만 남도록 아주 옅게 둡니다.
    final dotPaint = Paint()..color = AppPalette.purple.withValues(alpha: 0.08);
    const spacing = 26.0;
    for (var y = spacing; y < size.height; y += spacing) {
      for (var x = spacing; x < size.width; x += spacing) {
        canvas.drawCircle(Offset(x, y), 1.1, dotPaint);
      }
    }

    // 4) 공책 왼쪽 여백선(선택).
    if (showMarginLine) {
      final contentWidth = math.min(
        size.width,
        AppSpacing.maxContentWidth + (AppSpacing.gutter * 2),
      );
      final contentLeft = (size.width - contentWidth) / 2;
      final marginX = contentLeft + math.min(contentWidth * 0.11, 46.0);
      canvas.drawLine(
        Offset(marginX, 0),
        Offset(marginX, size.height),
        Paint()
          ..color = AppPalette.margin.withValues(alpha: 0.3)
          ..strokeWidth = 1.4,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PagePainter oldDelegate) {
    return oldDelegate.showMarginLine != showMarginLine;
  }
}
