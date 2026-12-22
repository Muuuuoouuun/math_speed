import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/bootstrap/app_environment.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/paper_backdrop.dart';
import '../../../core/widgets/pencil_doodles.dart';
import '../../ink/application/digital_ink_service.dart';
import '../../ink/domain/ink_models.dart';
import '../../profile/domain/player_profile.dart';
import '../../profile/domain/profile_catalog.dart';
import '../../time_attack/presentation/time_attack_page.dart';
import '../application/game_session_controller.dart';
import '../data/practice_record_store.dart';
import '../domain/game_mode.dart';
import '../domain/practice_rules.dart';
import 'ranked_run_page.dart';
import 'widgets/game_pieces.dart';
import 'widgets/play_board.dart';
import 'widgets/stage_kit.dart';
import 'widgets/start_stage.dart';

class BrainTrainingPage extends StatefulWidget {
  const BrainTrainingPage({
    required this.environment,
    this.profile,
    this.onProfileUpdated,
    this.clock,
    this.recordStore,
    this.digitalInkService,
    super.key,
  });

  final AppEnvironment environment;
  final PlayerProfile? profile;
  final Future<void> Function()? onProfileUpdated;

  /// 테스트에서 시간을 흘려보내기 위한 자리. 비워 두면 실제 시계를 씁니다.
  final DateTime Function()? clock;

  /// 난이도별 최고 기록 저장소. 비워 두면 기기 저장소를 씁니다.
  final PracticeRecordStore? recordStore;

  /// 손글씨 인식기. 비워 두면 기기 인식기를 씁니다.
  final DigitalInkService? digitalInkService;

  @override
  State<BrainTrainingPage> createState() => _BrainTrainingPageState();
}

class _BrainTrainingPageState extends State<BrainTrainingPage> {
  late final GameSessionController _controller = GameSessionController(
    clock: widget.clock,
    onRoundFinished: _handleRoundFinished,
  );
  late final PracticeRecordStore _recordStore = widget.recordStore ?? DevicePracticeRecordStore();
  late final DigitalInkService _digitalInkService =
      widget.digitalInkService ?? DigitalInkService(languageCode: 'ko');
  final TextEditingController _fallbackController = TextEditingController();

  Timer? _recognitionDebounce;
  Timer? _countdownTimer;
  Timer? _autoSubmitTimer;

  /// 난이도별 최고 기록.
  Map<GameMode, PracticeBest> _bests = <GameMode, PracticeBest>{};

  /// 방금 끝난 판이 최고 기록을 넘었는지, 그 전 기록은 얼마였는지.
  bool _lastRoundNewBest = false;
  PracticeBest _previousBest = PracticeBest.none;

  /// 되돌리기를 누른 횟수. 캔버스는 이 값이 바뀔 때 마지막 획을 지웁니다.
  int _undoRevision = 0;

  /// 쓰는 칸 대신 키보드 입력 칸을 보여 줄지.
  bool _typing = false;

  /// 손글씨 인식이 안 될 때의 안내. 답을 한 번 내면 사라집니다.
  String? _inkNotice;

  /// 3-2-1 카운트다운. null이면 표시하지 않습니다.
  int? _countdown;

  /// 랭크전에서 고른 난이도(1~10).
  int _rankedLevel = 1;

  @override
  void initState() {
    super.initState();
    unawaited(_warmupModel());
    unawaited(_loadBests());
  }

  Future<void> _loadBests() async {
    final loaded = await _recordStore.loadAll();
    if (!mounted) return;
    setState(() => _bests = loaded);
  }

  void _handleRoundFinished(GameSessionController controller) {
    _autoSubmitTimer?.cancel();
    final score = controller.scoreBreakdown;
    final previous = _bests[controller.gameMode] ?? PracticeBest.none;
    _previousBest = previous;
    _lastRoundNewBest = score.brainScore > previous.brainScore;
    if (_lastRoundNewBest) {
      final best = PracticeBest(
        brainScore: score.brainScore,
        correctCount: score.correctCount,
        comboMax: score.comboMax,
      );
      _bests = <GameMode, PracticeBest>{..._bests, controller.gameMode: best};
      unawaited(_recordStore.save(controller.gameMode, best));
      unawaited(HapticFeedback.heavyImpact());
    }
  }

  Future<void> _warmupModel() async {
    try {
      await _digitalInkService.ensureModelDownloaded();
    } catch (_) {
      _fallBackToTyping();
    }
  }

  /// 손글씨를 읽을 수 없으면 키보드 입력으로 바꿔 판이 멈추지 않게 합니다.
  void _fallBackToTyping() {
    if (!mounted || _typing) return;
    _toggleTyping();
    setState(() => _inkNotice = '손글씨 인식을 준비하지 못했어요');
  }

  void _toggleTyping() {
    setState(() {
      _typing = !_typing;
      _inkNotice = null;
    });
    _autoSubmitTimer?.cancel();
    _recognitionDebounce?.cancel();
    _fallbackController.clear();
    _controller
      ..updateManualFallback('')
      ..clearInk();
    // 처음에 모델을 못 받았더라도, 펜으로 돌아오면 다시 받아 봅니다.
    if (!_typing) unawaited(_warmupModel());
  }

  @override
  void dispose() {
    _recognitionDebounce?.cancel();
    _countdownTimer?.cancel();
    _autoSubmitTimer?.cancel();
    _fallbackController.dispose();
    _controller.dispose();
    unawaited(_digitalInkService.dispose());
    super.dispose();
  }

  int get _bestScore => _bests[_controller.gameMode]?.brainScore ?? 0;

  String get _goal => _bestScore > 0 ? '최고 ${formatThousands(_bestScore)}점' : '첫 기록 만들기';

  Future<void> _handleInkChanged(List<InkStrokeData> strokes, Size canvasSize) async {
    final pointCount = strokes.fold<int>(0, (sum, stroke) => sum + stroke.points.length);
    _controller.updateInkMetrics(
      InkMetrics(strokeCount: strokes.length, pointCount: pointCount),
    );

    _recognitionDebounce?.cancel();
    if (strokes.isEmpty) {
      _controller.updateRecognitionPreview('');
      return;
    }
    final revision = _controller.clearRevision;
    _recognitionDebounce = Timer(const Duration(milliseconds: 90), () async {
      // Optimization: 손글씨 인식을 획마다 바로 부르면 플러그인 채널이 밀리므로
      // 짧은 debounce로 마지막 입력만 넘깁니다.
      try {
        final preview = await _digitalInkService.recognize(
          strokes,
          writingAreaWidth: canvasSize.width,
          writingAreaHeight: canvasSize.height,
        );
        // 읽는 사이에 지웠거나 다음 문제로 넘어갔으면 앞 문제의 글씨입니다.
        if (!mounted || preview == null || revision != _controller.clearRevision) return;
        _controller.updateRecognitionPreview(preview.text);
        _scheduleAutoSubmit();
      } catch (_) {
        _fallBackToTyping();
      }
    });
  }

  /// 쓴 답이 정답과 같으면 버튼을 누르지 않아도 잠시 뒤 넘어갑니다.
  /// 그 사이 손글씨가 바뀌어 정답이 아니게 되면 취소합니다.
  void _scheduleAutoSubmit() {
    _autoSubmitTimer?.cancel();
    if (!_controller.inputMatchesAnswer) return;
    final problem = _controller.currentProblem;
    _autoSubmitTimer = Timer(PracticeRules.autoSubmitDelay, () {
      if (!mounted) return;
      if (!identical(problem, _controller.currentProblem) || !_controller.inputMatchesAnswer) return;
      _submitCurrentProblem();
    });
  }

  void _handleManualChanged(String value) {
    _controller.updateManualFallback(value);
    _scheduleAutoSubmit();
  }

  void _passCurrentProblem() {
    _autoSubmitTimer?.cancel();
    if (!_controller.passCurrentProblem()) return;
    _inkNotice = null;
    _fallbackController.clear();
    unawaited(HapticFeedback.lightImpact());
  }

  void _startCountdown() {
    _countdownTimer?.cancel();
    setState(() => _countdown = 3);
    unawaited(HapticFeedback.lightImpact());

    _countdownTimer = Timer.periodic(const Duration(milliseconds: 700), (timer) {
      final next = (_countdown ?? 1) - 1;
      if (next <= 0) {
        timer.cancel();
        setState(() => _countdown = null);
        _fallbackController.clear();
        _controller.startRound(mode: _controller.gameMode);
        return;
      }
      setState(() => _countdown = next);
      unawaited(HapticFeedback.selectionClick());
    });
  }

  void _submitCurrentProblem() {
    _autoSubmitTimer?.cancel();
    final submitted = _controller.submitCurrentProblem();
    if (!submitted) return;

    _inkNotice = null;
    _fallbackController.clear();
    if (_controller.lastAttemptCorrect == true) {
      unawaited(HapticFeedback.mediumImpact());
    } else {
      unawaited(HapticFeedback.heavyImpact());
    }
  }

  void _restart() {
    _fallbackController.clear();
    _controller.restart();
  }

  Future<void> _openRankedRun() async {
    unawaited(HapticFeedback.selectionClick());
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RankedRunPage(level: _rankedLevel),
      ),
    );
  }

  Future<void> _openTimeAttack() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TimeAttackPage(
          online: widget.environment.firebaseReady,
          schoolId: widget.profile?.schoolId,
          regionCode: widget.profile?.regionCode,
        ),
      ),
    );
  }

  void _quitToReady() {
    _countdownTimer?.cancel();
    _autoSubmitTimer?.cancel();
    _fallbackController.clear();
    setState(() => _countdown = null);
    _controller.returnToReady();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: PaperBackdrop(
        child: SafeArea(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: AppSpacing.maxContentWidth),
                  child: AnimatedSwitcher(
                    duration: AppDuration.base,
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeIn,
                    child: _buildPhaseView(context),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildPhaseView(BuildContext context) {
    final countdown = _countdown;
    if (countdown != null) {
      return Padding(
        key: const ValueKey<String>('countdown'),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 17),
        child: CountdownStage(
          value: countdown,
          title: _controller.gameModeConfig.label,
          goal: _goal,
        ),
      );
    }
    switch (_controller.phase) {
      case RoundPhase.ready:
        return _buildReadyView(context);
      case RoundPhase.playing:
        return _buildPlayingView(context);
      case RoundPhase.finished:
        return _buildSummaryView(context);
    }
  }

  // --------------------------------------------------------------- 시작 화면

  /// 캐릭터, 난이도, 시작 버튼만 한 화면에 둡니다. 규칙과 랭크전은 누를 때만
  /// 아래에서 올라옵니다.
  Widget _buildReadyView(BuildContext context) {
    return Padding(
      key: const ValueKey<String>('ready'),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: Column(
        children: <Widget>[
          Expanded(
            child: StartStage(
              title: '연필 계산',
              options: <ModeOption>[
                for (final config in GameModeConfig.all)
                  ModeOption(
                    label: config.label,
                    detail: '${config.description} · ${(config.initialTimeMs / 1000).round()}초',
                  ),
              ],
              selectedIndex: _controller.gameMode.index,
              onSelected: (index) {
                unawaited(HapticFeedback.selectionClick());
                _controller.setGameMode(GameModeConfig.all[index].mode);
              },
              goal: _goal,
              onStart: _startCountdown,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: <Widget>[
              Expanded(child: KeyButton(label: '규칙', width: double.infinity, onTap: _openRules)),
              const SizedBox(width: 12),
              Expanded(child: KeyButton(label: '랭크전', width: double.infinity, onTap: _openRankedSheet)),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _openSheet(Widget child) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppPalette.card,
      constraints: const BoxConstraints(maxWidth: AppSpacing.maxContentWidth),
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.gutter,
            0,
            AppSpacing.gutter,
            AppSpacing.gutter,
          ),
          child: child,
        ),
      ),
    );
  }

  void _openRules() {
    unawaited(_openSheet(const _RulesSheet()));
  }

  void _openRankedSheet() {
    final profile = widget.profile;
    unawaited(
      _openSheet(
        _RankedSheet(
          initialLevel: _rankedLevel,
          available: widget.environment.firebaseReady && (profile?.isComplete ?? false),
          blockedReason: widget.environment.firebaseReady
              ? '학교와 지역을 저장하면 랭크전에 참여할 수 있어요.'
              : '지금은 오프라인이라 랭크전을 열 수 없어요.',
          belongsTo: profile == null
              ? null
              : '${schoolNameFor(profile.schoolId)} · ${regionNameFor(profile.regionCode)} · ${profile.grade}학년',
          onStart: (level) {
            _rankedLevel = level;
            Navigator.of(context).pop();
            unawaited(_openRankedRun());
          },
          onOpenTimeAttack: () {
            Navigator.of(context).pop();
            unawaited(_openTimeAttack());
          },
        ),
      ),
    );
  }

  // -------------------------------------------------------------- 플레이 화면

  Widget _buildPlayingView(BuildContext context) {
    final ratio = _controller.timeRatio;
    final score = _controller.scoreBreakdown.brainScore;
    final best = _bestScore;

    return PlayBoard(
      key: const ValueKey<String>('playing'),
      dial: TimeDial(
        ratio: ratio,
        text: _controller.formatTimeLeft(),
        color: urgencyColor(ratio),
      ),
      plaque: ScorePlaque(
        value: formatThousands(score),
        caption: best > 0 ? '최고 ${formatThousands(best)}' : '첫 기록',
        ratio: best > 0 ? score / best : (score > 0 ? 1 : 0),
      ),
      onClose: _quitToReady,
      prompt: _controller.currentProblem?.prompt ?? '-',
      answer: _controller.recognizedText.isNotEmpty
          ? _controller.recognizedText
          : _controller.manualFallback,
      matched: _controller.inputMatchesAnswer,
      feedback: _buildFeedback(),
      combo: _controller.currentCombo,
      fireMultiplier: _controller.nextBonusMultiplier,
      notice: _inkNotice,
      clearRevision: _controller.clearRevision,
      undoRevision: _undoRevision,
      hasInk: _controller.currentInkMetrics.strokeCount > 0,
      onInkChanged: _handleInkChanged,
      onUndo: () => setState(() => _undoRevision++),
      onClear: _controller.clearInk,
      typing: _typing,
      onToggleTyping: _toggleTyping,
      textController: _fallbackController,
      onTextChanged: _handleManualChanged,
      passCaption: '-${PracticeRules.passPenaltyMs ~/ 1000}초',
      onPass: _passCurrentProblem,
      submitLabel: '정답 확인',
      onSubmit: _submitCurrentProblem,
    );
  }

  PlayFeedback? _buildFeedback() {
    final correct = _controller.lastAttemptCorrect;
    if (correct == null) return null;
    if (correct) {
      return PlayFeedback.correct(
        id: _controller.attemptCount,
        gain: '+${(_controller.lastBonusAwardedMs / 1000).toStringAsFixed(1)}초',
      );
    }
    return PlayFeedback.missed(
      id: _controller.attemptCount,
      expected: _controller.lastExpectedAnswer,
      passed: _controller.lastWasPass,
    );
  }

  // --------------------------------------------------------------- 결과 화면

  Widget _buildSummaryView(BuildContext context) {
    final score = _controller.scoreBreakdown;
    final grade = _controller.performanceGrade;
    final missed = _controller.missedProblems;
    final previous = _previousBest;
    final perMinute = score.correctPerMinute.toStringAsFixed(1);

    return Padding(
      key: const ValueKey<String>('summary'),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 17),
      child: StagePanel(
        mood: StageMood.rays,
        child: Column(
          children: <Widget>[
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: constraints.maxHeight),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: <Widget>[
                          StageRibbon(
                            text: _lastRoundNewBest ? (previous.isEmpty ? '첫 기록!' : '최고 기록!') : grade.label,
                            celebrate: _lastRoundNewBest,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          BuddyMascot(
                            size: (constraints.maxHeight * 0.26).clamp(96.0, 190.0),
                            mood: grade.stars > 0 ? MascotMood.happy : MascotMood.sleepy,
                            shadow: false,
                          ),
                          _Stars(count: grade.stars),
                          _ScoreText(score: score.brainScore),
                          Text(
                            grade.caption,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: Color(0xE6FFFFFF),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Row(
                            children: <Widget>[
                              Text('${score.correctCount}', style: displayStyle(24)),
                              Text(' / ${score.attemptCount} 맞힘', style: displayStyle(15)),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: GaugeBar(ratio: score.accuracyRate, color: const Color(0xFF4FD58A)),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Wrap(
                            spacing: AppSpacing.xs,
                            runSpacing: AppSpacing.xs,
                            alignment: WrapAlignment.center,
                            children: <Widget>[
                              _FactPill(text: '최고 ${score.comboMax}연속'),
                              _FactPill(text: '1분에 $perMinute개'),
                              if (!previous.isEmpty)
                                _FactPill(
                                  text: '${_lastRoundNewBest ? '지난 최고' : '최고 기록'} '
                                      '${formatThousands(previous.brainScore)}',
                                ),
                            ],
                          ),
                          if (missed.isNotEmpty) ...<Widget>[
                            const SizedBox(height: AppSpacing.md),
                            _MissedNotes(items: missed),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Expanded(
                    child: BigButton(label: '한 판 더!', icon: Icons.replay_rounded, onTap: _restart),
                  ),
                  const SizedBox(width: 12),
                  KeyButton(
                    icon: Icons.grid_view_rounded,
                    tooltip: '난이도 다시 고르기',
                    width: 58,
                    height: 58,
                    onTap: _quitToReady,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------- 보조 위젯

class _Stars extends StatelessWidget {
  const _Stars({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '별 3개 중 $count개',
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          for (var i = 0; i < 3; i++)
            Padding(
              padding: EdgeInsets.only(left: 4, right: 4, bottom: i == 1 ? 10 : 0),
              child: Icon(
                i < count ? Icons.star_rounded : Icons.star_outline_rounded,
                size: i == 1 ? 54 : 44,
                color: i < count ? const Color(0xFFFFC93C) : const Color(0x80FFFFFF),
                shadows: i < count
                    ? const <Shadow>[Shadow(color: Color(0xFFB86A00), offset: Offset(0, 3))]
                    : null,
              ),
            ),
        ],
      ),
    );
  }
}

/// 0에서부터 차오르는 큰 점수.
class _ScoreText extends StatelessWidget {
  const _ScoreText({required this.score});

  final int score;

  @override
  Widget build(BuildContext context) {
    const shadow = <Shadow>[Shadow(color: Color(0xFF2A1A6A), offset: Offset(0, 4))];
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: score.toDouble()),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeOutCubic,
      builder: (context, value, _) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Text.rich(
          TextSpan(
            text: formatThousands(value.round()),
            children: <InlineSpan>[TextSpan(text: '점', style: displayStyle(26, shadows: shadow))],
          ),
          style: displayStyle(64, shadows: shadow),
        ),
      ),
    );
  }
}

class _FactPill extends StatelessWidget {
  const _FactPill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0x33000000),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(text, style: displayStyle(14)),
    );
  }
}

/// 틀리거나 넘긴 문제를 노란 쪽지로 늘어놓습니다. 옆으로 밀어 봅니다.
class _MissedNotes extends StatelessWidget {
  const _MissedNotes({required this.items});

  final List<MissedProblem> items;

  @override
  Widget build(BuildContext context) {
    final shown = items.take(PracticeRules.maxReviewItems).toList();
    final hidden = items.length - shown.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text('다시 볼 문제${hidden > 0 ? ' (외 $hidden개)' : ''}', style: displayStyle(15)),
        const SizedBox(height: AppSpacing.xs),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: <Widget>[
              for (final item in shown)
                Container(
                  margin: const EdgeInsets.only(right: 10, bottom: 4),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF0A6),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: const <BoxShadow>[BoxShadow(color: Color(0xFFD9B23C), offset: Offset(0, 4))],
                  ),
                  child: Column(
                    children: <Widget>[
                      Text(
                        '${item.prompt} = ${item.expected}',
                        style: displayStyle(19, color: StageColors.goldText),
                      ),
                      Text(
                        item.passed ? '넘김' : '내 답 ${item.submitted}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF8A5A12),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// "규칙"을 누르면 올라오는 메모.
class _RulesSheet extends StatelessWidget {
  const _RulesSheet();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text('규칙', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: AppSpacing.xs),
        const NoteLine(text: '정답을 맞힐 때마다 시간이 돌아와요. 0이 되면 끝!'),
        const NoteLine(text: '맞게 쓰면 버튼을 누르지 않아도 바로 넘어가요.'),
        const NoteLine(text: '5연속부터 불꽃! 돌아오는 시간이 늘어나요.'),
        const NoteLine(text: '막히면 넘기기. 대신 2초가 줄어요.'),
      ],
    );
  }
}

/// "랭크전"을 누르면 올라오는 입구. 참여 조건이 안 되면 이유만 적어 둡니다.
class _RankedSheet extends StatefulWidget {
  const _RankedSheet({
    required this.initialLevel,
    required this.available,
    required this.blockedReason,
    required this.belongsTo,
    required this.onStart,
    required this.onOpenTimeAttack,
  });

  final int initialLevel;
  final bool available;
  final String blockedReason;

  /// 점수가 쌓일 학교·지역. 프로필이 없으면 null.
  final String? belongsTo;
  final ValueChanged<int> onStart;
  final VoidCallback onOpenTimeAttack;

  @override
  State<_RankedSheet> createState() => _RankedSheetState();
}

class _RankedSheetState extends State<_RankedSheet> {
  late int _level = widget.initialLevel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final belongsTo = widget.belongsTo;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text('랭크전', style: theme.textTheme.titleLarge),
        const SizedBox(height: AppSpacing.xxs),
        if (!widget.available)
          Text(widget.blockedReason, style: theme.textTheme.bodyMedium)
        else ...<Widget>[
          if (belongsTo != null) Text(belongsTo, style: theme.textTheme.bodyMedium),
          Text('답을 내면 되돌아갈 수 없어요.', style: theme.textTheme.bodyMedium),
          const SizedBox(height: AppSpacing.md),
          Text('난이도 $_level', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.xs),
          // 글꼴 폭에 따라 줄바꿈이 들쭉날쭉해지지 않도록 5개씩 두 줄로 고정합니다.
          for (var row = 0; row < 2; row++) ...<Widget>[
            if (row > 0) const SizedBox(height: 6),
            Row(
              children: <Widget>[
                for (var column = 0; column < 5; column++) ...<Widget>[
                  if (column > 0) const SizedBox(width: 6),
                  Expanded(
                    child: _LevelDot(
                      value: (row * 5) + column + 1,
                      selected: (row * 5) + column + 1 == _level,
                      onTap: () => setState(() => _level = (row * 5) + column + 1),
                    ),
                  ),
                ],
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          FilledButton(
            onPressed: () => widget.onStart(_level),
            style: FilledButton.styleFrom(
              backgroundColor: AppPalette.gold,
              foregroundColor: Colors.white,
            ),
            child: const Text('랭크전 들어가기'),
          ),
          TextButton(
            onPressed: widget.onOpenTimeAttack,
            style: TextButton.styleFrom(foregroundColor: AppPalette.muted),
            child: const Text('시간제 랭크전'),
          ),
        ],
      ],
    );
  }
}

class _LevelDot extends StatelessWidget {
  const _LevelDot({
    required this.value,
    required this.selected,
    required this.onTap,
  });

  final int value;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '난이도 $value',
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppDuration.quick,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppPalette.gold : AppPalette.card,
            borderRadius: BorderRadius.circular(AppRadius.xs),
            border: Border.all(
              color: selected ? AppPalette.gold : AppPalette.line,
              width: selected ? 2 : 1.2,
            ),
          ),
          child: Text(
            '$value',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: selected ? Colors.white : AppPalette.graphite,
            ),
          ),
        ),
      ),
    );
  }
}
