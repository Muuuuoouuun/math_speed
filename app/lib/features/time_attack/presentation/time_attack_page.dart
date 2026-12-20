import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/paper_backdrop.dart';
import '../../../core/widgets/paper_card.dart';
import '../../ink/application/digital_ink_service.dart';
import '../../ink/domain/ink_models.dart';
import '../../../core/widgets/pencil_doodles.dart';
import '../../game/presentation/widgets/game_pieces.dart';
import '../../game/presentation/widgets/timer_gauge.dart';
import '../../ink/presentation/ink_canvas.dart';
import '../application/time_attack_session_controller.dart';
import '../data/leaderboard_repository.dart';
import '../data/time_attack_session_repository.dart';
import '../domain/game_mode.dart';
import '../domain/time_attack_ink_metrics.dart';
import 'leaderboard_panel.dart';
import 'ranked_status_panel.dart';

/// Four time-attack modes retain their own versioned engine and ranked records.
class TimeAttackPage extends StatefulWidget {
  const TimeAttackPage({
    this.controller,
    this.online = true,
    this.schoolId,
    this.regionCode,
    this.digitalInkService,
    this.leaderboardRepository,
    this.showLeaderboard = true,
    super.key,
  });

  final TimeAttackSessionController? controller;
  final bool online;
  final String? schoolId;
  final String? regionCode;
  final DigitalInkService? digitalInkService;
  final TimeAttackLeaderboardRepository? leaderboardRepository;
  final bool showLeaderboard;

  @override
  State<TimeAttackPage> createState() => _TimeAttackPageState();
}

class _TimeAttackPageState extends State<TimeAttackPage> {
  late final TimeAttackSessionController _controller;
  final _manualInput = TextEditingController();
  GameMode _selectedMode = GameMode.simpleCalculation;
  DigitalInkService? _digitalInkService;
  TimeAttackLeaderboardRepository? _leaderboardRepository;
  Timer? _recognitionDebounce;
  int _recognitionToken = 0;
  int _lastClearRevision = 0;
  String? _inkMessage;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ??
        TimeAttackSessionController(
          rankedGateway: widget.online ? TimeAttackSessionRepository() : null,
        );
    _selectedMode = _controller.gameMode;
    _lastClearRevision = _controller.clearRevision;
    _digitalInkService = widget.digitalInkService;
    _controller.addListener(_onControllerChanged);
  }

  void _onControllerChanged() {
    if (_lastClearRevision != _controller.clearRevision) {
      _lastClearRevision = _controller.clearRevision;
      _recognitionToken++;
      _recognitionDebounce?.cancel();
      _manualInput.clear();
    }
    if (mounted) setState(() {});
  }

  void _start() {
    _inkMessage = null;
    if (widget.online && _controller.canPlayRanked) {
      unawaited(_controller.startRankedRound(mode: _selectedMode));
    } else {
      _controller.startRound(mode: _selectedMode);
    }
  }

  void _handleInkChanged(List<InkStrokeData> strokes, Size canvasSize) {
    _controller.updateInkMetrics(TimeAttackInkMetrics.fromStrokes(strokes));
    _recognitionDebounce?.cancel();
    final token = ++_recognitionToken;
    final revision = _controller.clearRevision;
    if (strokes.isEmpty) {
      _controller.updateRecognitionPreview('');
      return;
    }
    _recognitionDebounce = Timer(const Duration(milliseconds: 120), () async {
      try {
        final service = _digitalInkService ??= DigitalInkService();
        await service.ensureModelDownloaded();
        final preview = await service.recognize(
          strokes,
          writingAreaWidth: canvasSize.width,
          writingAreaHeight: canvasSize.height,
        );
        if (!mounted ||
            token != _recognitionToken ||
            revision != _controller.clearRevision ||
            !_controller.isRunning) {
          return;
        }
        _controller.updateRecognitionPreview(preview?.text ?? '');
        setState(() => _inkMessage = null);
      } catch (_) {
        if (!mounted || token != _recognitionToken) return;
        setState(() => _inkMessage = '손글씨 인식을 준비하지 못했어요. 아래에 답을 직접 입력해 주세요.');
      }
    });
  }

  void _submit() {
    if (_controller.submitCurrentProblem()) {
      unawaited(HapticFeedback.selectionClick());
    }
  }

  @override
  void dispose() {
    _recognitionToken++;
    _recognitionDebounce?.cancel();
    _controller.removeListener(_onControllerChanged);
    if (widget.controller == null) _controller.dispose();
    _manualInput.dispose();
    if (widget.digitalInkService == null) {
      unawaited(_digitalInkService?.dispose());
    }
    super.dispose();
  }

  Color get _accent => AppPalette.crayons[_selectedMode.index % AppPalette.crayons.length];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final busy = _controller.isRunning ||
        _controller.rankedStatus == RankedRoundStatus.preparing ||
        _controller.rankedStatus == RankedRoundStatus.submitting;
    final result = _controller.rankedResult;
    final showLeaderboard =
        widget.online && widget.showLeaderboard && result != null;
    if (showLeaderboard) {
      _leaderboardRepository ??=
          widget.leaderboardRepository ?? TimeAttackLeaderboardRepository();
    }
    return Scaffold(
      backgroundColor: AppPalette.paper,
      extendBodyBehindAppBar: true,
      appBar: AppBar(title: const Text('시간제 랭크전')),
      body: PaperBackdrop(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.gutter,
              AppSpacing.xs,
              AppSpacing.gutter,
              AppSpacing.xxl,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints:
                    const BoxConstraints(maxWidth: AppSpacing.maxContentWidth),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!_controller.isRunning) ...[
                      _Intro(online: widget.online),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    if (!busy) ..._buildModePicker(),
                    if (_controller.isRunning) ..._buildPlaying(theme),
                    RankedStatusPanel(
                      status: _controller.rankedStatus,
                      result: result,
                      error: _controller.rankedError,
                      canRetrySubmission: _controller.isGameOver &&
                          _controller.rankedSession != null,
                      onRetrySubmission: () =>
                          unawaited(_controller.retryRankedSubmission()),
                      onRestart: _start,
                    ),
                    if (_controller.isGameOver && !_controller.isRanked)
                      _PracticeResult(
                        correct: _controller.correctCount,
                        brainScore: _controller.scoreBreakdown.brainScore,
                        comboMax: _controller.scoreBreakdown.comboMax,
                        accent: _accent,
                      ),
                    if (showLeaderboard) ...[
                      const SizedBox(height: 20),
                      LeaderboardPanel(
                        repository: _leaderboardRepository!,
                        refreshToken: result.attemptId.hashCode,
                        highlightSchoolId: widget.schoolId,
                        highlightRegionCode: widget.regionCode,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildModePicker() {
    // 작은 폰에서도 모드 선택과 시작 버튼이 스크롤 없이 함께 보이도록
    // 2×2 작은 타일로 둡니다.
    const configs = GameModeConfig.all;
    Widget tile(GameModeConfig config) => Expanded(
          child: _ModeTile(
            config: config,
            accent: AppPalette.crayons[config.mode.index % AppPalette.crayons.length],
            selected: config.mode == _selectedMode,
            onTap: () {
              unawaited(HapticFeedback.selectionClick());
              setState(() => _selectedMode = config.mode);
            },
          ),
        );
    return [
      for (var row = 0; row < configs.length; row += 2) ...[
        if (row > 0) const SizedBox(height: AppSpacing.xs),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              tile(configs[row]),
              const SizedBox(width: AppSpacing.xs),
              if (row + 1 < configs.length) tile(configs[row + 1]) else const Spacer(),
            ],
          ),
        ),
      ],
      const SizedBox(height: AppSpacing.md),
      FilledButton.icon(
        key: const Key('time-attack-start'),
        onPressed: _start,
        icon: const Icon(Icons.timer_outlined),
        label: Text(widget.online ? '시간제 랭크 시작' : '시간제 연습 시작'),
      ),
      const SizedBox(height: AppSpacing.lg),
    ];
  }

  List<Widget> _buildPlaying(ThemeData theme) {
    final accent = _accent;
    final config = _controller.gameModeConfig;
    final ratio = (_controller.timeLeftMs / config.maxTimeMs).clamp(0.0, 1.0).toDouble();
    final correct = _controller.lastAttemptCorrect;
    final preview = _controller.recognizedText.isNotEmpty
        ? _controller.recognizedText
        : _controller.manualFallback;

    return [
      Row(
        children: [
          Expanded(
            child: Row(
              children: [
                PaperChip(label: config.label, color: accent, filled: true),
                if (_controller.currentCombo >= 2) ...[
                  const SizedBox(width: AppSpacing.xxs),
                  Flexible(
                    child: ComboChip(
                      combo: _controller.currentCombo,
                      fireLevel: 0,
                      multiplier: 1,
                    ),
                  ),
                ],
              ],
            ),
          ),
          PaperChip(
            label: _controller.isRanked ? '랭크' : '연습',
            color: _controller.isRanked ? AppPalette.gold : AppPalette.muted,
            filled: _controller.isRanked,
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.md),
      Center(
        child: TimerGauge(
          ratio: ratio,
          timeText: _controller.formatTimeLeft(),
          color: urgencyColor(ratio),
          size: 136,
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      PaperCard(
        accent: accent,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.lg,
        ),
        child: Column(
          children: [
            SectionLabel(text: '${_controller.attemptCount + 1}번째 문제', color: accent),
            const SizedBox(height: AppSpacing.sm),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${_controller.currentProblem?.prompt ?? ''} = ?',
                style: theme.textTheme.displayLarge?.copyWith(fontSize: 54),
              ),
            ),
          ],
        ),
      ),
      if (correct != null) ...[
        const SizedBox(height: AppSpacing.sm),
        FeedbackStamp(
          key: ValueKey<int>(_controller.attemptCount),
          tone: correct ? FeedbackTone.success : FeedbackTone.retry,
          title: correct ? '정답!' : '아쉬워요',
          body: correct
              ? '+${(_controller.lastBonusAwardedMs / 1000).toStringAsFixed(1)}초를 돌려받았어요'
              : '정답은 ${_controller.lastExpectedAnswer == null ? '-' : wasAnswer(_controller.lastExpectedAnswer!)}',
          trailing: correct ? '${_controller.correctCount}개' : _controller.lastSubmittedAnswer,
        ),
      ],
      const SizedBox(height: AppSpacing.md),
      PaperCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                SectionLabel(text: '연습장', color: accent),
                const Spacer(),
                TextButton.icon(
                  onPressed: _controller.clearInk,
                  icon: const Icon(Icons.cleaning_services_rounded, size: 16),
                  label: const Text('지우기'),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            SizedBox(
              height: 200,
              child: InkCanvas(
                clearRevision: _controller.clearRevision,
                onInkChanged: _handleInkChanged,
                accent: accent,
              ),
            ),
            if (_inkMessage != null)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Text(_inkMessage!, style: theme.textTheme.bodyMedium),
              ),
            const SizedBox(height: AppSpacing.sm),
            AnswerPreview(value: preview, accent: accent),
            const SizedBox(height: AppSpacing.xs),
            TextField(
              key: const Key('time-attack-answer'),
              controller: _manualInput,
              keyboardType: const TextInputType.numberWithOptions(signed: true),
              textAlign: TextAlign.center,
              decoration: const InputDecoration(hintText: '답 직접 입력'),
              onChanged: (value) {
                _recognitionToken++;
                _controller.updateRecognitionPreview('');
                _controller.updateManualFallback(value);
              },
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      FilledButton(
        key: const Key('time-attack-submit'),
        onPressed: _controller.pendingAnswer.isEmpty ? null : _submit,
        style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.white),
        child: const Text('정답 확인'),
      ),
      const SizedBox(height: AppSpacing.md),
      IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: StatTile(label: '맞힌 문제', value: '${_controller.correctCount}')),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: StatTile(
                label: '연속',
                value: '${_controller.currentCombo}',
                accent: AppPalette.gold,
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: StatTile(
                label: '회복한 시간',
                value: '+${(_controller.totalBonusMs / 1000).toStringAsFixed(1)}초',
                accent: AppPalette.mint,
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.lg),
    ];
  }
}

/// 시작 화면 머리말. 팡이와 한 줄 설명.
class _Intro extends StatelessWidget {
  const _Intro({required this.online});

  final bool online;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PaperCard(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Row(
        children: [
          const BuddyMascot(size: 58, mood: MascotMood.cheer),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('정답을 맞히면 시간이 늘어나요', style: theme.textTheme.titleLarge),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  online
                      ? '네 가지 모드에 도전해 보세요. 한 판은 최대 400문제 또는 9분이에요.'
                      : '오프라인 연습 중이에요. 기록은 랭킹에 저장되지 않아요.',
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 오프라인 연습이 끝났을 때의 결과 카드.
class _PracticeResult extends StatelessWidget {
  const _PracticeResult({
    required this.correct,
    required this.brainScore,
    required this.comboMax,
    required this.accent,
  });

  final int correct;
  final int brainScore;
  final int comboMax;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PaperCard(
      accent: accent,
      tapeLabel: '연습 완료!',
      child: Column(
        children: [
          BuddyMascot(size: 72, mood: correct > 0 ? MascotMood.cheer : MascotMood.sleepy),
          const SizedBox(height: AppSpacing.sm),
          Text('브레인 점수', style: theme.textTheme.labelLarge),
          Text(formatThousands(brainScore), style: theme.textTheme.headlineMedium),
          const SizedBox(height: AppSpacing.sm),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: StatTile(label: '맞힌 문제', value: '$correct')),
                const SizedBox(width: AppSpacing.xs),
                Expanded(child: StatTile(label: '최고 연속', value: '$comboMax', accent: AppPalette.gold)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 시간제 모드 고르기 타일. 고르면 숫자 방울이 채워집니다.
class _ModeTile extends StatelessWidget {
  const _ModeTile({
    required this.config,
    required this.accent,
    required this.selected,
    required this.onTap,
  });

  final GameModeConfig config;
  final Color accent;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final symbol = const <String>['+', '×', '2', '3'][config.mode.index];
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? accent.withValues(alpha: 0.14) : AppPalette.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          side: BorderSide(color: selected ? accent : AppPalette.line, width: selected ? 2 : 1.3),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xs),
            child: Row(
              children: [
                NumberBubble(
                  label: symbol,
                  size: 34,
                  color: selected ? accent : accent.withValues(alpha: 0.45),
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(config.label, style: theme.textTheme.titleLarge?.copyWith(fontSize: 17)),
                      ),
                      Text(
                        '${(config.initialTimeMs / 1000).round()}초 · +${(config.bonusTimeMs / 1000).toStringAsFixed(1)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
