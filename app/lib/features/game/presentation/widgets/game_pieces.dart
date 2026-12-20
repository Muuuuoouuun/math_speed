import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/paper_card.dart';
import '../../domain/practice_rules.dart';

/// 시작 화면에서 고르는 난이도 카드.
///
/// 선택한 카드만 색연필 색으로 채워지고, 나머지는 옅은 종이 상태로 남습니다.
///
/// 연습(`features/game`)과 시간제(`features/time_attack`)가 각자 모드 설정을
/// 갖고 있어서, 설정 객체 대신 화면에 필요한 값만 받습니다.
class ModeCard extends StatelessWidget {
  const ModeCard({
    required this.label,
    required this.description,
    required this.initialTimeMs,
    required this.bonusTimeMs,
    required this.modeIndex,
    required this.accent,
    required this.selected,
    required this.onTap,
    this.bestScore,
    super.key,
  });

  final String label;
  final String description;
  final int initialTimeMs;
  final int bonusTimeMs;

  /// 0: 단순계산, 1: 사칙연산, 2: 두자리수, 3: 세자리수. 뱃지 기호를 고릅니다.
  final int modeIndex;
  final Color accent;
  final bool selected;
  final VoidCallback onTap;

  /// 이 난이도의 연습 최고 점수. 아직 없으면 null.
  final int? bestScore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final seconds = (initialTimeMs / 1000).round();

    return Semantics(
      button: true,
      selected: selected,
      label: '$label 난이도',
      child: AnimatedContainer(
        duration: AppDuration.base,
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.14) : AppPalette.card,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: selected ? accent : AppPalette.line,
            width: selected ? 2 : 1.3,
          ),
          boxShadow: selected
              ? <BoxShadow>[
                  BoxShadow(
                    color: accent.withValues(alpha: 0.18),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.md),
              child: Row(
                children: <Widget>[
                  _ModeGlyph(accent: accent, selected: selected, modeIndex: modeIndex),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(label, style: theme.textTheme.titleLarge),
                        const SizedBox(height: 3),
                        Text(description, style: theme.textTheme.bodyMedium),
                        if ((bestScore ?? 0) > 0) ...<Widget>[
                          const SizedBox(height: 4),
                          Row(
                            children: <Widget>[
                              Icon(
                                Icons.emoji_events_rounded,
                                size: 14,
                                color: Color.lerp(accent, AppPalette.ink, 0.25),
                              ),
                              const SizedBox(width: 3),
                              Flexible(
                                child: Text(
                                  '최고 ${formatThousands(bestScore!)}점',
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: Color.lerp(accent, AppPalette.ink, 0.35),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      Text('$seconds초', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(
                        '+${(bonusTimeMs / 1000).toStringAsFixed(1)}초',
                        style: theme.textTheme.labelSmall,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 난이도마다 다른 작은 도형 뱃지.
class _ModeGlyph extends StatelessWidget {
  const _ModeGlyph({
    required this.accent,
    required this.selected,
    required this.modeIndex,
  });

  final Color accent;
  final bool selected;
  final int modeIndex;

  @override
  Widget build(BuildContext context) {
    final symbol = switch (modeIndex) {
      0 => '+',
      1 => '×',
      2 => '2',
      _ => '3',
    };

    if (selected) {
      return NumberBubble(label: symbol, size: 44, color: accent);
    }
    return Container(
      width: 44,
      height: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.14),
        shape: BoxShape.circle,
        border: Border.all(color: accent.withValues(alpha: 0.35), width: 1.4),
      ),
      child: Text(
        symbol,
        style: TextStyle(
          fontFamily: kDisplayFont,
          fontFamilyFallback: kDisplayFallback,
          fontSize: 22,
          color: Color.lerp(accent, AppPalette.ink, 0.3),
        ),
      ),
    );
  }
}

enum FeedbackTone { success, retry }

/// 정답/오답 직후에 잠깐 뜨는 도장 카드.
class FeedbackStamp extends StatelessWidget {
  const FeedbackStamp({
    required this.tone,
    required this.title,
    required this.body,
    required this.trailing,
    this.stampText,
    super.key,
  });

  final FeedbackTone tone;
  final String title;
  final String body;
  final String trailing;

  /// 도장 안 글자. 비우면 정답/다시를 씁니다.
  final String? stampText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = tone == FeedbackTone.success ? AppPalette.mint : AppPalette.blush;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: accent.withValues(alpha: 0.45), width: 1.4),
      ),
      child: Row(
        children: <Widget>[
          Transform.rotate(
            angle: -0.12,
            child: Container(
              width: 54,
              height: 54,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppPalette.card,
                shape: BoxShape.circle,
                border: Border.all(color: accent, width: 2.2),
              ),
              child: Text(
                stampText ?? (tone == FeedbackTone.success ? '정답' : '다시'),
                style: TextStyle(
                  color: Color.lerp(accent, AppPalette.ink, 0.35),
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title, style: theme.textTheme.titleMedium?.copyWith(color: AppPalette.ink)),
                const SizedBox(height: 2),
                Text(body, style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Text(
            trailing,
            style: theme.textTheme.titleLarge?.copyWith(
              color: Color.lerp(accent, AppPalette.ink, 0.3),
            ),
          ),
        ],
      ),
    );
  }
}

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

/// 플레이 중 연속 정답을 보여 주는 칩.
///
/// 5연속부터는 불꽃 아이콘과 회복 배율이 함께 붙어서, 지금 흐름을 끊지
/// 않는 게 왜 이득인지 한눈에 보이게 합니다.
class ComboChip extends StatelessWidget {
  const ComboChip({
    required this.combo,
    required this.fireLevel,
    required this.multiplier,
    super.key,
  });

  final int combo;

  /// 0: 보통, 1: 불꽃, 2: 센 불꽃.
  final int fireLevel;

  /// 다음 정답에 적용될 회복 배율.
  final double multiplier;

  @override
  Widget build(BuildContext context) {
    final onFire = fireLevel > 0;
    final tint = switch (fireLevel) {
      0 => AppPalette.gold,
      1 => AppPalette.apricot,
      _ => AppPalette.blush,
    };
    final label = onFire ? '$combo연속 ×${_formatMultiplier(multiplier)}' : '$combo연속';

    return TweenAnimationBuilder<double>(
      key: ValueKey<int>(combo),
      tween: Tween<double>(begin: 1.18, end: 1),
      duration: AppDuration.base,
      curve: Curves.easeOutBack,
      builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: tint.withValues(alpha: onFire ? 0.24 : 0.16),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: tint.withValues(alpha: onFire ? 0.85 : 0.5), width: onFire ? 1.6 : 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (onFire) ...<Widget>[
              Icon(Icons.local_fire_department_rounded, size: 15, color: Color.lerp(tint, AppPalette.ink, 0.2)),
              const SizedBox(width: 3),
            ],
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: Color.lerp(tint, AppPalette.ink, 0.35),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _formatMultiplier(double value) {
    final text = value.toStringAsFixed(2);
    return text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }
}

/// 시계 옆에 잠깐 떠올랐다 사라지는 "+1.7초" / "-2초" 표시.
class TimeDeltaPopup extends StatelessWidget {
  const TimeDeltaPopup({
    required this.deltaMs,
    this.boosted = false,
    super.key,
  });

  final int deltaMs;

  /// 불꽃 배율이 붙은 회복이면 색을 더 진하게 합니다.
  final bool boosted;

  @override
  Widget build(BuildContext context) {
    if (deltaMs == 0) return const SizedBox.shrink();
    final gain = deltaMs > 0;
    final tint = gain ? (boosted ? AppPalette.apricot : AppPalette.mint) : AppPalette.blush;
    final seconds = (deltaMs.abs() / 1000).toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
    final text = '${gain ? '+' : '-'}$seconds초';

    return IgnorePointer(
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: 1),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (context, t, child) {
          // 앞의 30%는 튀어 오르고, 뒤의 40%에서 사라집니다.
          final opacity = t < 0.6 ? 1.0 : (1 - ((t - 0.6) / 0.4)).clamp(0.0, 1.0);
          return Opacity(
            opacity: opacity,
            child: Transform.translate(offset: Offset(0, -18 * t), child: child),
          );
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: AppPalette.card,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(color: tint, width: 1.6),
            boxShadow: const <BoxShadow>[
              BoxShadow(color: AppPalette.shadow, blurRadius: 8, offset: Offset(0, 3)),
            ],
          ),
          child: Text(
            text,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: Color.lerp(tint, AppPalette.ink, 0.3),
            ),
          ),
        ),
      ),
    );
  }
}

/// 결과 화면의 "최고 기록" 도장.
class NewBestStamp extends StatelessWidget {
  const NewBestStamp({this.previousScore, super.key});

  /// 넘어선 이전 기록. 첫 기록이면 null.
  final int? previousScore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final previous = previousScore;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 1.6, end: 1),
      duration: AppDuration.stamp,
      curve: Curves.elasticOut,
      builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
      child: Transform.rotate(
        angle: -0.05,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
          decoration: BoxDecoration(
            color: AppPalette.gold.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: AppPalette.gold, width: 2),
          ),
          child: Column(
            children: <Widget>[
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Icon(Icons.emoji_events_rounded, size: 18, color: AppPalette.gold),
                  const SizedBox(width: AppSpacing.xxs),
                  Text(
                    previous == null ? '첫 기록이에요!' : '최고 기록 경신!',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: Color.lerp(AppPalette.gold, AppPalette.ink, 0.4),
                    ),
                  ),
                ],
              ),
              if (previous != null) Text('지난 최고 ${formatThousands(previous)}점', style: theme.textTheme.labelSmall),
            ],
          ),
        ),
      ),
    );
  }
}

/// 결과 화면의 "다시 볼 문제" 목록.
///
/// 틀린 문제는 내가 쓴 답에 취소선을 긋고 정답을 옆에 적어, 채점된 연습장처럼
/// 보이게 합니다.
class MissedProblemList extends StatelessWidget {
  const MissedProblemList({
    required this.items,
    this.maxItems = 8,
    super.key,
  });

  final List<MissedProblem> items;
  final int maxItems;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shown = items.take(maxItems).toList();
    final hidden = items.length - shown.length;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
      decoration: BoxDecoration(
        color: AppPalette.card,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: AppPalette.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (var i = 0; i < shown.length; i++)
            Container(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              decoration: BoxDecoration(
                border: i == shown.length - 1 && hidden <= 0
                    ? null
                    : const Border(bottom: BorderSide(color: AppPalette.rule)),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${shown[i].prompt} =',
                        style: theme.textTheme.titleMedium?.copyWith(color: AppPalette.ink),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  if (shown[i].passed)
                    Text('넘김', style: theme.textTheme.labelSmall?.copyWith(color: AppPalette.muted))
                  else
                    Text(
                      shown[i].submitted!,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: AppPalette.muted,
                        decoration: TextDecoration.lineThrough,
                        decorationColor: AppPalette.blush,
                        decorationThickness: 2,
                      ),
                    ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    '${shown[i].expected}',
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: Color.lerp(AppPalette.blush, AppPalette.ink, 0.35),
                    ),
                  ),
                ],
              ),
            ),
          if (hidden > 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              child: Text(
                '외 $hidden문제',
                textAlign: TextAlign.center,
                style: theme.textTheme.labelSmall,
              ),
            ),
        ],
      ),
    );
  }
}

/// 숫자 뒤에 붙는 "이었어요/였어요"를 고릅니다.
///
/// 읽을 때 받침으로 끝나는 숫자(0 영, 1 일, 3 삼, 6 육, 7 칠, 8 팔, 그리고
/// 10·100·1000처럼 0으로 끝나는 십·백·천)는 "이었어요", 나머지는 "였어요".
String wasAnswer(int value) {
  final last = value.abs() % 10;
  const withBatchim = <int>{0, 1, 3, 6, 7, 8};
  return '$value${withBatchim.contains(last) ? '이었어요' : '였어요'}';
}

/// 숫자 팡팡의 보라색 숫자 방울 하나.
///
/// 위쪽 왼편에 빛이 맺힌 구슬처럼 그립니다. 숫자는 흰색 둥근 글꼴입니다.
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
    final light = Color.lerp(color, Colors.white, 0.45)!;
    final deep = Color.lerp(color, AppPalette.ink, 0.35)!;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-0.35, -0.45),
          radius: 0.95,
          colors: <Color>[light, color, deep],
          stops: const <double>[0, 0.55, 1],
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: size * 0.28, offset: Offset(0, size * 0.12)),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          // 윗부분 반사광.
          Positioned(
            top: size * 0.1,
            left: size * 0.2,
            child: Container(
              width: size * 0.34,
              height: size * 0.16,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: size * 0.12),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: TextStyle(
                  fontFamily: kDisplayFont,
                  fontFamilyFallback: kDisplayFallback,
                  fontSize: size * 0.56,
                  height: 1.1,
                  color: Colors.white,
                  shadows: <Shadow>[Shadow(color: deep.withValues(alpha: 0.5), offset: const Offset(0, 1.5))],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 숫자를 한 글자씩 방울에 담아 늘어놓습니다. "-12" → (-)(1)(2)
///
/// 새 글자가 붙으면 그 방울만 '팡' 하고 커졌다 돌아옵니다.
class NumberBubbles extends StatelessWidget {
  const NumberBubbles({
    required this.text,
    this.size = 40,
    this.color = AppPalette.purple,
    this.maxBubbles = 6,
    super.key,
  });

  final String text;
  final double size;
  final Color color;

  /// 이보다 길면 방울 대신 글자로 보여 줍니다(인식기가 엉뚱한 긴 문자열을 줄 때).
  final int maxBubbles;

  @override
  Widget build(BuildContext context) {
    final chars = text.characters.toList();
    if (chars.length > maxBubbles) {
      return Text(text,
          style: TextStyle(
              fontFamily: kDisplayFont, fontFamilyFallback: kDisplayFallback, fontSize: size * 0.6, color: color));
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var i = 0; i < chars.length; i++) ...<Widget>[
          if (i > 0) SizedBox(width: size * 0.08),
          TweenAnimationBuilder<double>(
            key: ValueKey<String>('$i-${chars[i]}'),
            tween: Tween<double>(begin: 0.4, end: 1),
            duration: AppDuration.base,
            curve: Curves.easeOutBack,
            builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
            child: NumberBubble(label: chars[i], size: size, color: color),
          ),
        ],
      ],
    );
  }
}

/// 손글씨에서 읽은 답(또는 직접 입력한 답)을 숫자 방울로 보여 주는 칸.
class AnswerPreview extends StatelessWidget {
  const AnswerPreview({required this.value, required this.accent, super.key});

  /// 비어 있거나 null이면 "아직 없어요".
  final String? value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shown = value;
    final hasValue = shown != null && shown.isNotEmpty;

    return Container(
      height: 58,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      decoration: BoxDecoration(
        color: hasValue ? accent.withValues(alpha: 0.10) : AppPalette.cardSunk,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(
          color: hasValue ? accent.withValues(alpha: 0.45) : AppPalette.lineSoft,
          width: 1.3,
        ),
      ),
      child: Row(
        children: <Widget>[
          Text('읽은 답', style: theme.textTheme.labelSmall),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: hasValue
                  ? FittedBox(
                      fit: BoxFit.scaleDown,
                      child: NumberBubbles(text: shown, size: 38, color: accent),
                    )
                  : Text(
                      '아직 없어요',
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(color: AppPalette.faint),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
