import 'package:flutter/material.dart';

import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/pencil_doodles.dart';
import 'game_pieces.dart';
import 'stage_kit.dart';

/// 난이도 한 칸에 필요한 값.
///
/// 연습(`features/game`)과 시간제(`features/time_attack`)가 각자 모드 설정을
/// 갖고 있어서, 설정 객체 대신 화면에 필요한 값만 받습니다.
class ModeOption {
  const ModeOption({required this.label, required this.detail});

  final String label;
  final String detail;
}

/// 시작 무대. 캐릭터, 난이도 버블 네 개, 시작 버튼만 있습니다.
class StartStage extends StatelessWidget {
  const StartStage({
    required this.title,
    required this.options,
    required this.selectedIndex,
    required this.onSelected,
    required this.goal,
    required this.onStart,
    this.waiting = false,
    this.penFailed = false,
    this.startKey,
    this.mood = MascotMood.happy,
    super.key,
  });

  final String title;

  /// 단순계산, 사칙연산, 두자리수, 세자리수 순서.
  final List<ModeOption> options;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// 금색 알약에 넣을 한 마디(최고 기록, 첫 기록 만들기 등).
  final String goal;
  final VoidCallback onStart;

  /// 시작을 눌렀지만 손글씨 인식기를 아직 기다리는 중인지. 켜지면 버튼이 잠깁니다.
  final bool waiting;

  /// 인식기를 받지 못했는지. 난이도 설명 자리에 이유를 적고 버튼이 다시 시도로 바뀝니다.
  final bool penFailed;
  final Key? startKey;
  final MascotMood mood;

  @override
  Widget build(BuildContext context) {
    final failed = penFailed && !waiting;
    return StagePanel(
      mood: StageMood.rays,
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  StageRibbon(text: title),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                    child: BuddyMascot(
                      size: (constraints.maxHeight - 385).clamp(72.0, 260.0),
                      mood: mood,
                      shadow: false,
                    ),
                  ),
                  Column(
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          for (var i = 0; i < options.length; i++) Expanded(child: _buildMode(i)),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        failed ? '손글씨 파일을 못 받았어요.\n인터넷을 확인해 주세요.' : options[selectedIndex].detail,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: failed ? StageColors.goldLine : const Color(0xE6FFFFFF),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      GoldPill(text: goal),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.md),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 360),
                      child: BigButton(
                        tapKey: startKey,
                        label: waiting ? '손글씨 준비 중' : (failed ? '다시 시도하기' : '시작하기'),
                        icon: waiting
                            ? Icons.hourglass_top_rounded
                            : (failed ? Icons.replay_rounded : Icons.play_arrow_rounded),
                        height: 66,
                        onTap: waiting ? null : onStart,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMode(int index) {
    const symbols = <String>['+', '×', '2', '3'];
    final selected = index == selectedIndex;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onSelected(index),
        child: AnimatedOpacity(
          duration: AppDuration.quick,
          opacity: selected ? 1 : 0.82,
          child: Column(
            children: <Widget>[
              AnimatedScale(
                duration: AppDuration.base,
                curve: Curves.easeOutBack,
                scale: selected ? 1 : 0.8,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    // 고른 난이도에는 숫자 팡팡의 정답 버블처럼 금색 고리를 두릅니다.
                    boxShadow: selected
                        ? const <BoxShadow>[
                            BoxShadow(color: Color(0xAAFFD23F), blurRadius: 18, spreadRadius: 5),
                            BoxShadow(color: Color(0xFFFFD23F), spreadRadius: 4),
                          ]
                        : null,
                  ),
                  child: NumberBubble(
                    label: symbols[index % symbols.length],
                    size: 58,
                    color: AppPalette.crayons[index % AppPalette.crayons.length],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(options[index].label, style: displayStyle(17)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 3-2-1. 숫자 아래에 "쓰면 바로 다음" 예시 하나만 보여 줍니다.
class CountdownStage extends StatelessWidget {
  const CountdownStage({
    required this.value,
    required this.title,
    required this.goal,
    super.key,
  });

  final int value;
  final String title;
  final String goal;

  @override
  Widget build(BuildContext context) {
    return StagePanel(
      mood: StageMood.rays,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
          child: Column(
            children: <Widget>[
              StageRibbon(text: title),
              const SizedBox(height: AppSpacing.lg),
              GoldPill(text: goal),
              const SizedBox(height: AppSpacing.lg),
              TweenAnimationBuilder<double>(
                key: ValueKey<int>(value),
                tween: Tween<double>(begin: 0.7, end: 1),
                duration: AppDuration.base,
                curve: Curves.easeOutBack,
                builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
                child: Container(
                  width: 148,
                  height: 148,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFF5636C4),
                    boxShadow: <BoxShadow>[BoxShadow(color: Color(0xFF2A1A6A), offset: Offset(0, 7))],
                  ),
                  child: CustomPaint(
                    painter: RingPainter(
                      ratio: (4 - value) / 3,
                      color: StageColors.goldLine,
                      track: Colors.white.withValues(alpha: 0.2),
                      width: 11,
                    ),
                    child: Center(
                      child: Text(
                        '$value',
                        key: const Key('countdown-number'),
                        style: displayStyle(
                          84,
                          shadows: const <Shadow>[Shadow(color: Color(0xFF2A1A6A), offset: Offset(0, 4))],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: const <BoxShadow>[BoxShadow(color: Color(0xFF9F8CF0), offset: Offset(0, 5))],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text('3 + 5 = ', style: displayStyle(26, color: AppPalette.ink)),
                    const AnswerSlot(text: '8', correct: true, size: 38),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text('답을 쓰면 바로 다음 문제!', style: displayStyle(17)),
            ],
          ),
        ),
      ),
    );
  }
}
