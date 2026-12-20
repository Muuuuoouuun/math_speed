import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

/// 앱 캐릭터 "팡이". 숫자 팡팡의 보라색 숫자 친구입니다.
///
/// [mood]에 따라 자세가 바뀝니다.
/// - [MascotMood.happy]: 헤드폰을 쓰고 손을 흔드는 기본 자세
/// - [MascotMood.cheer]: 로켓을 타고 날아오르는 자세(정답·좋은 결과)
/// - [MascotMood.sleepy]: 기본 자세를 흐리게, 천천히(기다림·아쉬운 결과)
///
/// [bobbing]을 켜면 위아래로 둥실둥실 떠 있습니다.
class BuddyMascot extends StatefulWidget {
  const BuddyMascot({
    this.size = 96,
    this.bobbing = true,
    this.mood = MascotMood.happy,
    super.key,
  });

  /// 대략적인 가로 폭. 그림은 정사각형이라 높이는 [size]의 1.15배를 잡습니다.
  final double size;
  final bool bobbing;
  final MascotMood mood;

  static const String helloAsset = 'assets/art/buddy-hello.png';
  static const String rocketAsset = 'assets/art/buddy-rocket.png';

  @override
  State<BuddyMascot> createState() => _BuddyMascotState();
}

enum MascotMood { happy, cheer, sleepy }

class _BuddyMascotState extends State<BuddyMascot> with SingleTickerProviderStateMixin {
  // 지연 초기화로 두면 bobbing이 꺼진 채로 살다가 dispose 시점에 컨트롤러가
  // 처음 만들어지면서 터집니다. initState에서 미리 만들어 둡니다.
  late final AnimationController _controller;

  Duration get _period => widget.mood == MascotMood.sleepy
      ? const Duration(milliseconds: 3600)
      : const Duration(milliseconds: 2200);

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: _period);
    if (widget.bobbing) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant BuddyMascot oldWidget) {
    super.didUpdateWidget(oldWidget);
    _controller.duration = _period;
    if (widget.bobbing && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    } else if (!widget.bobbing && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mood = widget.mood;
    final side = widget.size * 1.15;
    Widget picture = Image.asset(
      mood == MascotMood.cheer ? BuddyMascot.rocketAsset : BuddyMascot.helloAsset,
      width: side,
      height: side,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
      // 그림을 못 읽어도 자리를 비우지 않도록 보라색 동그라미를 둡니다.
      errorBuilder: (context, error, stack) => _FallbackBuddy(size: side),
    );
    if (mood == MascotMood.sleepy) {
      picture = Opacity(opacity: 0.72, child: picture);
    }

    // 발밑 그림자. 떠오를수록 작고 옅어집니다.
    Widget withShadow(double lift) {
      return SizedBox(
        width: side,
        height: side + 10,
        child: Stack(
          alignment: Alignment.topCenter,
          children: <Widget>[
            Positioned(
              bottom: 0,
              child: Container(
                width: side * (0.5 - lift * 0.08),
                height: 9,
                decoration: BoxDecoration(
                  color: AppPalette.purpleDeep.withValues(alpha: 0.12 - lift * 0.04),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
            ),
            Transform.translate(offset: Offset(0, -lift * 8), child: picture),
          ],
        ),
      );
    }

    if (!widget.bobbing) return withShadow(0.5);

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final lift = Curves.easeInOut.transform(_controller.value);
        final tilt = mood == MascotMood.cheer ? -0.04 + lift * 0.08 : -0.02 + lift * 0.04;
        return Transform.rotate(angle: tilt, child: withShadow(lift));
      },
    );
  }
}

class _FallbackBuddy extends StatelessWidget {
  const _FallbackBuddy({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: size * 0.7,
        height: size * 0.7,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            center: Alignment(-0.3, -0.4),
            colors: <Color>[Color(0xFFB79BFF), AppPalette.purple, AppPalette.purpleDeep],
            stops: <double>[0, 0.55, 1],
          ),
        ),
      ),
    );
  }
}

/// 손으로 그은 듯 살짝 흔들리는 밑줄.

class PencilRule extends StatelessWidget {
  const PencilRule({
    this.color,
    this.thickness = 2.4,
    this.height = 10,
    super.key,
  });

  final Color? color;
  final double thickness;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _PencilRulePainter(
          color: color ?? AppPalette.line,
          thickness: thickness,
        ),
      ),
    );
  }
}

class _PencilRulePainter extends CustomPainter {
  const _PencilRulePainter({required this.color, required this.thickness});

  final Color color;
  final double thickness;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..moveTo(0, size.height / 2);
    // 사인파를 아주 얕게 겹쳐 자로 대지 않고 그은 선처럼 보이게 합니다.
    for (var x = 0.0; x <= size.width; x += 6) {
      final wobble = math.sin(x / 26) * 1.1 + math.sin(x / 7) * 0.35;
      path.lineTo(x, (size.height / 2) + wobble);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = thickness
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _PencilRulePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.thickness != thickness;
}

/// 정답 연출에 쓰는 네 갈래 반짝임.
class SparkleBurst extends StatelessWidget {
  const SparkleBurst({
    required this.progress,
    this.color = AppPalette.gold,
    super.key,
  });

  /// 0에서 1로 진행하는 애니메이션 값.
  final double progress;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _SparklePainter(progress: progress, color: color));
  }
}

class _SparklePainter extends CustomPainter {
  const _SparklePainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;

    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.shortestSide * (0.28 + (progress * 0.34));
    final fade = (1 - progress).clamp(0.0, 1.0);
    final paint = Paint()
      ..color = color.withValues(alpha: fade * 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i < 8; i++) {
      final angle = (math.pi / 4) * i;
      final inner = center + Offset(math.cos(angle), math.sin(angle)) * (radius * 0.62);
      final outer = center + Offset(math.cos(angle), math.sin(angle)) * radius;
      canvas.drawLine(inner, outer, paint);
    }

    canvas.drawCircle(
      center,
      radius * 1.05,
      Paint()
        ..color = color.withValues(alpha: fade * 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
  }

  @override
  bool shouldRepaint(covariant _SparklePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}
