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
import '../../game/presentation/widgets/play_board.dart';
import '../../game/presentation/widgets/stage_kit.dart';
import '../../game/presentation/widgets/start_stage.dart';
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
  int _undoRevision = 0;
  bool _typing = false;

  /// 결과 화면에서 "난이도 고르기"를 누르면 시작 무대로 돌아갑니다.
  bool _picking = true;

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
    _picking = false;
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
        if (!_typing) _toggleTyping();
        setState(() => _inkMessage = '손글씨 인식을 준비하지 못했어요');
      }
    });
  }

  void _toggleTyping() {
    setState(() {
      _typing = !_typing;
      _inkMessage = null;
    });
    _recognitionToken++;
    _recognitionDebounce?.cancel();
    _manualInput.clear();
    _controller
      ..updateManualFallback('')
      ..clearInk();
  }

  void _submit() {
    if (_controller.submitCurrentProblem()) {
      setState(() => _inkMessage = null);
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
    final busy = _controller.rankedStatus == RankedRoundStatus.preparing ||
        _controller.rankedStatus == RankedRoundStatus.submitting;
    final result = _controller.rankedResult;
    final showLeaderboard =
        widget.online && widget.showLeaderboard && result != null;
    if (showLeaderboard) {
      _leaderboardRepository ??=
          widget.leaderboardRepository ?? TimeAttackLeaderboardRepository();
    }
    if (_controller.isRunning || (_picking && !busy)) {
      return Scaffold(
        backgroundColor: AppPalette.paper,
        body: PaperBackdrop(
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: AppSpacing.maxContentWidth),
                child: _controller.isRunning ? _buildPlaying() : _buildStart(),
              ),
            ),
          ),
        ),
      );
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
                    if (!busy) ...[
                      const SizedBox(height: AppSpacing.lg),
                      if (_controller.isGameOver && _controller.rankedStatus != RankedRoundStatus.failed)
                        BigButton(label: '한 판 더!', icon: Icons.replay_rounded, onTap: _start),
                      const SizedBox(height: AppSpacing.xs),
                      KeyButton(
                        label: '난이도 고르기',
                        width: double.infinity,
                        onTap: () => setState(() => _picking = true),
                      ),
                    ],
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

  Widget _buildStart() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 17),
      child: Column(
        children: [
          Row(
            children: [
              KeyButton(
                icon: Icons.arrow_back_rounded,
                tooltip: '돌아가기',
                width: 44,
                height: 44,
                onTap: () => Navigator.of(context).maybePop(),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  widget.online ? '맞히면 시간이 늘어나요. 한 판은 최대 9분!' : '오프라인 연습이라 랭킹에는 저장되지 않아요.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Expanded(
            child: StartStage(
              title: '시간제 랭크전',
              mood: MascotMood.cheer,
              options: [
                for (final config in GameModeConfig.all)
                  ModeOption(
                    label: config.label,
                    detail: '${config.description} · ${(config.initialTimeMs / 1000).round()}초',
                  ),
              ],
              selectedIndex: _selectedMode.index,
              onSelected: (index) {
                unawaited(HapticFeedback.selectionClick());
                setState(() => _selectedMode = GameModeConfig.all[index].mode);
              },
              goal: widget.online ? '학교·지역 랭킹 도전' : '연습 한 판',
              startKey: const Key('time-attack-start'),
              onStart: _start,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlaying() {
    final ratio =
        (_controller.timeLeftMs / _controller.gameModeConfig.maxTimeMs).clamp(0.0, 1.0).toDouble();

    return PlayBoard(
      dial: TimeDial(
        ratio: ratio,
        text: _controller.formatTimeLeft(),
        color: urgencyColor(ratio),
      ),
      plaque: ScorePlaque(
        value: formatThousands(_controller.scoreBreakdown.brainScore),
        caption: '${_controller.correctCount}개 맞힘',
        ratio: _controller.scoreBreakdown.accuracyRate,
      ),
      onClose: () => Navigator.of(context).maybePop(),
      prompt: _controller.currentProblem?.prompt ?? '',
      answer: _controller.recognizedText.isNotEmpty
          ? _controller.recognizedText
          : _controller.manualFallback,
      feedback: _buildFeedback(),
      notice: _inkMessage,
      combo: _controller.currentCombo,
      clearRevision: _controller.clearRevision,
      undoRevision: _undoRevision,
      hasInk: _controller.currentInkMetrics.strokeCount > 0,
      onInkChanged: _handleInkChanged,
      onUndo: () => setState(() => _undoRevision++),
      onClear: _controller.clearInk,
      typing: _typing,
      onToggleTyping: _toggleTyping,
      textController: _manualInput,
      keyboardType: const TextInputType.numberWithOptions(signed: true),
      onTextChanged: (value) {
        _recognitionToken++;
        _controller.updateRecognitionPreview('');
        _controller.updateManualFallback(value);
      },
      fieldKey: const Key('time-attack-answer'),
      submitKey: const Key('time-attack-submit'),
      submitLabel: '정답 확인',
      onSubmit: _submit,
    );
  }

  PlayFeedback? _buildFeedback() {
    final correct = _controller.lastAttemptCorrect;
    if (correct == null) return null;
    return correct
        ? PlayFeedback.correct(
            id: _controller.attemptCount,
            gain: '+${(_controller.lastBonusAwardedMs / 1000).toStringAsFixed(1)}초',
          )
        : PlayFeedback.missed(
            id: _controller.attemptCount,
            expected: _controller.lastExpectedAnswer,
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
