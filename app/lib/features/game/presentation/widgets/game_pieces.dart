import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/paper_card.dart';

/// 결과 화면에서 쓰는 숫자 타일.
class StatTile extends StatelessWidget {
  const StatTile({
    required this.label,
    required this.value,
    this.accent,
    super.key,
  });

  final String label;
  final String value;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tint = accent ?? AppPalette.graphite;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.sm),
      decoration: BoxDecoration(
        color: AppPalette.cardSunk,
        borderRadius: BorderRadius.circular(AppRadius.xs),
        border: Border.all(color: AppPalette.lineSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(label, style: theme.textTheme.labelSmall),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: theme.textTheme.titleLarge?.copyWith(color: tint),
            ),
          ),
        ],
      ),
    );
  }
}

/// 프로필/상태를 보여 주는 작은 알약 라벨.
class PaperChip extends StatelessWidget {
  const PaperChip({
    required this.label,
    this.color,
    this.filled = false,
    super.key,
  });

  final String label;
  final Color? color;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? AppPalette.muted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: filled ? tint.withValues(alpha: 0.16) : AppPalette.card,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: filled ? tint.withValues(alpha: 0.5) : AppPalette.line),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: filled ? Color.lerp(tint, AppPalette.ink, 0.3) : AppPalette.graphite,
        ),
      ),
    );
  }
}

/// 규칙 안내처럼 짧은 문장을 담는 메모 줄.
class NoteLine extends StatelessWidget {
  const NoteLine({
    required this.text,
    this.color,
    super.key,
  });

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? AppPalette.muted;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}

/// 섹션 제목 + 손그림 밑줄 묶음.
class SectionHeading extends StatelessWidget {
  const SectionHeading({
    required this.label,
    required this.title,
    this.accent,
    super.key,
  });

  final String label;
  final String title;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SectionLabel(text: label, color: accent),
        const SizedBox(height: AppSpacing.xxs),
        Text(title, style: theme.textTheme.titleLarge),
      ],
    );
  }
}

/// 1234567 → "1,234,567".
String formatThousands(int value) {
  final negative = value < 0;
  final digits = value.abs().toString();
  final buffer = StringBuffer(negative ? '-' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return buffer.toString();
}

/// 숫자 팡팡의 유리구슬 같은 숫자 방울.
class NumberBubble extends StatelessWidget {
  const NumberBubble({
    required this.label,
    this.size = 44,
    this.color = AppPalette.purple,
    super.key,
  });

  final String label;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final light = Color.lerp(color, Colors.white, 0.55)!;
    final deep = Color.lerp(color, AppPalette.ink, 0.3)!;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-0.3, -0.4),
          radius: 0.9,
          colors: <Color>[light, color],
          stops: const <double>[0, 0.72],
        ),
        border: Border.all(color: const Color(0xE6FFFFFF), width: size * 0.045),
        boxShadow: <BoxShadow>[BoxShadow(color: deep, offset: Offset(0, size * 0.07))],
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: kDisplayFont,
          fontFamilyFallback: kDisplayFallback,
          fontSize: size * 0.54,
          height: 1.1,
          color: Colors.white,
          shadows: <Shadow>[Shadow(color: deep, offset: const Offset(0, 2))],
        ),
      ),
    );
  }
}
