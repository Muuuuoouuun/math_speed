import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/paper_card.dart';

/// 숫자 팡팡 화면을 이루는 부품들: 무대, 입체 버튼, 리본, 시계 다이얼, 점수판.

/// 무대와 입체 버튼에서만 쓰는 색.
class StageColors {
  const StageColors._();

  static const nightTop = Color(0xFF1B1552);
  static const nightMid = Color(0xFF2B1D78);
  static const nightBottom = Color(0xFF4A30B4);
  static const feverTop = Color(0xFF3A1245);
  static const feverMid = Color(0xFF8A2A6E);
  static const feverBottom = Color(0xFFFF7A3A);
  static const violet = Color(0xFF7F5CEE);
  static const violetDeep = Color(0xFF4A2BB0);
  static const edge = Color(0xFF150F40);
  static const goldLine = Color(0xFFFFD96B);
  static const goldText = Color(0xFF5A3200);
}

TextStyle displayStyle(double size, {Color color = Colors.white, List<Shadow>? shadows}) => TextStyle(
      fontFamily: kDisplayFont,
      fontFamilyFallback: kDisplayFallback,
      fontSize: size,
      height: 1.15,
      color: color,
      shadows: shadows,
    );

enum StageMood {
  /// 플레이 무대. 별이 뜬 밤하늘이고, 불꽃이 붙으면 노을로 물듭니다.
  night,

  /// 시작·카운트다운·결과 무대. 가운데서 빛이 퍼집니다.
  rays,
}

/// 화면을 가득 채우는 둥근 무대.
class StagePanel extends StatelessWidget {
  const StagePanel({
    required this.child,
    this.mood = StageMood.night,
    this.onFire = false,
    super.key,
  });

  final Widget child;
  final StageMood mood;
  final bool onFire;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        boxShadow: const <BoxShadow>[BoxShadow(color: StageColors.edge, offset: Offset(0, 5))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(end: onFire ? 1 : 0),
          duration: AppDuration.slow,
          builder: (context, heat, child) => CustomPaint(
            painter: _StagePainter(mood: mood, heat: heat),
            child: child,
          ),
          child: SizedBox.expand(child: child),
        ),
      ),
    );
  }
}

class _StagePainter extends CustomPainter {
  const _StagePainter({required this.mood, required this.heat});

  final StageMood mood;

  /// 0은 밤하늘, 1은 불꽃 노을.
  final double heat;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    if (mood == StageMood.rays) {
      _paintRays(canvas, size, rect);
      return;
    }

    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            Color.lerp(StageColors.nightTop, StageColors.feverTop, heat)!,
            Color.lerp(StageColors.nightMid, StageColors.feverMid, heat)!,
            Color.lerp(StageColors.nightBottom, StageColors.feverBottom, heat)!,
          ],
          stops: const <double>[0, 0.5, 1],
        ).createShader(rect),
    );

    // 별 자리는 고정이라 다시 그려도 흔들리지 않습니다.
    final random = math.Random(7);
    for (var i = 0; i < 26; i++) {
      final at = Offset(random.nextDouble() * size.width, random.nextDouble() * size.height);
      final radius = 0.7 + random.nextDouble() * 1.1;
      canvas.drawCircle(
        at,
        radius,
        Paint()..color = Colors.white.withValues(alpha: 0.35 + random.nextDouble() * 0.45),
      );
    }
  }

  void _paintRays(Canvas canvas, Size size, Rect rect) {
    final center = Offset(size.width / 2, size.height * 0.36);
    final reach = size.longestSide;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const RadialGradient(
          colors: <Color>[StageColors.violet, StageColors.violetDeep],
        ).createShader(Rect.fromCircle(center: center, radius: reach * 0.72)),
    );
    final ray = Paint()..color = Colors.white.withValues(alpha: 0.055);
    const count = 14;
    for (var i = 0; i < count; i++) {
      final from = (math.pi * 2 / count) * i;
      final to = from + math.pi / count;
      canvas.drawPath(
        Path()
          ..moveTo(center.dx, center.dy)
          ..lineTo(center.dx + math.cos(from) * reach, center.dy + math.sin(from) * reach)
          ..lineTo(center.dx + math.cos(to) * reach, center.dy + math.sin(to) * reach)
          ..close(),
        ray,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StagePainter oldDelegate) =>
      oldDelegate.mood != mood || oldDelegate.heat != heat;
}

/// 누르면 두께만큼 내려앉는 입체 면.
class _Pressable extends StatefulWidget {
  const _Pressable({
    required this.onTap,
    required this.face,
    required this.edge,
    required this.radius,
    required this.depth,
    required this.child,
    this.border,
    super.key,
  });

  final VoidCallback? onTap;
  final Gradient face;
  final Color edge;
  final double radius;
  final double depth;
  final Widget child;
  final Border? border;

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final sink = _down ? widget.depth - 1 : 0.0;
    return Padding(
      padding: EdgeInsets.only(bottom: widget.depth),
      child: Semantics(
        button: true,
        enabled: widget.onTap != null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 70),
          transform: Matrix4.translationValues(0, sink, 0),
          decoration: BoxDecoration(
            gradient: widget.face,
            border: widget.border,
            borderRadius: BorderRadius.circular(widget.radius),
            boxShadow: <BoxShadow>[
              BoxShadow(color: widget.edge, offset: Offset(0, widget.depth - sink)),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: widget.onTap,
              onHighlightChanged: (down) => setState(() => _down = down),
              borderRadius: BorderRadius.circular(widget.radius),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// 화면마다 하나뿐인 주황 버튼.
class BigButton extends StatelessWidget {
  const BigButton({
    required this.label,
    required this.onTap,
    this.icon,
    this.height = 62,
    this.tapKey,
    super.key,
  });

  final String label;

  /// null이면 흐리게 잠깁니다.
  final VoidCallback? onTap;
  final IconData? icon;
  final double height;
  final Key? tapKey;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final edge = enabled ? const Color(0xFFA42A0B) : const Color(0xFFBFB1E3);
    return _Pressable(
      key: tapKey,
      onTap: onTap,
      radius: height / 2,
      depth: 6,
      edge: edge,
      face: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: enabled
            ? const <Color>[Color(0xFFFF9A5C), Color(0xFFFF481D), Color(0xFFEC3C12)]
            : const <Color>[Color(0xFFE2DAF6), Color(0xFFD5CAF0), Color(0xFFD0C4EE)],
        stops: const <double>[0, 0.65, 1],
      ),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              children: <Widget>[
                Text(
                  label,
                  style: displayStyle(
                    height * 0.4,
                    color: enabled ? Colors.white : const Color(0xFF8E7DB8),
                    shadows: enabled ? <Shadow>[Shadow(color: edge, offset: const Offset(0, 2))] : null,
                  ),
                ),
                if (icon != null) ...<Widget>[
                  const SizedBox(width: AppSpacing.xs),
                  Icon(icon, color: enabled ? Colors.white : const Color(0xFF8E7DB8), size: height * 0.46),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 무대 밖에 놓는 하얀 키. 보조 동작에 씁니다.
class KeyButton extends StatelessWidget {
  const KeyButton({
    required this.onTap,
    this.icon,
    this.label,
    this.tooltip,
    this.width = 48,
    this.height = 48,
    super.key,
  }) : assert(icon != null || label != null, '아이콘이나 글자가 하나는 있어야 합니다');

  final VoidCallback onTap;
  final IconData? icon;
  final String? label;
  final String? tooltip;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final button = _Pressable(
      onTap: onTap,
      radius: AppRadius.sm,
      depth: 4,
      edge: const Color(0xFFC3B5EE),
      border: Border.all(color: const Color(0xFFE2D9FA), width: 1.5),
      face: const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[Colors.white, Color(0xFFF6F2FF)],
      ),
      child: SizedBox(
        width: width,
        height: height,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            if (icon != null) Icon(icon, color: AppPalette.purpleDeep, size: label == null ? 24 : 21),
            if (label != null)
              Text(label!, style: displayStyle(icon == null ? 18 : 12, color: AppPalette.purpleDeep)),
          ],
        ),
      ),
    );
    final hint = tooltip;
    return hint == null ? button : Tooltip(message: hint, child: button);
  }
}

/// 무대 위에 거는 제목 리본.
class StageRibbon extends StatelessWidget {
  const StageRibbon({required this.text, this.celebrate = false, super.key});

  final String text;

  /// 최고 기록처럼 축하할 때는 주황, 보통은 보라.
  final bool celebrate;

  @override
  Widget build(BuildContext context) {
    final top = celebrate ? const Color(0xFFFF8A4C) : const Color(0xFF8F6CFF);
    final bottom = celebrate ? AppPalette.orange : const Color(0xFF6A4FD6);
    final deep = celebrate ? const Color(0xFFB83A14) : const Color(0xFF3B2690);

    return CustomPaint(
      painter: _RibbonTailPainter(color: deep),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 8),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[top, bottom],
            ),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: <BoxShadow>[BoxShadow(color: deep, offset: const Offset(0, 4))],
          ),
          child: Text(
            text,
            style: displayStyle(26, shadows: <Shadow>[Shadow(color: deep, offset: const Offset(0, 2))]),
          ),
        ),
      ),
    );
  }
}

class _RibbonTailPainter extends CustomPainter {
  const _RibbonTailPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final top = size.height * 0.28;
    final bottom = size.height + 8;
    for (final mirror in <bool>[false, true]) {
      double x(double value) => mirror ? size.width - value : value;
      canvas.drawPath(
        Path()
          ..moveTo(x(34), top)
          ..lineTo(x(0), top)
          ..lineTo(x(11), (top + bottom) / 2)
          ..lineTo(x(0), bottom)
          ..lineTo(x(34), bottom)
          ..close(),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RibbonTailPainter oldDelegate) => oldDelegate.color != color;
}

/// 목표나 최고 기록을 담는 금색 알약.
class GoldPill extends StatelessWidget {
  const GoldPill({required this.text, super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 5, 16, 5),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0xFFFFE48A), Color(0xFFF6B73C)],
        ),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: const Color(0xFFFFF3C4), width: 2.5),
        boxShadow: const <BoxShadow>[BoxShadow(color: Color(0xFFA9681A), offset: Offset(0, 3))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const CircleAvatar(
            radius: 11,
            backgroundColor: Colors.white,
            child: Icon(Icons.star_rounded, size: 17, color: Color(0xFFF08A1C)),
          ),
          const SizedBox(width: AppSpacing.xs),
          Text(text, style: displayStyle(17, color: StageColors.goldText)),
        ],
      ),
    );
  }
}

/// 남은 시간을 고리로 두른 동그란 시계.
class TimeDial extends StatelessWidget {
  const TimeDial({
    required this.ratio,
    required this.text,
    required this.color,
    this.size = 50,
    super.key,
  });

  final double ratio;
  final String text;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '남은 시간 $text',
      excludeSemantics: true,
      child: Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          boxShadow: <BoxShadow>[BoxShadow(color: Color(0xFFB7A6F0), offset: Offset(0, 4))],
        ),
        child: CustomPaint(
          painter: RingPainter(ratio: ratio, color: color, track: const Color(0xFFE7E0FF), width: 5),
          child: Padding(
            padding: const EdgeInsets.all(9),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(text, style: displayStyle(20, color: Color.lerp(color, AppPalette.ink, 0.3)!)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class RingPainter extends CustomPainter {
  const RingPainter({
    required this.ratio,
    required this.color,
    required this.track,
    required this.width,
  });

  final double ratio;
  final Color color;
  final Color track;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(width / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    canvas.drawArc(rect, 0, math.pi * 2, false, paint..color = track);
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * ratio.clamp(0.0, 1.0),
      false,
      paint
        ..color = color
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant RingPainter oldDelegate) =>
      oldDelegate.ratio != ratio || oldDelegate.color != color;
}

/// 금테 두른 보라 점수판. 아래 막대는 목표(최고 기록이나 문제 수)까지의 거리입니다.
class ScorePlaque extends StatelessWidget {
  const ScorePlaque({
    required this.value,
    required this.caption,
    required this.ratio,
    super.key,
  });

  final String value;
  final String caption;
  final double ratio;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 50,
      padding: const EdgeInsets.fromLTRB(10, 0, 12, 0),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0xFF8A63F0), Color(0xFF6240CB)],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: StageColors.goldLine, width: 2.5),
        boxShadow: const <BoxShadow>[BoxShadow(color: Color(0xFF3B2690), offset: Offset(0, 4))],
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.star_rounded, color: Color(0xFFFFCB45), size: 26),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Text(value, style: displayStyle(20)),
                    const SizedBox(width: AppSpacing.xxs),
                    Expanded(
                      child: Text(
                        caption,
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xE6FFFFFF),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                GaugeBar(ratio: ratio, color: StageColors.goldLine, height: 6),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class GaugeBar extends StatelessWidget {
  const GaugeBar({required this.ratio, required this.color, this.height = 12, super.key});

  final double ratio;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: ratio.clamp(0.0, 1.0)),
      duration: AppDuration.base,
      builder: (context, value, _) => LinearProgressIndicator(
        value: value,
        minHeight: height,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        backgroundColor: Colors.white.withValues(alpha: 0.22),
        valueColor: AlwaysStoppedAnimation<Color>(color),
      ),
    );
  }
}

/// 식 뒤에 붙는 답 칸. 비면 점선 `?`, 쓰면 읽은 숫자가 들어옵니다.
class AnswerSlot extends StatelessWidget {
  const AnswerSlot({required this.text, this.correct = false, this.size = 60, super.key});

  final String text;

  /// 정답과 같으면 초록으로 바뀝니다.
  final bool correct;
  final double size;

  @override
  Widget build(BuildContext context) {
    final empty = text.isEmpty;
    final color = correct ? const Color(0xFF1C9A5B) : AppPalette.purple;
    final radius = Radius.circular(size * 0.24);

    return CustomPaint(
      painter: empty ? _DashedBoxPainter(radius: radius) : null,
      child: Container(
        height: size,
        constraints: BoxConstraints(minWidth: size),
        padding: EdgeInsets.symmetric(horizontal: size * 0.16),
        alignment: Alignment.center,
        decoration: empty
            ? null
            : BoxDecoration(
                color: correct ? const Color(0xFFDDF8E6) : const Color(0xFFF0EAFF),
                borderRadius: BorderRadius.all(radius),
                border: Border.all(color: color, width: 3),
              ),
        child: Text(
          empty ? '?' : text,
          key: const Key('answer-slot'),
          style: displayStyle(size * 0.72, color: empty ? const Color(0xFFA48AF2) : color),
        ),
      ),
    );
  }
}

class _DashedBoxPainter extends CustomPainter {
  const _DashedBoxPainter({required this.radius});

  final Radius radius;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      dashPath(
        Path()..addRRect(RRect.fromRectAndRadius((Offset.zero & size).deflate(1.5), radius)),
        dash: 7,
        gap: 5,
      ),
      Paint()
        ..color = AppPalette.purple
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6,
    );
  }

  @override
  bool shouldRepaint(covariant _DashedBoxPainter oldDelegate) => oldDelegate.radius != radius;
}

/// 불꽃까지 남은 연속 정답을 세는 세로 레일. 다섯 칸이 차면 불꽃이 붙습니다.
class FireRail extends StatelessWidget {
  const FireRail({required this.combo, required this.multiplier, super.key});

  static const int cells = 5;

  final int combo;

  /// 다음 정답의 회복 배율. 1이면 아직 불꽃이 아닙니다.
  final double multiplier;

  @override
  Widget build(BuildContext context) {
    final onFire = multiplier > 1;
    final badge = BoxDecoration(
      gradient: onFire
          ? const LinearGradient(colors: <Color>[Color(0xFFFF9A3C), Color(0xFFFF5E3A)])
          : const LinearGradient(colors: <Color>[Color(0xFF2B1D5C), Color(0xFF2B1D5C)]),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: onFire ? Colors.white : const Color(0xFFFFD23F), width: 2),
    );

    return Semantics(
      label: onFire ? '$combo연속, 회복 시간 ${_format(multiplier)}배' : '$combo연속',
      excludeSemantics: true,
      child: Column(
        children: <Widget>[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: badge,
            child: combo == 0
                ? Text('불꽃', style: displayStyle(13))
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      children: <Widget>[
                        Icon(
                          Icons.local_fire_department_rounded,
                          size: 14,
                          color: onFire ? Colors.white : const Color(0xFFFFB347),
                        ),
                        Text('$combo', style: displayStyle(14)),
                      ],
                    ),
                  ),
          ),
          Expanded(
            child: Container(
              width: 28,
              margin: const EdgeInsets.symmetric(vertical: 3),
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: onFire ? const Color(0xFFFFD23F) : Colors.white.withValues(alpha: 0.25),
                  width: 2,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: <Widget>[
                  for (var i = cells - 1; i >= 0; i--)
                    AnimatedContainer(
                      duration: AppDuration.quick,
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i < combo ? const Color(0xFFFFB82E) : Colors.white.withValues(alpha: 0.18),
                        border: Border.all(
                          color: i < combo ? const Color(0xFFFFF3C0) : Colors.white.withValues(alpha: 0.4),
                          width: 2,
                        ),
                        boxShadow: i < combo
                            ? const <BoxShadow>[BoxShadow(color: Color(0xFFFFB020), blurRadius: 8)]
                            : null,
                      ),
                    ),
                ],
              ),
            ),
          ),
          // 배율 자리는 늘 비워 두어 불꽃이 붙을 때 레일 길이가 변하지 않습니다.
          SizedBox(
            height: 22,
            child: onFire
                ? Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(9)),
                    child: FittedBox(
                      child: Text(
                        '×${_format(multiplier)}',
                        style: displayStyle(13, color: const Color(0xFFD9481F)),
                      ),
                    ),
                  )
                : null,
          ),
        ],
      ),
    );
  }

  static String _format(double value) =>
      value.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
}
