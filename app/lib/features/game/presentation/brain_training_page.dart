import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/bootstrap/app_environment.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/paper_backdrop.dart';
import '../../../core/widgets/paper_card.dart';
import '../../../core/widgets/pencil_doodles.dart';
import '../../ink/application/digital_ink_service.dart';
import '../../ink/domain/ink_models.dart';
import '../../ink/presentation/ink_canvas.dart';
import '../../profile/domain/player_profile.dart';
import '../../profile/domain/profile_catalog.dart';
import '../../time_attack/presentation/time_attack_page.dart';
import '../application/game_session_controller.dart';
import '../data/practice_record_store.dart';
import '../domain/game_mode.dart';
import '../domain/practice_rules.dart';
import 'ranked_run_page.dart';
import 'widgets/game_pieces.dart';
import 'widgets/timer_gauge.dart';

class BrainTrainingPage extends StatefulWidget {
  const BrainTrainingPage({
    required this.environment,
    this.profile,
    this.onProfileUpdated,
    this.clock,
    this.recordStore,
    super.key,
  });

  final AppEnvironment environment;
  final PlayerProfile? profile;
  final Future<void> Function()? onProfileUpdated;

  /// 테스트에서 시간을 흘려보내기 위한 자리. 비워 두면 실제 시계를 씁니다.
  final DateTime Function()? clock;

  /// 난이도별 최고 기록 저장소. 비워 두면 기기 저장소를 씁니다.
  final PracticeRecordStore? recordStore;

  @override
  State<BrainTrainingPage> createState() => _BrainTrainingPageState();
}

class _BrainTrainingPageState extends State<BrainTrainingPage> with TickerProviderStateMixin {
  late final GameSessionController _controller = GameSessionController(
    clock: widget.clock,
    onRoundFinished: _handleRoundFinished,
  );
  late final PracticeRecordStore _recordStore = widget.recordStore ?? DevicePracticeRecordStore();
  final DigitalInkService _digitalInkService = DigitalInkService(languageCode: 'ko');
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

  /// 3-2-1 카운트다운. null이면 표시하지 않습니다.
  int? _countdown;

  /// 랭크전에서 고른 난이도(1~10).
  int _rankedLevel = 1;

  // 지연 초기화로 두면 시작 화면만 보고 나갔을 때 dispose 시점에 컨트롤러가
  // 처음 만들어지면서 터집니다. initState에서 미리 만들어 둡니다.
  late final AnimationController _sparkleController;
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _sparkleController = AnimationController(
      vsync: this,
      duration: AppDuration.stamp,
    );
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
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
      // 모델 다운로드에 실패해도 직접 입력으로 계속 진행할 수 있게 조용히 넘어갑니다.
    }
  }

  @override
  void dispose() {
    _recognitionDebounce?.cancel();
    _countdownTimer?.cancel();
    _autoSubmitTimer?.cancel();
    _sparkleController.dispose();
    _pulseController.dispose();
    _fallbackController.dispose();
    _controller.dispose();
    unawaited(_digitalInkService.dispose());
    super.dispose();
  }

  Color get _accent => AppPalette.crayons[_controller.gameMode.index % AppPalette.crayons.length];

  Future<void> _handleInkChanged(List<InkStrokeData> strokes, Size canvasSize) async {
    final pointCount = strokes.fold<int>(0, (sum, stroke) => sum + stroke.points.length);
    _controller.updateInkMetrics(
      InkMetrics(strokeCount: strokes.length, pointCount: pointCount),
    );

    _recognitionDebounce?.cancel();
    _recognitionDebounce = Timer(const Duration(milliseconds: 90), () async {
      // Optimization: 손글씨 인식을 획마다 바로 부르면 플러그인 채널이 밀리므로
      // 짧은 debounce로 마지막 입력만 넘깁니다.
      final preview = await _digitalInkService.recognize(
        strokes,
        writingAreaWidth: canvasSize.width,
        writingAreaHeight: canvasSize.height,
      );
      if (!mounted || preview == null) return;
      _controller.updateRecognitionPreview(preview.text);
      _scheduleAutoSubmit();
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

    _fallbackController.clear();
    if (_controller.lastAttemptCorrect == true) {
      _sparkleController.forward(from: 0);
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
              return Stack(
                children: <Widget>[
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: AppSpacing.maxContentWidth),
                      child: AnimatedSwitcher(
                        duration: AppDuration.base,
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeIn,
                        child: _buildPhaseView(context),
                      ),
                    ),
                  ),
                  if (_countdown != null) _CountdownOverlay(value: _countdown!, accent: _accent),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildPhaseView(BuildContext context) {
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

  Widget _buildReadyView(BuildContext context) {
    final theme = Theme.of(context);
    final profile = widget.profile;
    final accent = _accent;

    return ListView(
      key: const ValueKey<String>('ready'),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.gutter,
        AppSpacing.lg,
        AppSpacing.gutter,
        AppSpacing.xxl,
      ),
      children: <Widget>[
        _TopBar(
          online: widget.environment.firebaseReady,
          trailing: profile == null
              ? null
              : PaperChip(label: profile.displayName, color: accent, filled: true),
        ),
        const SizedBox(height: AppSpacing.xl),

        // 표지. 마스코트와 제목만 두고 주변을 넉넉히 비웠습니다.
        PaperCard(
          accent: accent,
          tapeLabel: '오늘의 연습',
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.xl,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            children: <Widget>[
              const PencilMascot(size: 92),
              const SizedBox(height: AppSpacing.md),
              Text('연필 계산', style: theme.textTheme.headlineMedium),
              const SizedBox(height: AppSpacing.xxs),
              SizedBox(
                width: 132,
                child: PencilRule(color: accent.withValues(alpha: 0.55)),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                '연필로 또박또박 쓰면서\n계산 속도를 늘려 보는 연습장이에요.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(color: AppPalette.graphite),
              ),
              const SizedBox(height: AppSpacing.lg),
              const Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                alignment: WrapAlignment.center,
                children: <Widget>[
                  PaperChip(label: '맞히면 시간 회복'),
                  PaperChip(label: '5연속부터 불꽃'),
                  PaperChip(label: '맞게 쓰면 바로 다음'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),

        const SectionHeading(label: 'STEP 1', title: '난이도를 골라요'),
        const SizedBox(height: AppSpacing.sm),
        ...GameModeConfig.all.map((config) {
          final crayon = AppPalette.crayons[config.mode.index % AppPalette.crayons.length];
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: ModeCard(
              config: config,
              accent: crayon,
              selected: _controller.gameMode == config.mode,
              bestScore: _bests[config.mode]?.brainScore,
              onTap: () {
                unawaited(HapticFeedback.selectionClick());
                _controller.setGameMode(config.mode);
              },
            ),
          );
        }),
        const SizedBox(height: AppSpacing.lg),

        const SectionHeading(label: 'STEP 2', title: '규칙은 이렇게'),
        const SizedBox(height: AppSpacing.sm),
        const PaperCard(
          stitched: false,
          elevated: false,
          padding: EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              NoteLine(text: '시간이 0이 되면 그 판은 끝나요.'),
              NoteLine(text: '정답을 맞힐 때마다 시간이 조금씩 돌아와요.'),
              NoteLine(text: '맞게 쓰면 버튼을 누르지 않아도 바로 넘어가요.'),
              NoteLine(text: '5연속부터 불꽃! 돌아오는 시간이 늘어나요.'),
              NoteLine(text: '막히면 넘기기. 대신 2초가 줄어요.'),
              NoteLine(text: '속도와 정확도를 함께 봐서 등급을 매겨요.'),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),

        FilledButton(
          onPressed: _startCountdown,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              const Icon(Icons.play_arrow_rounded, size: 22),
              const SizedBox(width: AppSpacing.xs),
              Text('${_controller.gameModeConfig.label} 시작하기'),
            ],
          ),
        ),

        if (profile != null) ...<Widget>[
          const SizedBox(height: AppSpacing.lg),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            alignment: WrapAlignment.center,
            children: <Widget>[
              PaperChip(label: schoolNameFor(profile.schoolId)),
              PaperChip(label: regionNameFor(profile.regionCode)),
              PaperChip(label: '${profile.grade}학년'),
            ],
          ),
        ],

        // 랭크전. 연습과 규칙이 달라서 따로 떼어 두고, 참여 조건이 안 되면
        // 버튼을 잠그는 대신 왜 안 되는지 적어 둡니다.
        const SizedBox(height: AppSpacing.xxl),
        const SectionHeading(label: 'RANKED', title: '랭크전', accent: AppPalette.gold),
        const SizedBox(height: AppSpacing.sm),
        _RankedEntryCard(
          level: _rankedLevel,
          available: widget.environment.firebaseReady && (profile?.isComplete ?? false),
          blockedReason: widget.environment.firebaseReady
              ? '학교와 지역을 저장하면 랭크전에 참여할 수 있어요.'
              : '지금은 오프라인이라 랭크전을 열 수 없어요.',
          onLevelChanged: (value) => setState(() => _rankedLevel = value),
          onStart: _openRankedRun,
        ),
        const SizedBox(height: AppSpacing.md),
        PaperCard(
          accent: AppPalette.mint,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('시간제 랭크전', style: theme.textTheme.titleLarge),
              const SizedBox(height: AppSpacing.xs),
              const Text('네 가지 모드에서 정답을 맞혀 시간을 늘려요.\n시간제 기록은 별도 순위에 반영돼요.'),
              const SizedBox(height: AppSpacing.md),
              OutlinedButton.icon(
                onPressed: widget.environment.firebaseReady && (profile?.isComplete ?? false)
                    ? _openTimeAttack
                    : null,
                icon: const Icon(Icons.timer_outlined),
                label: const Text('시간제 랭크전 열기'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // -------------------------------------------------------------- 플레이 화면

  Widget _buildPlayingView(BuildContext context) {
    final theme = Theme.of(context);
    final accent = _accent;
    final ratio = _controller.timeRatio;
    final urgency = urgencyColor(ratio);
    final current = _controller.currentProblem;
    final score = _controller.scoreBreakdown;
    final answerPreview = _controller.recognizedText.isNotEmpty
        ? _controller.recognizedText
        : (_controller.manualFallback.isNotEmpty ? _controller.manualFallback : null);
    final hasInk = _controller.currentInkMetrics.strokeCount > 0;

    return ListView(
      key: const ValueKey<String>('playing'),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.gutter,
        AppSpacing.md,
        AppSpacing.gutter,
        AppSpacing.xxl,
      ),
      children: <Widget>[
        Row(
          children: <Widget>[
            // 왼쪽 칩 묶음이 남는 폭을 전부 씁니다. Spacer와 나눠 가지면
            // 연속 정답 칩이 반쯤에서 잘립니다.
            Expanded(
              child: Row(
                children: <Widget>[
                  PaperChip(label: _controller.gameModeConfig.label, color: accent, filled: true),
                  if (_controller.currentCombo >= 2) ...<Widget>[
                    const SizedBox(width: AppSpacing.xxs),
                    Flexible(
                      child: ComboChip(
                        combo: _controller.currentCombo,
                        fireLevel: _controller.fireLevel,
                        multiplier: _controller.nextBonusMultiplier,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            TextButton.icon(
              onPressed: _quitToReady,
              icon: const Icon(Icons.close_rounded, size: 18),
              label: const Text('그만두기'),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),

        // 시계. 위아래 여백을 크게 둬서 시선이 먼저 여기에 닿게 합니다.
        Center(
          child: AnimatedBuilder(
            animation: _pulseController,
            builder: (context, _) {
              final pulse = ratio < 0.25 ? _pulseController.value : 0.0;
              return Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: <Widget>[
                  TimerGauge(
                    ratio: ratio,
                    timeText: _controller.formatTimeLeft(),
                    color: urgency,
                    pulse: pulse,
                  ),
                  if (_controller.lastAttemptCorrect != null)
                    Positioned(
                      top: -4,
                      right: -34,
                      child: TimeDeltaPopup(
                        key: ValueKey<int>(_controller.attemptCount),
                        deltaMs: _controller.lastAttemptCorrect!
                            ? _controller.lastBonusAwardedMs
                            : (_controller.lastWasPass ? -PracticeRules.passPenaltyMs : 0),
                        boosted: _controller.lastBonusMultiplier > 1,
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: AppSpacing.lg),

        // 문제.
        Stack(
          alignment: Alignment.center,
          children: <Widget>[
            PaperCard(
              accent: accent,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.xl,
              ),
              child: Column(
                children: <Widget>[
                  SectionLabel(text: '${score.attemptCount + 1}번째 문제', color: accent),
                  const SizedBox(height: AppSpacing.md),
                  AnimatedSwitcher(
                    duration: AppDuration.quick,
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, 0.18),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                    child: FittedBox(
                      key: ValueKey<String>(current?.prompt ?? '-'),
                      fit: BoxFit.scaleDown,
                      child: Text(
                        current?.prompt ?? '-',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.displayLarge,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _sparkleController,
                  builder: (context, _) => SparkleBurst(progress: _sparkleController.value),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),

        // 직전 채점 결과.
        AnimatedSize(
          duration: AppDuration.base,
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: _buildFeedback(),
        ),

        // 연습장.
        PaperCard(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  SectionLabel(text: '연습장', color: accent),
                  const Spacer(),
                  _ToolButton(
                    icon: Icons.undo_rounded,
                    label: '되돌리기',
                    onTap: hasInk ? () => setState(() => _undoRevision++) : null,
                  ),
                  const SizedBox(width: AppSpacing.xxs),
                  _ToolButton(
                    icon: Icons.cleaning_services_rounded,
                    label: '지우기',
                    onTap: hasInk ? _controller.clearInk : null,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              SizedBox(
                height: 248,
                child: InkCanvas(
                  clearRevision: _controller.clearRevision,
                  undoRevision: _undoRevision,
                  onInkChanged: _handleInkChanged,
                  accent: accent,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: <Widget>[
                  Expanded(child: _AnswerPreview(value: answerPreview, accent: accent)),
                  const SizedBox(width: AppSpacing.xs),
                  SizedBox(
                    width: 118,
                    child: TextField(
                      controller: _fallbackController,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      decoration: const InputDecoration(
                        hintText: '직접 입력',
                        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 17),
                      ),
                      onChanged: _handleManualChanged,
                      onSubmitted: (_) => _submitCurrentProblem(),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        Row(
          children: <Widget>[
            OutlinedButton(
              onPressed: _passCurrentProblem,
              // 테마의 버튼은 가로를 꽉 채우게 잡혀 있어서, 한 줄에 둘을 놓으려면
              // 이 버튼만 내용 폭으로 줄입니다.
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 52),
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 16),
              ),
              child: const Text('넘기기 -${PracticeRules.passPenaltyMs ~/ 1000}초'),
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: FilledButton(
                onPressed: _submitCurrentProblem,
                style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.white),
                child: const Text('정답 확인'),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),

        // 가벼운 현황 요약. 세부 지표는 결과 화면에서 몰아서 보여 줍니다.
        // 스크롤 안에서는 세로가 무한이라 stretch를 쓰려면 IntrinsicHeight가 필요합니다.
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(child: StatTile(label: '맞힌 문제', value: '${score.correctCount}')),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: StatTile(
                  label: '정확도',
                  value: '${(score.accuracyRate * 100).toStringAsFixed(0)}%',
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
      ],
    );
  }

  Widget _buildFeedback() {
    final correct = _controller.lastAttemptCorrect;
    if (correct == null) {
      return const SizedBox(width: double.infinity);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: FeedbackStamp(
        key: ValueKey<int>(_controller.attemptCount),
        tone: correct ? FeedbackTone.success : FeedbackTone.retry,
        title: correct
            ? (_controller.lastBonusMultiplier > 1 ? '불꽃 정답!' : '잘했어요!')
            : (_controller.lastWasPass ? '넘겼어요' : '아쉬워요'),
        body: correct
            ? '+${(_controller.lastBonusAwardedMs / 1000).toStringAsFixed(1)}초를 돌려받았어요'
            : '정답은 ${_expectedText()}',
        trailing: correct
            ? '${_controller.currentCombo}연속'
            : (_controller.lastWasPass
                ? '-${PracticeRules.passPenaltyMs ~/ 1000}초'
                : (_controller.lastSubmittedAnswer.isEmpty ? '-' : _controller.lastSubmittedAnswer)),
        stampText: !correct && _controller.lastWasPass ? '패스' : null,
      ),
    );
  }

  String _expectedText() {
    final expected = _controller.lastExpectedAnswer;
    return expected == null ? '-' : wasAnswer(expected);
  }

  // --------------------------------------------------------------- 결과 화면

  Widget _buildSummaryView(BuildContext context) {
    final theme = Theme.of(context);
    final score = _controller.scoreBreakdown;
    final grade = _controller.performanceGrade;
    final accent = _accent;
    final mood = score.accuracyRate >= 0.8 ? MascotMood.cheer : MascotMood.sleepy;

    return ListView(
      key: const ValueKey<String>('summary'),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.gutter,
        AppSpacing.lg,
        AppSpacing.gutter,
        AppSpacing.xxl,
      ),
      children: <Widget>[
        _TopBar(online: widget.environment.firebaseReady),
        const SizedBox(height: AppSpacing.xl),
        PaperCard(
          accent: accent,
          tapeLabel: '한 판 끝',
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.xl,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            children: <Widget>[
              PencilMascot(size: 84, mood: mood),
              const SizedBox(height: AppSpacing.md),
              Text('오늘의 등급', style: theme.textTheme.labelLarge),
              const SizedBox(height: AppSpacing.xxs),
              Text(grade.label, style: theme.textTheme.headlineMedium?.copyWith(fontSize: 38)),
              const SizedBox(height: AppSpacing.xxs),
              SizedBox(width: 120, child: PencilRule(color: accent.withValues(alpha: 0.55))),
              const SizedBox(height: AppSpacing.xs),
              Text(
                grade.caption,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(color: AppPalette.graphite),
              ),
              const SizedBox(height: AppSpacing.lg),
              if (_lastRoundNewBest) ...<Widget>[
                NewBestStamp(previousScore: _previousBest.isEmpty ? null : _previousBest.brainScore),
                const SizedBox(height: AppSpacing.sm),
              ],
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: accent.withValues(alpha: 0.4)),
                ),
                child: Column(
                  children: <Widget>[
                    Text('브레인 점수', style: theme.textTheme.labelLarge),
                    const SizedBox(height: 2),
                    Text(
                      _formatScore(score.brainScore),
                      style: theme.textTheme.headlineMedium?.copyWith(fontSize: 34),
                    ),
                    if (!_lastRoundNewBest && !_previousBest.isEmpty) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        '최고 기록 ${_formatScore(_previousBest.brainScore)}',
                        style: theme.textTheme.labelSmall,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),

        const SectionHeading(label: 'RECORD', title: '이번 판 기록'),
        const SizedBox(height: AppSpacing.sm),
        _StatGrid(
          tiles: <StatTile>[
            StatTile(label: '맞힌 문제', value: '${score.correctCount}'),
            StatTile(label: '푼 문제', value: '${score.attemptCount}'),
            StatTile(label: '정확도', value: '${(score.accuracyRate * 100).toStringAsFixed(0)}%'),
            StatTile(label: '분당 정답', value: score.correctPerMinute.toStringAsFixed(1)),
            StatTile(label: '최고 연속', value: '${score.comboMax}', accent: AppPalette.gold),
            StatTile(
              label: '회복한 시간',
              value: '+${(_controller.totalBonusMs / 1000).toStringAsFixed(1)}초',
              accent: AppPalette.mint,
            ),
          ],
        ),
        if (_controller.missedProblems.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.lg),
          const SectionHeading(label: 'REVIEW', title: '다시 볼 문제', accent: AppPalette.blush),
          const SizedBox(height: AppSpacing.sm),
          MissedProblemList(
            items: _controller.missedProblems,
            maxItems: PracticeRules.maxReviewItems,
          ),
        ],
        const SizedBox(height: AppSpacing.xl),

        FilledButton(
          onPressed: _restart,
          style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.white),
          child: const Text('한 판 더 하기'),
        ),
        const SizedBox(height: AppSpacing.xs),
        OutlinedButton(
          onPressed: _quitToReady,
          child: const Text('난이도 다시 고르기'),
        ),
      ],
    );
  }

  String _formatScore(int value) {
    final digits = value.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }
}

// ----------------------------------------------------------------- 보조 위젯

class _TopBar extends StatelessWidget {
  const _TopBar({required this.online, this.trailing});

  final bool online;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final chip = trailing;
    return Row(
      children: <Widget>[
        Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppPalette.ink,
            borderRadius: BorderRadius.circular(9),
          ),
          // 유니코드 연필 문자는 기기 글꼴에 따라 빠질 수 있어 아이콘을 씁니다.
          child: const Icon(Icons.create_rounded, color: Colors.white, size: 16),
        ),
        const SizedBox(width: AppSpacing.xs),
        Text(
          'BRAIN MATH',
          style: Theme.of(context).textTheme.labelLarge?.copyWith(color: AppPalette.graphite),
        ),
        const Spacer(),
        if (chip != null) ...<Widget>[chip, const SizedBox(width: AppSpacing.xxs)],
        PaperChip(
          label: online ? '온라인' : '오프라인',
          color: online ? AppPalette.mint : AppPalette.faint,
          filled: online,
        ),
      ],
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = onTap != null ? AppPalette.graphite : AppPalette.faint;

    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(icon, size: 16, color: color),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AnswerPreview extends StatelessWidget {
  const _AnswerPreview({required this.value, required this.accent});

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
        color: hasValue ? accent.withValues(alpha: 0.12) : AppPalette.cardSunk,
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
            child: Text(
              hasValue ? shown : '아직 없어요',
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleLarge?.copyWith(
                color: hasValue ? AppPalette.ink : AppPalette.faint,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatGrid extends StatelessWidget {
  const _StatGrid({required this.tiles});

  final List<StatTile> tiles;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var start = 0; start < tiles.length; start += 3) {
      final cells = <Widget>[];
      for (var column = 0; column < 3; column++) {
        if (column > 0) cells.add(const SizedBox(width: AppSpacing.xs));
        final index = start + column;
        cells.add(
          Expanded(
            child: index < tiles.length ? tiles[index] : const SizedBox.shrink(),
          ),
        );
      }
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.xs),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: cells),
          ),
        ),
      );
    }
    return Column(children: rows);
  }
}

/// 판이 시작되기 전 3-2-1 카운트다운.
class _CountdownOverlay extends StatelessWidget {
  const _CountdownOverlay({required this.value, required this.accent});

  final int value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Positioned.fill(
      child: ColoredBox(
        color: AppPalette.paper.withValues(alpha: 0.97),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const PencilMascot(size: 96, mood: MascotMood.cheer),
              const SizedBox(height: AppSpacing.lg),
              TweenAnimationBuilder<double>(
                key: ValueKey<int>(value),
                tween: Tween<double>(begin: 0.6, end: 1),
                duration: AppDuration.base,
                curve: Curves.easeOutBack,
                builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
                child: Container(
                  width: 108,
                  height: 108,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppPalette.card,
                    shape: BoxShape.circle,
                    border: Border.all(color: accent, width: 3),
                    boxShadow: const <BoxShadow>[
                      BoxShadow(color: AppPalette.shadow, blurRadius: 24, offset: Offset(0, 10)),
                    ],
                  ),
                  child: Text(
                    '$value',
                    style: theme.textTheme.displayLarge?.copyWith(fontSize: 56),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text('연필 준비!', style: theme.textTheme.titleLarge),
            ],
          ),
        ),
      ),
    );
  }
}

/// 시작 화면 아래쪽에 붙는 랭크전 입구.
class _RankedEntryCard extends StatelessWidget {
  const _RankedEntryCard({
    required this.level,
    required this.available,
    required this.blockedReason,
    required this.onLevelChanged,
    required this.onStart,
  });

  final int level;
  final bool available;
  final String blockedReason;
  final ValueChanged<int> onLevelChanged;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return PaperCard(
      accent: AppPalette.gold,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            '정해진 문제 수를 끝까지 풀고, 채점은 서버가 해요.\n점수는 학교와 지역 랭킹에 함께 쌓여요.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.md),
          Text('난이도 $level', style: theme.textTheme.titleMedium),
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
                      selected: (row * 5) + column + 1 == level,
                      onTap: available
                          ? () => onLevelChanged((row * 5) + column + 1)
                          : null,
                    ),
                  ),
                ],
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          if (available)
            FilledButton(
              onPressed: onStart,
              style: FilledButton.styleFrom(
                backgroundColor: AppPalette.gold,
                foregroundColor: Colors.white,
              ),
              child: const Text('랭크전 들어가기'),
            )
          else
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: AppPalette.cardSunk,
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(color: AppPalette.lineSoft),
              ),
              child: Row(
                children: <Widget>[
                  const Icon(Icons.lock_outline_rounded, size: 16, color: AppPalette.faint),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(child: Text(blockedReason, style: theme.textTheme.bodyMedium)),
                ],
              ),
            ),
        ],
      ),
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
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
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
              color: selected
                  ? Colors.white
                  : (enabled ? AppPalette.graphite : AppPalette.faint),
            ),
          ),
        ),
      ),
    );
  }
}
