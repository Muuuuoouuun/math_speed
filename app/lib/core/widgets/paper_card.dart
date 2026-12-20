import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// 기본 패널.
///
/// 숫자 팡팡의 둥글고 하얀 카드에 보랏빛 그림자를 씁니다. [stitched]를 켜면
/// 연필 계산의 바느질 점선을 한 겹 더 그리고, [tapeLabel]을 주면 위쪽에
/// 스티커 라벨을 붙입니다.
class PaperCard extends StatelessWidget {
  const PaperCard({
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.accent,
    this.tapeLabel,
    this.stitched = false,
    this.elevated = true,
    this.tilt = 0,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  /// 카드 상단에 얇게 깔리는 색연필 띠. 없으면 그리지 않습니다.
  final Color? accent;

  /// 마스킹 테이프 위에 적을 짧은 문구.
  final String? tapeLabel;

  final bool stitched;
  final bool elevated;

  /// 라디안 단위 기울기. 손으로 붙인 듯한 미세한 각도를 줄 때 씁니다.
  final double tilt;

  @override
  Widget build(BuildContext context) {
    final accentColor = accent;

    Widget card = Container(
      decoration: BoxDecoration(
        color: AppPalette.card,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppPalette.line, width: 1.4),
        boxShadow: elevated
            ? const <BoxShadow>[
                BoxShadow(color: AppPalette.shadow, blurRadius: 28, offset: Offset(0, 12)),
                BoxShadow(color: AppPalette.shadowSoft, blurRadius: 4, offset: Offset(0, 2)),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.lg - 1.3),
        child: CustomPaint(
          foregroundPainter: stitched ? const _StitchPainter() : null,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (accentColor != null) Container(height: 6, color: accentColor),
              Padding(padding: padding, child: child),
            ],
          ),
        ),
      ),
    );

    if (tilt != 0) {
      card = Transform.rotate(angle: tilt, child: card);
    }

    final label = tapeLabel;
    if (label == null) {
      return card;
    }

    // 테이프가 카드 위쪽 테두리에 걸쳐 보이도록 여백을 미리 확보합니다.
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: <Widget>[
          card,
          Positioned(top: -12, child: WashiTape(label: label, color: accentColor)),
        ],
      ),
    );
  }
}

/// 카드 위에 붙는 스티커 라벨. (예전 이름: 마스킹 테이프)
class WashiTape extends StatelessWidget {
  const WashiTape({
    required this.label,
    this.color,
    super.key,
  });

  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final base = color ?? AppPalette.purple;
    return Transform.rotate(
      angle: -0.03,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(
          color: base,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: Colors.white, width: 2.4),
          boxShadow: <BoxShadow>[
            BoxShadow(color: base.withValues(alpha: 0.35), blurRadius: 10, offset: const Offset(0, 4)),
          ],
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontFamily: kDisplayFont,
            fontFamilyFallback: kDisplayFallback,
            fontSize: 14,
            letterSpacing: 0.4,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

/// 카드 안쪽에 그려지는 바느질 자국 점선.
class _StitchPainter extends CustomPainter {
  const _StitchPainter();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 40 || size.height < 40) return;

    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(7, 7, size.width - 14, size.height - 14),
      const Radius.circular(AppRadius.md),
    );
    final paint = Paint()
      ..color = AppPalette.line.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.round;

    canvas.drawPath(dashPath(Path()..addRRect(rect), dash: 5, gap: 5), paint);
  }

  @override
  bool shouldRepaint(covariant _StitchPainter oldDelegate) => false;
}

/// 임의의 경로를 점선으로 잘라 낸 새 경로를 돌려줍니다.
Path dashPath(Path source, {double dash = 6, double gap = 5}) {
  final result = Path();
  for (final metric in source.computeMetrics()) {
    var distance = 0.0;
    while (distance < metric.length) {
      final next = distance + dash;
      result.addPath(
        metric.extractPath(distance, next.clamp(0.0, metric.length)),
        Offset.zero,
      );
      distance = next + gap;
    }
  }
  return result;
}

/// 섹션 제목 위에 붙는 작은 라벨.
class SectionLabel extends StatelessWidget {
  const SectionLabel({
    required this.text,
    this.color,
    super.key,
  });

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? AppPalette.muted;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
        ),
        const SizedBox(width: AppSpacing.xs),
        Text(
          text,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(color: tint),
        ),
      ],
    );
  }
}
