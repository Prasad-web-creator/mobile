import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:claimsupport/core/config/app_config_provider.dart';
import 'package:claimsupport/core/design/widgets/app_buttons.dart';
import 'package:claimsupport/core/design/widgets/app_document_row.dart';
import 'package:claimsupport/core/design/widgets/home_background.dart';
import 'package:claimsupport/core/routing/app_back_dispatcher.dart';
import 'package:claimsupport/features/analysis/data/repositories/new_check_repository.dart';
import 'package:claimsupport/features/analysis/presentation/screens/check_processing_screen.dart';
import 'package:claimsupport/features/analysis/presentation/widgets/analysis_exit_guard.dart';
import 'package:claimsupport/features/analysis/presentation/widgets/clarification_dialog.dart';
import 'package:claimsupport/core/localization/localization.dart';
import 'package:claimsupport/features/analysis/presentation/screens/new_check_screen.dart';
import 'package:claimsupport/features/checks/presentation/check_completion_monitor.dart';
import 'package:claimsupport/features/policies/data/models/policy.dart';
import 'package:claimsupport/features/policies/data/models/policy_continuity.dart';
import 'package:claimsupport/features/prescriptions/data/models/prescription.dart';
import 'package:claimsupport/features/prescriptions/presentation/screens/typed_prescription_screen.dart';

DateTime _savedToday(int minute) {
  final today = DateTime.now();
  return DateTime(today.year, today.month, today.day, 15, minute);
}

final _treatment = Prescription.fromJson({
  'id': 'fixture-rx',
  'diagnosis': 'Example treatment',
  'patientName': 'Sample person with a long name',
  'visitDate': '2025-06-01',
  'createdAt': _savedToday(55),
  'gridFsFileId': 'fixture-file',
  'isManual': false,
  'extractedPrescriptionText': 'Text extracted from the uploaded prescription.',
});

final _policies = [
  Policy.fromJson({
    'id': 'fixture-policy',
    'policyName': 'Example Health Plan',
    'insuranceCompany': 'Example insurer',
    'status': 'Active',
  }),
  Policy.fromJson({
    'id': 'fixture-expired',
    'policyName': 'Previous Health Plan',
    'status': 'Expired',
  }),
];

class _FakeRepository implements NewCheckRepository {
  List<String>? startedWith;
  String jobStatus = 'extracting_documents';
  bool offline = false;
  bool cancelFails = false;
  Future<void>? startGate;
  final cancelledJobs = <String>[];
  final typed = <String>[];
  int createdJobs = 0;

  @override
  Future<String> createJob(String requestId) async {
    createdJobs++;
    return 'fixture-job';
  }

  @override
  Future<Prescription> saveTypedPrescription(String text) async {
    typed.add(text);
    return Prescription.fromJson({
      'id': 'typed-${typed.length}',
      'isManual': true,
      'extractedPrescriptionText': text,
      'createdAt': _savedToday(35),
    });
  }

  @override
  Future<Map<String, dynamic>> readJob(String jobId) async {
    if (offline) throw StateError('Fixture offline');
    return {
      'id': jobId,
      'status': jobStatus,
      'policyIds': ['fixture-policy'],
    };
  }

  @override
  Future<void> start(
    String jobId,
    String treatment,
    List<String> policies,
  ) async {
    startedWith = [jobId, treatment, ...policies];
    await startGate;
  }

  @override
  Future<void> cancelJob(String jobId) async {
    cancelledJobs.add(jobId);
    if (cancelFails) throw StateError('Fixture cancellation failed');
    jobStatus = 'cancelled';
  }

  /// Uploads wait for this (when set) or for their cancellation.
  Completer<void>? uploadGate;
  PolicyContinuityReading reading = PolicyContinuityReading.empty;
  final confirmed = <String>[];
  final confirmedAnswers = <PolicyContinuityAnswers>[];
  final discarded = <String>[];

  Future<void> _uploading(String record, CancelToken? token) async {
    await Future.any<Object?>([
      uploadGate?.future ?? Future<void>.value(),
      if (token != null) token.whenCancel,
    ]);
    if (token?.isCancelled ?? false) {
      // As the real repository does: a stopped upload deletes its record.
      discarded.add(record);
      throw DioException.requestCancelled(
        requestOptions: RequestOptions(path: '/upload'),
        reason: 'stopped',
      );
    }
  }

  @override
  Future<Prescription> uploadTreatment({
    required String jobId,
    required String filename,
    required List<int> bytes,
    ValueChanged<double>? onUploadProgress,
    CancelToken? cancelToken,
  }) async {
    await _uploading('rx-new', cancelToken);
    return Prescription.fromJson({
      'id': 'rx-new',
      'diagnosis': 'Uploaded treatment',
      'gridFsFileId': 'rx-file',
      'createdAt': _savedToday(40),
    });
  }

  @override
  Future<Policy> uploadPolicy({
    required String jobId,
    required String filename,
    required List<int> bytes,
    bool throwOnDuplicate = false,
    ValueChanged<double>? onUploadProgress,
    ValueChanged<PolicyContinuityReading>? onReading,
    CancelToken? cancelToken,
  }) async {
    await _uploading('policy-new', cancelToken);
    onReading?.call(reading);
    return Policy.fromJson({
      'id': 'policy-new',
      'policyName': 'Uploaded Health Plan',
      'status': 'Active',
    });
  }

  @override
  Future<Prescription?> findMatchingPrescriptionFile(String filename, int fileSize) async => null;

  @override
  Future<Policy?> findMatchingPolicyFile(String filename, int fileSize) async => null;

  @override
  Future<Policy?> findDuplicatePolicyByNumber(Policy candidate) async => null;

  @override
  Future<void> confirmPrescription(String prescriptionId) async => confirmed.add(prescriptionId);

  @override
  Future<void> confirmPolicy(String policyId, PolicyContinuityAnswers answers) async {
    confirmed.add(policyId);
    confirmedAnswers.add(answers);
  }

  @override
  Future<void> discardPrescription(String id) async => discarded.add(id);

  @override
  Future<void> discardPolicy(String id) async => discarded.add(id);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeMonitor extends CheckCompletionMonitor {
  String? tracked;
  String? viewed;
  String? acknowledged;

  @override
  int build() => 0;

  @override
  void track(String jobId) => tracked = jobId;

  @override
  void setProcessingView(String jobId, bool visible) =>
      viewed = visible ? jobId : null;

  @override
  void acknowledge(String jobId) => acknowledged = jobId;
}

Future<GoRouter> _app(
  WidgetTester tester, {
  required _FakeRepository repository,
  required _FakeMonitor monitor,
  required Brightness brightness,
  bool empty = false,
}) async {
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final root = BackRouteObserver();
  final shell = BackRouteObserver();
  final router = GoRouter(
    initialLocation: '/dashboard',
    observers: [root],
    routes: [
      ShellRoute(
        observers: [shell],
        notifyRootObserver: false,
        builder: (_, _, child) => child,
        routes: [
          GoRoute(
            path: '/dashboard',
            builder: (_, _) => const Scaffold(body: Text('Dashboard')),
          ),
          GoRoute(
            path: '/check/new',
            onExit: confirmAnalysisRouteExit,
            builder: (_, _) => const NewCheckScreen(),
          ),
          GoRoute(
            path: '/prescriptions/type',
            builder: (_, _) => const TypedPrescriptionScreen(),
          ),
          GoRoute(
            path: '/check/processing/:jobId',
            onExit: confirmAnalysisRouteExit,
            builder: (_, state) =>
                CheckProcessingScreen(jobId: state.pathParameters['jobId']!),
          ),
          GoRoute(
            path: '/reports',
            builder: (_, _) => const Scaffold(body: Text('History')),
          ),
          GoRoute(
            path: '/checks/:id',
            builder: (_, _) => const Scaffold(body: Text('Check details')),
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appConfigProvider.overrideWith((_) async => AppRuntimeConfig.defaults),
        checkTreatmentsProvider.overrideWith(
          (_) async => empty ? [] : [_treatment],
        ),
        checkPoliciesProvider.overrideWith((_) async => empty ? [] : _policies),
        newCheckRepositoryProvider.overrideWithValue(repository),
        checkCompletionMonitorProvider.overrideWith(() => monitor),
      ],
      child: Consumer(
        builder: (_, ref, child) {
          ref.watch(checkCompletionMonitorProvider.notifier);
          return child!;
        },
        child: MaterialApp.router(
          debugShowCheckedModeBanner: false,
          routerConfig: RouterConfig<RouteMatchList>(
            routeInformationProvider: router.routeInformationProvider,
            routeInformationParser: router.routeInformationParser,
            routerDelegate: router.routerDelegate,
            backButtonDispatcher: AppBackDispatcher(
              router,
              root: root,
              shell: shell,
              homePath: '/dashboard',
            ),
          ),
          theme: ThemeData(brightness: brightness),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: true,
              textScaler: const TextScaler.linear(1.3),
              padding: const EdgeInsets.only(top: 26, bottom: 12),
            ),
            child: child!,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

Finder _button(String label) => find.widgetWithText(AppButton, label);

const _filePicker = MethodChannel('miguelruivo.flutter.plugins.filepicker');

/// A real file for the picker to return: the app reads its size from disk.
late final File _pickedFile;

/// The next "Upload file" picks [name].
void _pickFile(WidgetTester tester, String name) {
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
    _filePicker,
    (_) async => [
      {
        'name': name,
        'path': _pickedFile.path,
        'bytes': Uint8List.fromList(const [1, 2, 3]),
        'size': 3,
      },
    ],
  );
  addTearDown(() => messenger.setMockMethodCallHandler(_filePicker, null));
}

/// Taps Add new → Upload file → consent. The upload is then in progress (its
/// reading bar animates, so frames are pumped rather than settled).
Future<void> _startUpload(WidgetTester tester, String name) async {
  _pickFile(tester, name);
  await tester.tap(_row('Add new'));
  await tester.pumpAndSettle();
  await tester.tap(_row('Upload file'));
  await tester.pump();
  // Let the real file read (its size) finish.
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
  await tester.pumpAndSettle();
  await tester.tap(_button('Accept and continue'));
  await _frames(tester);
}

/// Pumps frames, letting real file reads (the picked file) finish between them.
Future<void> _frames(WidgetTester tester, [int count = 6]) async {
  for (var i = 0; i < count; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 300));
  }
}
Finder _row(String label) => find.byWidgetPredicate(
  (widget) => widget is AppDocumentRow && widget.title == label,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    for (final (family, files) in <(String, List<String>)>[
      (
        'Geist',
        ['Geist-Regular', 'Geist-Medium', 'Geist-SemiBold', 'Geist-Bold'],
      ),
      ('PhosphorRegular', ['phosphor/Phosphor']),
    ]) {
      final font = FontLoader(family);
      for (final name in files) {
        font.addFont(rootBundle.load('assets/fonts/$name.ttf'));
      }
      await font.load();
    }
    final folder = await Directory.systemTemp.createTemp('check-upload');
    _pickedFile = await File('${folder.path}/picked.pdf').writeAsBytes(const [1, 2, 3]);
    addTearDown(() async {
      try {
        await folder.delete(recursive: true);
      } on FileSystemException {
        // Windows may still hold the file briefly; it is only a temp file.
      }
    });
  });

  testWidgets(
    'verification shows the policy choices and submits the original answer',
    (tester) async {
      Map<String, dynamic>? answers;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ClarificationDialog(
              clarificationData: {
                'questions': [
                  {
                    'id': 'verify_refractive_error',
                    'title': 'Eye power',
                    'question': 'What is the eye power being corrected?',
                    'type': 'single_choice',
                    'required': true,
                    'options': [
                      'Less than 8.5 dioptres',
                      '8.5 dioptres or more',
                      "Don't know",
                    ],
                    'optionStatuses': {
                      'Less than 8.5 dioptres': 'Not Covered',
                      '8.5 dioptres or more': 'Covered',
                      "Don't know": 'Needs Verification',
                    },
                  },
                ],
              },
              onSubmit: (value) => answers = value,
              onCancel: () {},
            ),
          ),
        ),
      );
      // Options read as plain answers, without the result each leads to.
      expect(find.text('Less than 8.5 dioptres'), findsOneWidget);
      expect(find.text('8.5 dioptres or more'), findsOneWidget);
      expect(find.textContaining(' · '), findsNothing);
      final unknown = find.text("Don't know");
      expect(unknown, findsOneWidget);
      await tester.tap(unknown);
      await tester.pump();
      await tester.tap(find.text('Submit Answers'));
      expect(answers, {'verify_refractive_error': "Don't know"});
    },
  );

  testWidgets(
    'Tamil clarification recovers cached Annexure I labels and submits the unchanged value',
    (tester) async {
      tester.view.physicalSize = const Size(320, 560);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Map<String, dynamic>? answers;
      const options = [
        'Yes, contains items from Annexure I',
        'No, all are integral surgical consumables / package items',
        "Don't know / Need itemised breakdown",
      ];
      final l10n = lookupAppLocalizations(const Locale('ta'));
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ta'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: ClarificationDialog(
              contextLabel: 'Prakriti Family Health Secure',
              clarificationData: {
                'questions': [
                  {
                    'id': 'annexure',
                    'question': 'Which items are on the bill?',
                    'title': 'Surgical consumables',
                    'type': 'single_choice',
                    'options': options,
                    'required': true,
                  },
                ],
              },
              onSubmit: (value) => answers = value,
              onCancel: () {},
            ),
          ),
        ),
      );
      final firstOption = find.text(l10n.analysisAnnexureItemsYes);
      expect(find.textContaining('contains items from Annexure'), findsNothing);
      expect(
        find.textContaining(
          l10n.analysisAnnexureItemsQuestion.split('?').first,
        ),
        findsWidgets,
      );
      await tester.ensureVisible(firstOption);
      await tester.tap(firstOption);
      await tester.pumpAndSettle();
      final submit = find.text(l10n.analysisSubmitAnswers);
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      expect(tester.takeException(), isNull);
      expect(answers, {'annexure': options.first});
    },
  );

  for (final brightness in Brightness.values) {
    testWidgets(
      'new check keeps selection and handles expiry in ${brightness.name}',
      (tester) async {
        final repo = _FakeRepository();
        final monitor = _FakeMonitor();
        final router = await _app(
          tester,
          repository: repo,
          monitor: monitor,
          brightness: brightness,
        );
        router.push('/check/new');
        await tester.pumpAndSettle();
        expect(find.text('Select prescription'), findsOneWidget);
        expect(tester.widget<AppButton>(_button('Continue')).onPressed, isNull);
        expect(
          tester.getTopLeft(_row('Add new')).dy,
          lessThan(tester.getTopLeft(_row('Example treatment')).dy),
        );
        expect(find.byType(HomeBackground), findsNothing);
        expect(find.text('Today, 3:55 PM').hitTestable(), findsOneWidget);
        await tester.pump();
        await tester.tap(_row('Example treatment'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<AppDocumentRow>(_row('Example treatment')).selected,
          isTrue,
        );
        await tester.tap(_button('Continue'));
        await tester.pumpAndSettle();
        expect(find.text('Select policies'), findsOneWidget);
        expect(
          tester.widget<AppDocumentRow>(_row('Previous Health Plan')).onTap,
          isNull,
        );
        expect(
          tester.widget<AppDocumentRow>(_row('Example Health Plan')).selected,
          isFalse,
        );
        expect(
          tester.widget<AppButton>(_button('Check 0 policies')).onPressed,
          isNull,
        );
        expect(
          tester.getTopLeft(_row('Add new')).dy,
          lessThan(tester.getTopLeft(_row('Example Health Plan')).dy),
        );

        await tester.tap(_row('Example Health Plan'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<AppButton>(_button('Check 1 policy')).onPressed,
          isNotNull,
        );
        await tester.tap(find.bySemanticsLabel('Back to treatment'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<AppDocumentRow>(_row('Example treatment')).selected,
          isTrue,
        );
        await tester.tap(_button('Continue'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<AppDocumentRow>(_row('Example Health Plan')).selected,
          isTrue,
        );
        await tester.tap(_row('Example Health Plan'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<AppDocumentRow>(_row('Example Health Plan')).selected,
          isFalse,
        );
        expect(
          tester.widget<AppButton>(_button('Check 0 policies')).onPressed,
          isNull,
        );
        await tester.tap(_row('Example Health Plan'));
        await tester.pumpAndSettle();
        await tester.tap(_button('Check 1 policy'));
        await tester.pumpAndSettle();
        expect(find.text('Before we begin'), findsNothing);

        expect(repo.startedWith, [
          'fixture-job',
          'fixture-rx',
          'fixture-policy',
        ]);
        expect(monitor.tracked, 'fixture-job');
        expect(monitor.viewed, 'fixture-job');
        expect(find.text('Reading your documents…'), findsOneWidget);

        repo.jobStatus = 'analyzing';
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
        expect(find.text('Checking your policies…'), findsOneWidget);

        repo.offline = true;
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
        expect(
          find.text("Couldn't refresh. Your check can keep running."),
          findsOneWidget,
        );
        repo.offline = false;
        repo.jobStatus = 'failed';
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
        expect(find.text("Couldn't finish this check"), findsOneWidget);
        await tester.tap(find.bySemanticsLabel('Close'));
        await tester.pumpAndSettle();
        expect(find.text('Dashboard'), findsOneWidget);
        expect(monitor.viewed, isNull);
      },
    );

    testWidgets(
      'empty check always offers an inline add sheet in ${brightness.name}',
      (tester) async {
        final router = await _app(
          tester,
          repository: _FakeRepository(),
          monitor: _FakeMonitor(),
          brightness: brightness,
          empty: true,
        );
        router.push('/check/new');
        await tester.pumpAndSettle();
        expect(find.text('Select prescription'), findsOneWidget);
        await tester.tap(_row('Add new'));
        await tester.pumpAndSettle();
        expect(_row('Scan'), findsOneWidget);
        expect(_row('Upload file'), findsOneWidget);
        expect(_row('Photos'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(_row('Add new'), findsOneWidget);
      },
    );
  }

  testWidgets('a visible check opens details when the durable job finishes', (
    tester,
  ) async {
    final repo = _FakeRepository();
    final monitor = _FakeMonitor();
    final router = await _app(
      tester,
      repository: repo,
      monitor: monitor,
      brightness: Brightness.light,
    );
    router.push('/check/processing/fixture-job');
    await tester.pumpAndSettle();
    expect(find.text('Reading your documents…'), findsOneWidget);
    expect(monitor.tracked, 'fixture-job');

    repo.jobStatus = 'completed';
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Check details'), findsOneWidget);
    expect(monitor.acknowledged, 'fixture-job');
    expect(monitor.viewed, isNull);
  });

  testWidgets(
    'back and tab navigation ask before leaving and keep the check running',
    (tester) async {
      final repo = _FakeRepository()..jobStatus = 'analyzing';
      final monitor = _FakeMonitor();
      final router = await _app(
        tester,
        repository: repo,
        monitor: monitor,
        brightness: Brightness.dark,
      );
      router.push('/check/processing/fixture-job');
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Leave this screen?'), findsOneWidget);
      expect(
        find.text(
          "Your check will keep running in the background. We'll notify you when the result is ready.",
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Stay'));
      await tester.pumpAndSettle();
      expect(find.byType(CheckProcessingScreen), findsOneWidget);

      router.go('/reports');
      await tester.pumpAndSettle();
      expect(find.text('Leave this screen?'), findsOneWidget);
      await tester.tap(find.text('Leave'));
      await tester.pumpAndSettle();
      expect(find.text('History'), findsOneWidget);
      // Never stopped: it finishes in the background and the monitor notifies.
      expect(repo.cancelledJobs, isEmpty);
      expect(monitor.tracked, 'fixture-job');
      expect(monitor.acknowledged, isNull);
    },
  );

  testWidgets(
    'returning from the background resumes the check without asking',
    (tester) async {
      final repo = _FakeRepository();
      final router = await _app(
        tester,
        repository: repo,
        monitor: _FakeMonitor(),
        brightness: Brightness.light,
      );
      router.push('/check/processing/fixture-job');
      await tester.pumpAndSettle();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Leave this screen?'), findsNothing);
      expect(find.byType(CheckProcessingScreen), findsOneWidget);
      expect(repo.cancelledJobs, isEmpty);
    },
  );

  testWidgets('Android back goes to Home and a second back closes the app', (
    tester,
  ) async {
    var closes = 0;
    final platform =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    platform.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.pop') closes++;
      return null;
    });
    addTearDown(
      () => platform.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    final router = await _app(
      tester,
      repository: _FakeRepository(),
      monitor: _FakeMonitor(),
      brightness: Brightness.light,
    );
    router.go('/reports');
    await tester.pumpAndSettle();
    router.push('/checks/sample');
    await tester.pumpAndSettle();
    expect(find.text('Check details'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Dashboard'), findsOneWidget);
    expect(closes, 0);
    await tester.binding.handlePopRoute();
    expect(closes, 1);
  });

  testWidgets(
    'Android back while a check starts leaves it running in the background',
    (tester) async {
      final start = Completer<void>();
      final repo = _FakeRepository()..startGate = start.future;
      final monitor = _FakeMonitor();
      final router = await _app(
        tester,
        repository: repo,
        monitor: monitor,
        brightness: Brightness.light,
      );
      router.push('/check/new');
      await tester.pumpAndSettle();
      await tester.tap(_row('Example treatment'));
      await tester.pumpAndSettle();
      await tester.tap(_button('Continue'));
      await tester.pumpAndSettle();
      await tester.tap(_row('Example Health Plan'));
      await tester.pumpAndSettle();
      await tester.tap(_button('Check 1 policy'));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(repo.startedWith, isNotNull);

      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(find.text('Leave this screen?'), findsOneWidget);
      // Let the confirmation sheet finish opening.
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Leave'));
      start.complete();
      await tester.pumpAndSettle();
      expect(repo.cancelledJobs, isEmpty);
      expect(monitor.tracked, 'fixture-job');
      expect(find.text('Dashboard'), findsOneWidget);
    },
  );

  group('interrupted uploads are not saved', () {
    testWidgets('back asks, and Keep uploading saves the prescription', (
      tester,
    ) async {
      final gate = Completer<void>();
      final repo = _FakeRepository()..uploadGate = gate;
      final router = await _app(
        tester,
        repository: repo,
        monitor: _FakeMonitor(),
        brightness: Brightness.light,
      );
      router.push('/check/new');
      await tester.pumpAndSettle();
      await _startUpload(tester, 'treatment.pdf');

      await tester.binding.handlePopRoute();
      await _frames(tester, 2);
      expect(find.text('Stop uploading?'), findsOneWidget);
      expect(
        find.text(
          "This document is still being uploaded and checked. If you stop now, it won't be saved.",
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Keep uploading'));
      await _frames(tester, 2);
      expect(find.byType(NewCheckScreen), findsOneWidget);

      gate.complete();
      await _frames(tester, 8);
      expect(repo.confirmed, ['rx-new']);
      expect(repo.discarded, isEmpty);
      expect(_row('Uploaded treatment'), findsOneWidget);
    });

    testWidgets('Stop & discard leaves and saves nothing', (tester) async {
      final repo = _FakeRepository()..uploadGate = Completer<void>();
      final router = await _app(
        tester,
        repository: repo,
        monitor: _FakeMonitor(),
        brightness: Brightness.dark,
      );
      router.push('/check/new');
      await tester.pumpAndSettle();
      await _startUpload(tester, 'treatment.pdf');

      await tester.binding.handlePopRoute();
      await _frames(tester, 2);
      await tester.tap(find.text('Stop & discard'));
      await _frames(tester, 4);
      expect(find.text('Dashboard'), findsOneWidget);
      expect(repo.discarded, ['rx-new']);
      expect(repo.confirmed, isEmpty);
    });

    testWidgets('a route change mid-upload asks the same question', (
      tester,
    ) async {
      final repo = _FakeRepository()..uploadGate = Completer<void>();
      final router = await _app(
        tester,
        repository: repo,
        monitor: _FakeMonitor(),
        brightness: Brightness.light,
      );
      router.push('/check/new');
      await tester.pumpAndSettle();
      await _startUpload(tester, 'treatment.pdf');

      router.go('/reports');
      await _frames(tester, 2);
      expect(find.text('Stop uploading?'), findsOneWidget);
      await tester.tap(find.text('Stop & discard'));
      await _frames(tester, 4);
      expect(find.text('History'), findsOneWidget);
      expect(repo.discarded, ['rx-new']);
      expect(repo.confirmed, isEmpty);
    });

    testWidgets('a policy is saved only after its questions are answered', (
      tester,
    ) async {
      final repo = _FakeRepository();
      final router = await _app(
        tester,
        repository: repo,
        monitor: _FakeMonitor(),
        brightness: Brightness.light,
      );
      router.push('/check/new');
      await tester.pumpAndSettle();
      await tester.tap(_row('Example treatment'));
      await tester.pumpAndSettle();
      await tester.tap(_button('Continue'));
      await tester.pumpAndSettle();
      await _startUpload(tester, 'policy.pdf');
      await _frames(tester, 6);
      expect(find.text('Policy type'), findsWidgets);

      // Closing the questions asks; answering again keeps the policy pending.
      await tester.binding.handlePopRoute();
      await _frames(tester, 2);
      expect(find.text('Stop adding this policy?'), findsOneWidget);
      expect(
        find.text(
          "A policy is saved only after you answer all its questions. If you stop now, it won't be saved.",
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Answer questions'));
      await _frames(tester, 2);
      expect(find.text('Policy type'), findsWidgets);
      expect(repo.confirmed, isEmpty);

      await tester.binding.handlePopRoute();
      await _frames(tester, 2);
      await tester.tap(find.text('Stop & discard'));
      await _frames(tester, 4);
      expect(repo.discarded, ['policy-new']);
      expect(repo.confirmed, isEmpty);
      expect(find.text('The policy was not saved.'), findsOneWidget);
      expect(_row('Uploaded Health Plan'), findsNothing);
      expect(find.byType(NewCheckScreen), findsOneWidget);
    });

    testWidgets('a policy whose document answers everything is saved', (
      tester,
    ) async {
      final repo = _FakeRepository()
        ..reading = PolicyContinuityReading(
          isRenewal: false,
          startDate: DateTime(2025, 4, 1),
        );
      final router = await _app(
        tester,
        repository: repo,
        monitor: _FakeMonitor(),
        brightness: Brightness.dark,
      );
      router.push('/check/new');
      await tester.pumpAndSettle();
      await tester.tap(_row('Example treatment'));
      await tester.pumpAndSettle();
      await tester.tap(_button('Continue'));
      await tester.pumpAndSettle();
      await _startUpload(tester, 'policy.pdf');
      await _frames(tester, 6);

      expect(find.text('Policy type'), findsNothing);
      expect(repo.confirmed, ['policy-new']);
      expect(repo.confirmedAnswers.single.isRenewal, isFalse);
      expect(repo.confirmedAnswers.single.startDate, DateTime(2025, 4, 1));
      expect(_row('Uploaded Health Plan'), findsOneWidget);
    });
  });

  for (final brightness in Brightness.values) {
    testWidgets('typed prescriptions save directly in ${brightness.name}', (
      tester,
    ) async {
      final repo = _FakeRepository();
      final router = await _app(
        tester,
        repository: repo,
        monitor: _FakeMonitor(),
        brightness: brightness,
      );
      router.push('/check/new');
      await tester.pumpAndSettle();
      expect(find.textContaining('For Sample person'), findsOneWidget);
      expect(find.textContaining('Typed by you'), findsNothing);
      for (final treatment in ['Fever', 'Kidney stone']) {
        await tester.tap(_row('Add new'));
        await tester.pumpAndSettle();
        await tester.tap(_row('Type it in'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<AppButton>(_button('Save prescription')).onPressed,
          isNull,
        );
        expect(find.text('Examples'), findsNothing);
        expect(find.byType(ActionChip), findsNothing);
        await tester.enterText(find.byType(TextField), treatment);
        await tester.pumpAndSettle();
        await tester.tap(_button('Save prescription'));
        await tester.pumpAndSettle();
        expect(find.text('Before we begin'), findsNothing);
        expect(tester.widget<AppDocumentRow>(_row(treatment)).selected, isTrue);
        expect(find.text('Typed by you'), findsWidgets);
        expect(
          find
              .descendant(
                of: _row(treatment),
                matching: find.text('Today, 3:35 PM'),
              )
              .hitTestable(),
          findsOneWidget,
        );
      }
      expect(repo.typed, ['Fever', 'Kidney stone']);
      expect(repo.createdJobs, 0);
    });
  }

  test('policy numbers are normalized without merging missing identifiers', () {
    expect(
      NewCheckRepository.normalizePolicyNumber(' abc - 123 / d '),
      'ABC123D',
    );
    expect(NewCheckRepository.normalizePolicyNumber('N/A'), isEmpty);
    expect(NewCheckRepository.normalizePolicyNumber(null), isEmpty);
  });
}
