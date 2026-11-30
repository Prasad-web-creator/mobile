import 'package:claimsupport/core/localization/localization.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:claimsupport/core/design/design.dart';
import 'package:claimsupport/core/design/widgets/app_buttons.dart';
import 'package:claimsupport/core/design/widgets/app_document_row.dart' show AppReadingBar;
import 'package:claimsupport/core/design/widgets/app_illustration.dart';
import 'package:claimsupport/core/design/widgets/app_sections.dart';
import 'package:claimsupport/core/design/widgets/app_shells.dart';
import 'package:claimsupport/features/analysis/data/models/multi_analysis_session.dart';
import 'package:claimsupport/features/analysis/data/repositories/analysis_repository.dart';
import 'package:claimsupport/features/analysis/data/repositories/new_check_repository.dart';
import 'package:claimsupport/features/analysis/presentation/widgets/analysis_exit_guard.dart';
import 'package:claimsupport/features/analysis/presentation/widgets/check_questions_sheet.dart';
import 'package:claimsupport/features/checks/presentation/check_completion_monitor.dart';
import 'package:claimsupport/features/dashboard/presentation/controllers/dashboard_controller.dart';
import 'package:claimsupport/features/home/presentation/controllers/home_checks_provider.dart';

const _finished = {'completed', 'partial', 'manual_review_required'};
const _stopped = {'failed', 'cancelled', 'expired', 'created'};
const _pollInterval = Duration(seconds: 2);

class CheckProcessingScreen extends ConsumerStatefulWidget {
  const CheckProcessingScreen({super.key, required this.jobId});

  final String jobId;

  @override
  ConsumerState<CheckProcessingScreen> createState() =>
      _CheckProcessingScreenState();
}

class _CheckProcessingScreenState extends ConsumerState<CheckProcessingScreen>
    with WidgetsBindingObserver {
  late final VoidCallback _viewClosed;
  late final VoidCallback _removeExitGuard;
  Timer? _pollTimer;
  Future<bool>? _exitRequest;
  String? _status;
  PolicyAnalysisResult? _question;
  AnalysisProgress _progress = const AnalysisProgress.unknown();
  int _policyCount = 1;

  /// The step the slowest policy is on (server stage key), for the title.
  String? _stage;
  bool _submitting = false;

  /// The question set the sheet already opened for by itself, so closing it
  /// doesn't make it pop up again on the next poll.
  String? _autoOpened;
  bool _disconnected = false;
  bool _answerFailed = false;
  bool _foreground = true;
  bool _tracking = false;
  bool _backgroundedDuringCheck = false;
  bool _cancelling = false;
  bool _cancelFailed = false;
  int _readGeneration = 0;

  bool get _canLeave =>
      _stopped.contains(_status) || _finished.contains(_status);

  @override
  void initState() {
    super.initState();
    final binding = WidgetsBinding.instance;
    binding.addObserver(this);
    _foreground = !const {
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.detached,
    }.contains(binding.lifecycleState);
    _backgroundedDuringCheck = !_foreground;
    final id = widget.jobId;
    _removeExitGuard = registerAnalysisExitGuard(ref, id, _confirmExit);
    final monitor = ref.read(checkCompletionMonitorProvider.notifier);
    _viewClosed = () => monitor.setProcessingView(id, false);
    binding.addPostFrameCallback((_) {
      if (!mounted) return;
      monitor.setProcessingView(id, true);
      unawaited(_read());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _removeExitGuard();
    _pollTimer?.cancel();
    scheduleMicrotask(_viewClosed);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) return;
    final visible = state == AppLifecycleState.resumed;
    if (visible == _foreground) return;
    _foreground = visible;
    if (visible) {
      if (_backgroundedDuringCheck && !_canLeave) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _foreground) unawaited(_confirmExit());
        });
      } else {
        unawaited(_read());
      }
      _backgroundedDuringCheck = false;
    } else {
      _backgroundedDuringCheck = !_canLeave;
      _readGeneration++;
      _pollTimer?.cancel();
    }
  }

  Future<void> _leave({bool goHome = false}) async {
    if (!await _confirmExit() || !mounted) return;
    if (!goHome && context.canPop()) {
      context.pop();
    } else {
      context.go('/dashboard');
    }
  }

  Future<bool> _confirmExit() {
    if (_canLeave) return Future.value(true);
    return _exitRequest ??= _askToStop().then((stopped) {
      _exitRequest = null;
      if (mounted && !stopped) unawaited(_read());
      return stopped;
    });
  }

  Future<bool> _askToStop() async {
    _pollTimer?.cancel();
    _readGeneration++;
    if (!await confirmStoppingAnalysis(context) || !mounted) return false;
    setState(() {
      _cancelling = true;
      _cancelFailed = false;
    });
    try {
      await ref.read(newCheckRepositoryProvider).cancelJob(widget.jobId);
      if (!mounted) return true;
      setState(() {
        _status = 'cancelled';
        _question = null;
        _disconnected = false;
        _answerFailed = false;
      });
      ref
          .read(checkCompletionMonitorProvider.notifier)
          .acknowledge(widget.jobId);
      ref.invalidate(homeChecksProvider);
      ref.invalidate(dashboardStatsProvider);
      return true;
    } catch (_) {
      if (mounted) setState(() => _cancelFailed = true);
      return false;
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  Future<void> _read() async {
    _pollTimer?.cancel();
    if (_submitting || !_foreground || _exitRequest != null) return;
    final generation = ++_readGeneration;
    try {
      final job = await ref
          .read(newCheckRepositoryProvider)
          .readJob(widget.jobId);
      if (!mounted || generation != _readGeneration) return;
      final status = job['status'] as String? ?? 'queued';
      final session = MultiAnalysisSession.fromJson(
        AnalysisRepository.jobSession(job),
      );
      setState(() {
        _status = status;
        _question = session.pendingClarification;
        _disconnected = false;
        // Progress only moves forward, even if a poll reports an older count.
        final fraction = session.progress.fraction;
        if (fraction != null &&
            (_progress.fraction == null || fraction >= _progress.fraction!)) {
          _progress = session.progress;
        }
        final count = math.max(session.policyCount, session.policyAnalyses.length);
        if (count > 0) _policyCount = count;
        _stage = _slowestStage(session.policyAnalyses) ?? _stage;
      });
      if (_finished.contains(status)) {
        ref
            .read(checkCompletionMonitorProvider.notifier)
            .acknowledge(widget.jobId);
        context.pushReplacement('/checks/${widget.jobId}');
        return;
      }
      if (_stopped.contains(status)) return;
      final question = session.pendingClarification;
      if (status == 'waiting_for_user' && question != null) {
        final key = [question.policyId, for (final q in question.questions) (q as Map)['id']].join('|');
        if (_autoOpened != key) {
          _autoOpened = key;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _foreground && !_submitting) unawaited(_answer(question));
          });
        }
      }
      if (!_tracking) {
        _tracking = true;
        ref.read(checkCompletionMonitorProvider.notifier).track(widget.jobId);
      }
    } catch (_) {
      if (!mounted || generation != _readGeneration) return;
      setState(() => _disconnected = true);
    }
    _pollTimer = Timer(_pollInterval, () => unawaited(_read()));
  }

  Future<void> _answer(PolicyAnalysisResult question) async {
    if (_submitting) return;
    if (ModalRoute.of(context)?.isCurrent == false) return;
    final answers = await CheckQuestionsSheet.show(
      context,
      questions: [
        for (final q in question.questions)
          if (q is Map) Map<String, dynamic>.from(q),
      ],
      policyName: question.displayName == 'Policy' ? null : question.displayName,
    );
    if (!mounted ||
        answers == null ||
        _submitting ||
        _canLeave ||
        _exitRequest != null)
      return;
    _pollTimer?.cancel();
    _readGeneration++;
    setState(() {
      _submitting = true;
      _answerFailed = false;
    });
    try {
      await ref
          .read(newCheckRepositoryProvider)
          .submitAnswers(widget.jobId, question.policyId, answers);
      if (mounted && !_canLeave) {
        setState(() {
          _question = null;
          _status = 'reanalyzing';
        });
      }
    } catch (_) {
      if (mounted) setState(() => _answerFailed = true);
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
        unawaited(_read());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    final stopped = _stopped.contains(status);
    final awaitingInput = status == 'waiting_for_user';
    final question = _question;
    final title = switch (status) {
      _ when _cancelling => context.l10n.analysisStopping,
      'cancelling' => context.l10n.analysisStopping,
      'waiting_for_user' => context.l10n.analysisNeedMoreInformation,
      'failed' => context.l10n.analysisCouldNotFinish,
      'cancelled' => context.l10n.analysisCheckCancelled,
      'expired' => context.l10n.analysisCheckExpired,
      'created' => context.l10n.analysisCheckNotStarted,
      _ => _stageTitle(context.l10n, _stage, _policyCount) ??
          switch (status) {
            'extracting_policy_metadata' ||
            'analyzing' ||
            'reanalyzing' ||
            'completed' => context.l10n.analysisCheckingPolicies,
            _ => context.l10n.analysisReadingDocuments,
          },
    };

    return FlowShell(
      onClose: _leave,
      bottomAction: AppButton(
        label: context.l10n.analysisGoHome,
        style: AppButtonStyle.tertiary,
        onPressed: _cancelling ? null : () => _leave(goHome: true),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final c = context.colors;
          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: DsSpace.screenPadding,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: DsSpace.s16,
                children: [
                  if (!stopped)
                    Center(
                      child: _ProcessingArtwork(
                        active: !awaitingInput,
                        policyCount: _policyCount,
                      ),
                    ),
                  Semantics(
                    header: true,
                    liveRegion: true,
                    child: Text(
                      title,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.headline.copyWith(
                        color: c.textPrimary,
                      ),
                    ),
                  ),
                  if (!stopped &&
                      !awaitingInput &&
                      !_disconnected &&
                      !_cancelling)
                    Center(
                      child: SizedBox(
                        width: 200,
                        child: Column(
                          spacing: DsSpace.s8,
                          children: [
                            // Real progress: steps the server has finished.
                            AppReadingBar(progress: _progress.fraction),
                            if (_progress.policyCount > 1)
                              Text(
                                context.l10n.checkPoliciesChecked(
                                  _progress.policiesFinished,
                                  _progress.policyCount,
                                ),
                                style: AppTextStyles.captionRegular.copyWith(
                                  color: c.textSecondary,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  if (_disconnected)
                    AppInlineBanner(
                      kind: AppInlineBannerKind.offline,
                      message: context.l10n.analysisRefreshFailed,
                      onRetry: () => unawaited(_read()),
                    ),
                  if (_answerFailed)
                    AppInlineBanner(
                      kind: AppInlineBannerKind.error,
                      message: context.l10n.analysisSaveAnswerFailed,
                    ),
                  if (_cancelFailed)
                    AppInlineBanner(
                      kind: AppInlineBannerKind.error,
                      message: context.l10n.analysisStopFailed,
                      onRetry: () => unawaited(_confirmExit()),
                    ),
                  if (stopped)
                    AppButton(
                      label: context.l10n.analysisStartNewCheck,
                      onPressed: () => context.pushReplacement('/check/new'),
                    )
                  else if (!_cancelling && awaitingInput)
                    if (question != null)
                      AppButton(
                        label: context.l10n.analysisAnswerQuestion,
                        busy: _submitting,
                        onPressed: () => _answer(question),
                      )
                    else
                      AppInlineBanner(
                        kind: AppInlineBannerKind.info,
                        message: context.l10n.analysisNoQuestionAvailable,
                        onRetry: () => unawaited(_read()),
                      ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The documents being compared, drawn as a small deck that shuffles: every
/// cycle the front card slides out, tucks in behind, and the rest move up.
/// One prescription plus one single sheet per policy (at most three).
/// With reduce motion on, or while waiting for an answer, the deck rests.
class _ProcessingArtwork extends StatefulWidget {
  const _ProcessingArtwork({required this.active, required this.policyCount});

  final bool active;
  final int policyCount;

  @override
  State<_ProcessingArtwork> createState() => _ProcessingArtworkState();
}

class _ProcessingArtworkState extends State<_ProcessingArtwork>
    with SingleTickerProviderStateMixin {
  static const _cardWidth = 112.0;
  static const _cardHeight = 134.0;

  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  )..addStatusListener(_onStatus);

  /// Cards from front to back.
  late List<AppIllustrationKind> _order = _deck(widget.policyCount);

  static List<AppIllustrationKind> _deck(int policies) => [
    AppIllustrationKind.prescription,
    for (var i = 0; i < policies.clamp(1, 3); i++) AppIllustrationKind.policySheet,
  ];

  bool get _moving => widget.active && !DsMotion.reduced(context);

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted) return;
    setState(() => _order = [..._order.skip(1), _order.first]);
    _controller.value = 0;
    if (_moving) _controller.forward();
  }

  void _updateMotion() {
    if (!_moving) {
      _controller.stop();
      _controller.value = 0;
    } else if (!_controller.isAnimating) {
      _controller.forward();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateMotion();
  }

  @override
  void didUpdateWidget(_ProcessingArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.policyCount != widget.policyCount) {
      final first = _order.first;
      final deck = _deck(widget.policyCount);
      // Keep whichever document is in front where it is.
      final at = deck.indexOf(first);
      _order = [...deck.skip(at), ...deck.take(at)];
    }
    if (oldWidget.active != widget.active) _updateMotion();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Resting place of the card [slot] places from the front.
  static ({Offset offset, double turn, double scale}) _slot(double slot) => (
    offset: Offset(slot * 14, slot * -12),
    turn: slot * 0.012,
    scale: 1 - slot * 0.05,
  );

  @override
  Widget build(BuildContext context) {
    final count = _order.length;
    return SizedBox(
      width: 200,
      height: 196,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          // Hold for a beat, then shuffle.
          final t = const Interval(0.2, 1, curve: Curves.easeInOutCubic)
              .transform(_controller.value);
          final cards = <(int, Widget)>[];
          for (var index = 0; index < count; index++) {
            final ({Offset offset, double turn, double scale}) place;
            int depth;
            if (index == 0) {
              // Front card: out to the left, then into the back slot.
              final back = _slot(count - 1.0);
              final out = Offset(-_cardWidth * 0.95, 18);
              final firstHalf = t < 0.5;
              final k = firstHalf ? t / 0.5 : (t - 0.5) / 0.5;
              place = firstHalf
                  ? (
                      offset: Offset.lerp(Offset.zero, out, Curves.easeOut.transform(k))!,
                      turn: -0.03 * k,
                      scale: 1.0,
                    )
                  : (
                      offset: Offset.lerp(out, back.offset, Curves.easeInOut.transform(k))!,
                      turn: -0.03 + (back.turn + 0.03) * k,
                      scale: 1 + (back.scale - 1) * k,
                    );
              depth = firstHalf ? count : -1;
            } else {
              final from = _slot(index.toDouble());
              final to = _slot(index - 1.0);
              place = (
                offset: Offset.lerp(from.offset, to.offset, t)!,
                turn: from.turn + (to.turn - from.turn) * t,
                scale: from.scale + (to.scale - from.scale) * t,
              );
              depth = count - index;
            }
            cards.add((
              depth,
              Positioned(
                key: ValueKey(index),
                left: 40,
                top: 46,
                width: _cardWidth,
                height: _cardHeight,
                child: Transform.translate(
                  offset: place.offset,
                  child: Transform.rotate(
                    angle: place.turn * 2 * math.pi,
                    child: Transform.scale(
                      scale: place.scale,
                      child: FittedBox(child: AppIllustration(_order[index])),
                    ),
                  ),
                ),
              ),
            ));
          }
          cards.sort((a, b) => a.$1.compareTo(b.$1));
          return Stack(
            clipBehavior: Clip.none,
            children: [for (final card in cards) card.$2],
          );
        },
      ),
    );
  }
}

/// The server's steps for one policy, in order.
const _stageOrder = [
  'queued',
  'prescription_extraction',
  'policy_extraction',
  'validation',
  'rule_engine',
  'evidence_retrieval',
  'coverage_analysis',
  'report',
];

/// The step of the policy furthest behind, so the title never runs ahead of
/// what's still happening. Null while any policy hasn't reported a step yet
/// ("queued" is also what a missing step reads as), so the title falls back to
/// the job's own status.
String? _slowestStage(List<PolicyAnalysisResult> policies) {
  if (policies.any((policy) => !policy.isDone && policy.stage == 'queued')) return null;
  final steps = [
    for (final policy in policies)
      if (!policy.isDone && _stageOrder.contains(policy.stage)) _stageOrder.indexOf(policy.stage),
  ];
  if (steps.isEmpty) return null;
  return _stageOrder[steps.reduce(math.min)];
}

/// What the check is doing, in words people use: reading, comparing,
/// putting results together — not "extracting" or "rule engine".
String? _stageTitle(AppLocalizations l10n, String? stage, int policies) => switch (stage) {
  'prescription_extraction' => l10n.processingReadingPrescription,
  'policy_extraction' => l10n.processingReadingPolicy(policies),
  'validation' => l10n.processingMatchingDetails,
  'rule_engine' => l10n.processingCheckingRules,
  'evidence_retrieval' => l10n.processingFindingClauses,
  'coverage_analysis' => l10n.processingComparing(policies),
  'report' => l10n.processingPreparing,
  _ => null,
};
