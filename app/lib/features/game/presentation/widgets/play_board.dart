import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/pencil_doodles.dart';
import '../../../ink/domain/ink_models.dart';
import '../../../ink/presentation/ink_canvas.dart';
import 'stage_kit.dart';

/// 직전 채점 결과.
class PlayFeedback {
  const PlayFeedback.correct({required this.id, this.gain = '정답!'})
      : correct = true,
        passed = false,
        expected = null;

  const PlayFeedback.missed({required this.id, required this.expected, this.passed = false})
      : correct = false,
        gain = '';

  /// 몇 번째로 푼 문제인지. 이 값이 바뀌면 새 결과입니다.
  final int id;
  final bool correct;
  final bool passed;

  /// 맞혔을 때 튀어 오르는 말("+1.7초").
  final String gain;

  /// 틀렸거나 넘긴 문제의 정답.
  final int? expected;
}

/// 문제를 푸는 화면의 공통 틀. 연습·랭크전·시간제가 함께 씁니다.
///
/// 숫자 팡팡의 틀(시계·점수판 → 무대 → 식 카드)을 그대로 쓰고, 보기 버블이 있던
/// 자리를 손글씨 자리로 씁니다. 스크롤 없이 한 화면에 들어옵니다.
class PlayBoard extends StatefulWidget {
  const PlayBoard({
    required this.dial,
    required this.plaque,
    required this.onClose,
    required this.prompt,
    required this.answer,
    required this.feedback,
    required this.clearRevision,
    required this.undoRevision,
    required this.hasInk,
    required this.onInkChanged,
    required this.onUndo,
    required this.onClear,
    required this.typing,
    required this.onToggleTyping,
    required this.textController,
    required this.onTextChanged,
    required this.submitLabel,
    required this.onSubmit,
    this.matched = false,
    this.combo = 0,
    this.fireMultiplier,
    this.notice,
    this.passCaption,
    this.onPass,
    this.keyboardType = TextInputType.number,
    this.fieldKey,
    this.submitKey,
    super.key,
  });

  final TimeDial dial;
  final ScorePlaque plaque;
  final VoidCallback onClose;

  final String prompt;

  /// 손글씨에서 읽었거나 직접 입력한 답. 없으면 빈 문자열.
  final String answer;

  /// 지금 쓴 답이 정답인지. 답 칸이 초록으로 바뀝니다.
  final bool matched;
  final PlayFeedback? feedback;
  final int combo;

  /// 불꽃 규칙이 있는 모드에서만 넘깁니다. 넘기면 왼쪽에 불꽃 레일이 섭니다.
  final double? fireMultiplier;

  /// 무대 아래쪽에 한 줄로 띄우는 안내(인식 실패, 마감 임박).
  final String? notice;

  final int clearRevision;
  final int undoRevision;
  final bool hasInk;
  final void Function(List<InkStrokeData> strokes, Size canvasSize) onInkChanged;
  final VoidCallback onUndo;
  final VoidCallback onClear;

  /// 켜면 손글씨 대신 키보드 입력 칸을 보여 줍니다.
  final bool typing;
  final VoidCallback onToggleTyping;
  final TextEditingController textController;
  final ValueChanged<String> onTextChanged;
  final TextInputType keyboardType;

  final String submitLabel;
  final VoidCallback onSubmit;
  final String? passCaption;
  final VoidCallback? onPass;
  final Key? fieldKey;
  final Key? submitKey;

  @override
  State<PlayBoard> createState() => _PlayBoardState();
}

class _PlayBoardState extends State<PlayBoard> {
  static const double _cardTop = 16;
  static const double _cardHeight = 96;

  /// 방금 끝난 문제의 식. 화면에는 이미 다음 문제가 떠 있어서, "13 - 3 = 10"처럼
  /// 어느 문제의 정답인지 함께 적어 줘야 헷갈리지 않습니다.
  String _judgedPrompt = '';

  @override
  void didUpdateWidget(covariant PlayBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.feedback?.id != widget.feedback?.id) _judgedPrompt = oldWidget.prompt;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // 키보드가 올라오거나 가로로 눕혀서 높이가 모자랄 때만 스크롤됩니다.
        // 틀을 바꿔 끼우면 입력 칸이 포커스를 잃으므로 구조는 늘 같게 둡니다.
        final height = math.max(constraints.maxHeight, widget.typing ? 340.0 : 420.0);
        return SingleChildScrollView(
          child: SizedBox(
            height: height,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Column(
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      KeyButton(
                        icon: Icons.arrow_back_rounded,
                        tooltip: '그만두기',
                        width: 44,
                        height: 44,
                        onTap: widget.onClose,
                      ),
                      const SizedBox(width: 10),
                      widget.dial,
                      const SizedBox(width: 10),
                      Expanded(child: widget.plaque),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: StagePanel(
                      onFire: (widget.fireMultiplier ?? 1) > 1,
                      child: _buildStage(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      KeyButton(
                        icon: widget.typing ? Icons.draw_rounded : Icons.keyboard_rounded,
                        tooltip: widget.typing ? '손글씨로 쓰기' : '키보드로 입력',
                        width: 52,
                        height: 52,
                        onTap: widget.onToggleTyping,
                      ),
                      if (widget.onPass != null) ...<Widget>[
                        const SizedBox(width: 10),
                        KeyButton(
                          icon: Icons.skip_next_rounded,
                          label: widget.passCaption,
                          tooltip: '넘기기',
                          width: 52,
                          height: 52,
                          onTap: widget.onPass!,
                        ),
                      ],
                      const SizedBox(width: 12),
                      Expanded(
                        child: BigButton(
                          tapKey: widget.submitKey,
                          label: widget.submitLabel,
                          height: 52,
                          onTap: widget.answer.isEmpty ? null : widget.onSubmit,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildStage() {
    const inkTop = _cardTop + _cardHeight + 8;
    final feedback = widget.feedback;
    final notice = widget.notice;
    final multiplier = widget.fireMultiplier;

    return LayoutBuilder(
      builder: (context, constraints) {
        final open = constraints.maxHeight - inkTop;
        return Stack(
          children: <Widget>[
            // 로켓 친구. 쓰기 시작하면 글씨가 잘 보이게 뒤로 물러납니다.
            if (!widget.typing || open > 260)
              Positioned(
                top: inkTop + open * (widget.typing ? 0.42 : 0.16),
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    duration: AppDuration.quick,
                    opacity: widget.hasInk ? 0.12 : 1,
                    child: Center(
                      child: BuddyMascot(
                        size: math.min(open * 0.44, 190),
                        mood: MascotMood.cheer,
                        shadow: false,
                      ),
                    ),
                  ),
                ),
              ),
            if (widget.typing)
              Positioned(
                top: inkTop + 22,
                left: 56,
                right: 56,
                child: TextField(
                  key: widget.fieldKey,
                  controller: widget.textController,
                  autofocus: true,
                  keyboardType: widget.keyboardType,
                  textAlign: TextAlign.center,
                  style: displayStyle(26, color: AppPalette.ink),
                  decoration: InputDecoration(
                    hintText: '답 입력',
                    hintStyle: displayStyle(22, color: AppPalette.faint),
                  ),
                  onChanged: widget.onTextChanged,
                  // 답을 내도 키보드가 내려가지 않게, 기본 완료 동작을 막습니다.
                  onEditingComplete: widget.onSubmit,
                ),
              )
            else
              Positioned.fill(
                top: inkTop,
                child: InkCanvas(
                  clearRevision: widget.clearRevision,
                  undoRevision: widget.undoRevision,
                  onInkChanged: widget.onInkChanged,
                  // 첫 문제에서만 어디에 쓰는지 알려 줍니다.
                  hint: feedback == null ? '여기에 답을 써요' : '',
                ),
              ),
            if (multiplier != null && (!widget.typing || open > 260))
              Positioned(
                left: 6,
                bottom: 10,
                width: 44,
                height: math.min(open - 26, 330),
                child: IgnorePointer(child: FireRail(combo: widget.combo, multiplier: multiplier)),
              ),
            Positioned(
              top: _cardTop,
              left: 16,
              right: 16,
              height: _cardHeight,
              child: _QuestionCard(
                prompt: widget.prompt,
                answer: widget.answer,
                matched: widget.matched,
              ),
            ),
            if (feedback != null)
              Positioned(
                top: _cardTop + _cardHeight - 10,
                left: 24,
                right: 24,
                child: IgnorePointer(
                  child: Center(
                    child: _ResultTag(
                      key: ValueKey<int>(feedback.id),
                      feedback: feedback,
                      prompt: _judgedPrompt,
                      combo: widget.combo,
                    ),
                  ),
                ),
              ),
            if (widget.hasInk && !widget.typing)
              Positioned(
                right: 10,
                bottom: 10,
                child: Row(
                  children: <Widget>[
                    _InkTool(icon: Icons.undo_rounded, tooltip: '되돌리기', onTap: widget.onUndo),
                    const SizedBox(width: AppSpacing.xs),
                    _InkTool(icon: Icons.delete_outline_rounded, tooltip: '지우기', onTap: widget.onClear),
                  ],
                ),
              ),
            if (notice != null)
              Positioned(
                left: 56,
                right: 16,
                bottom: 14,
                child: IgnorePointer(
                  child: Text(
                    notice,
                    textAlign: TextAlign.center,
                    style: displayStyle(15, color: const Color(0xFFFFE9A8)),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _QuestionCard extends StatelessWidget {
  const _QuestionCard({required this.prompt, required this.answer, required this.matched});

  final String prompt;
  final String answer;
  final bool matched;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Colors.white, Color(0xFFEFE9FF)],
        ),
        borderRadius: BorderRadius.circular(AppRadius.md),
        boxShadow: const <BoxShadow>[
          BoxShadow(color: Color(0x66000000), blurRadius: 22, offset: Offset(0, 12)),
          BoxShadow(color: Color(0xFF9F8CF0), offset: Offset(0, 6)),
        ],
      ),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            children: <Widget>[
              AnimatedSwitcher(
                duration: AppDuration.quick,
                child: Text(
                  prompt,
                  key: ValueKey<String>(prompt),
                  style: displayStyle(50, color: AppPalette.ink),
                ),
              ),
              Text(' = ', style: displayStyle(50, color: AppPalette.ink)),
              AnswerSlot(text: answer, correct: matched),
            ],
          ),
        ),
      ),
    );
  }
}

/// 카드 아래 모서리에 붙는 채점 딱지.
///
/// 정답은 금색으로 튀어 올랐다 사라지고, 틀린 문제의 정답은 다음 답을 낼 때까지
/// 남아 있습니다.
class _ResultTag extends StatelessWidget {
  const _ResultTag({
    required this.feedback,
    required this.prompt,
    required this.combo,
    super.key,
  });

  final PlayFeedback feedback;
  final String prompt;
  final int combo;

  @override
  Widget build(BuildContext context) {
    final correct = feedback.correct;
    final passed = feedback.passed;
    final edge = correct
        ? const Color(0xFFC8790F)
        : (passed ? const Color(0xFF5A4B86) : const Color(0xFF8A1F14));
    final face = correct
        ? const <Color>[Color(0xFFFFCF4A), Color(0xFFFF9A1F)]
        : (passed
            ? const <Color>[Color(0xFFA596D2), Color(0xFF8473B6)]
            : const <Color>[Color(0xFFFF6A5A), Color(0xFFD93A2A)]);
    final text = correct
        ? '${feedback.gain}${combo >= 2 ? ' $combo연속' : ''}'
        : '${passed ? '넘김' : '아깝다!'} $prompt = ${feedback.expected ?? '-'}';

    return Semantics(
      liveRegion: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: 1),
        duration: const Duration(milliseconds: 1100),
        builder: (context, t, child) {
          final pop = Curves.easeOutBack.transform((t / 0.25).clamp(0.0, 1.0));
          final fade = correct && t > 0.75 ? 1 - ((t - 0.75) / 0.25) : 1.0;
          return Opacity(
            opacity: fade,
            child: Transform.rotate(
              angle: correct ? 0 : -0.03,
              child: Transform.scale(scale: 0.6 + pop * 0.4, child: child),
            ),
          );
        },
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: face,
              ),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: <BoxShadow>[BoxShadow(color: edge, offset: const Offset(0, 4))],
            ),
            child: Text(
              text,
              style: displayStyle(21, shadows: <Shadow>[Shadow(color: edge, offset: const Offset(0, 1.5))]),
            ),
          ),
        ),
      ),
    );
  }
}

class _InkTool extends StatelessWidget {
  const _InkTool({required this.icon, required this.tooltip, required this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onTap,
      tooltip: tooltip,
      color: Colors.white,
      iconSize: 22,
      style: IconButton.styleFrom(
        backgroundColor: Colors.white.withValues(alpha: 0.16),
        fixedSize: const Size(44, 44),
      ),
      icon: Icon(icon),
    );
  }
}
