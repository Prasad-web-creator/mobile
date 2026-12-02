import 'package:claimsupport/core/localization/localization.dart';
import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import 'package:claimsupport/core/config/app_config_provider.dart';
import 'package:claimsupport/core/design/app_icons.dart';
import 'package:claimsupport/core/design/design.dart';
import 'package:claimsupport/core/services/admob_service.dart';
import 'package:claimsupport/core/design/widgets/app_buttons.dart';
import 'package:claimsupport/core/design/widgets/app_document_row.dart';
import 'package:claimsupport/core/design/widgets/app_sections.dart';
import 'package:claimsupport/core/design/widgets/app_sheet_content.dart';
import 'package:claimsupport/core/design/widgets/app_shells.dart';
import 'package:claimsupport/core/design/widgets/document_card.dart';
import 'package:claimsupport/features/analysis/data/repositories/new_check_repository.dart';
import 'package:claimsupport/features/analysis/presentation/widgets/analysis_exit_guard.dart';
import 'package:claimsupport/features/analysis/presentation/widgets/document_consent.dart';
import 'package:claimsupport/features/analysis/presentation/widgets/policy_details_questions.dart';
import 'package:claimsupport/features/checks/presentation/check_completion_monitor.dart';
import 'package:claimsupport/features/dashboard/presentation/controllers/dashboard_controller.dart';
import 'package:claimsupport/features/documents/presentation/document_summary.dart';
import 'package:claimsupport/features/policies/data/models/policy.dart';
import 'package:claimsupport/features/policies/data/models/policy_continuity.dart';
import 'package:claimsupport/features/policies/presentation/controllers/policy_controller.dart';
import 'package:claimsupport/features/prescriptions/data/models/prescription.dart';
import 'package:claimsupport/features/prescriptions/presentation/controllers/prescription_controller.dart';

enum _DocumentSource { camera, file, photos, typed }

/// An upload the person stopped (or left), or whose policy questions they
/// declined: nothing of that document is saved.
class _UploadStopped implements Exception {
  const _UploadStopped({this.policy = false});

  final bool policy;
}

class NewCheckScreen extends ConsumerStatefulWidget {
  const NewCheckScreen({
    super.key,
    this.addPrescriptionOnly = false,
    this.initialPrescriptionId,
    this.initialPolicyIds = const {},
  });

  final bool addPrescriptionOnly;
  final String? initialPrescriptionId;
  final Set<String> initialPolicyIds;

  @override
  ConsumerState<NewCheckScreen> createState() => _NewCheckScreenState();
}

class _NewCheckScreenState extends ConsumerState<NewCheckScreen> {
  final _imagePicker = ImagePicker();
  late final VoidCallback _removeExitGuard;
  Future<bool>? _startExit;
  String? _startingJobId;

  /// The person left while the check was starting: it runs in the background
  /// and this screen no longer opens its progress.
  bool _leftWhileStarting = false;

  /// The documents being added, from upload until each is saved for good (read
  /// as valid and, for a policy, every question answered). Several policies
  /// upload and are read at the same time. Leaving meanwhile asks first;
  /// stopping cancels them all and nothing of them is saved.
  final _uploads = <CancelToken>{};

  /// Questions and confirmations raised by uploads running side by side are
  /// shown one after another, never stacked.
  Future<void> _prompts = Future.value();
  Future<bool>? _stopUploadRequest;
  String _requestId = _newRequestId();
  String? _jobId;
  Prescription? _treatment;
  final _newTreatments = <String, Prescription>{};
  final _newPolicies = <String, Policy>{};

  /// What each newly added policy's document says about new / renewed, until
  /// the policy-details questions are asked.
  final _readings = <String, PolicyContinuityReading>{};
  late Set<String> _policyIds = widget.initialPolicyIds;
  bool _choosePolicies = false;
  bool _busy = false;
  bool _starting = false;
  /// One reading card per document being added, in the order they started.
  final _incomings = <_Incoming>[];
  String? _message;
  bool _isError = false;

  @override
  void initState() {
    super.initState();
    _removeExitGuard = registerAnalysisExitGuard(
      ref,
      '/check/new',
      _confirmExit,
    );
    // Ready by the time the check starts, so it never holds up the progress.
    AdMobInterstitial.preload();
    if (widget.addPrescriptionOnly) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        await _addDocument(
          ref.read(appConfigProvider).value ?? AppRuntimeConfig.defaults,
        );
        if (mounted && !_isError) context.pop();
      });
    }
  }

  @override
  void dispose() {
    _removeExitGuard();
    for (final incoming in _incomings) {
      incoming.dispose();
    }
    super.dispose();
  }

  /// Shows a document being added as a card at the top of Saved. Its bar
  /// follows the upload, then eases on while the server reads the document,
  /// slowing as it nears the end so it never claims to be done early.
  _Incoming _startIncoming(String title) {
    final incoming = _Incoming(title);
    setState(() => _incomings.add(incoming));
    incoming.timer = Timer.periodic(const Duration(milliseconds: 120), (_) {
      final now = incoming.progress.value;
      incoming.progress.value = incoming.uploaded < 1
          ? max(now, 0.04 + 0.26 * incoming.uploaded)
          : now + (0.92 - now) * 0.012;
    });
    return incoming;
  }

  /// Fills the bar, turns the card into the saved document, then hands over to
  /// the ordinary row in the same place.
  Future<void> _finishIncoming(_Incoming incoming, String? id) async {
    incoming.timer?.cancel();
    if (id == null) {
      _removeIncoming(incoming);
      return;
    }
    incoming.progress.value = 1;
    await Future<void>.delayed(const Duration(milliseconds: 480));
    if (!mounted || !_incomings.contains(incoming)) return;
    setState(() => incoming.id = id);
    await Future<void>.delayed(const Duration(milliseconds: 700));
    _removeIncoming(incoming);
  }

  void _removeIncoming(_Incoming incoming) {
    incoming.timer?.cancel();
    if (!_incomings.contains(incoming)) return;
    if (mounted) {
      setState(() => _incomings.remove(incoming));
    } else {
      _incomings.remove(incoming);
    }
    // The notifier may still be listened to for this frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => incoming.dispose());
  }

  /// Runs [task] after any question or confirmation already showing, so
  /// uploads finishing together ask one thing at a time.
  Future<T> _serial<T>(Future<T> Function() task) {
    final result = _prompts.then((_) => task());
    _prompts = result.then((_) {}, onError: (_) {});
    return result;
  }

  /// Every way out of this screen (back, close, a route change) asks first
  /// while a document is uploading or a check is starting.
  Future<bool> _confirmExit() {
    if (_uploads.isNotEmpty) return _confirmStopUpload();
    if (_startingJobId == null) return Future.value(true);
    // The check keeps starting and then runs in the background; [_start]
    // tracks it so the person is notified.
    return _startExit ??= confirmLeavingAnalysis(context)
        .then((leave) {
          // Asked once: the rest of this exit goes through without asking.
          if (leave) {
            _startingJobId = null;
            _leftWhileStarting = true;
          }
          return leave;
        })
        .whenComplete(() => _startExit = null);
  }

  /// True when the person chose to stop the uploads (they are cancelled and
  /// nothing of them is saved), false to keep uploading.
  Future<bool> _confirmStopUpload() {
    if (_uploads.isEmpty) return Future.value(true);
    return _stopUploadRequest ??= confirmStoppingUpload(context)
        .then((stop) {
          if (stop) {
            for (final upload in _uploads.toList()) {
              upload.cancel();
            }
            if (mounted) setState(_uploads.clear);
          }
          return stop;
        })
        .whenComplete(() => _stopUploadRequest = null);
  }

  /// Whether [upload] should still be saved: waits for an open "Stop
  /// uploading?" question first, so a stop chosen there always wins.
  Future<bool> _stillWanted(CancelToken upload) async {
    final pending = _stopUploadRequest;
    if (pending != null) await pending;
    return mounted && !upload.isCancelled;
  }

  CancelToken _beginUpload() {
    final upload = CancelToken();
    setState(() => _uploads.add(upload));
    return upload;
  }

  void _endUpload(CancelToken? upload) {
    if (upload == null || !_uploads.contains(upload)) return;
    if (mounted) {
      setState(() => _uploads.remove(upload));
    } else {
      _uploads.remove(upload);
    }
  }

  static String _newRequestId() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/dashboard');
    }
  }

  void _showMessage(String message, {required bool error}) {
    if (mounted) {
      setState(() {
        _message = message;
        _isError = error;
      });
    }
  }

  void _resetJob() {
    _jobId = null;
    _requestId = _newRequestId();
  }

  Future<String> _ensureJob(NewCheckRepository repository) async =>
      _jobId ??= await repository.createJob(_requestId);

  static bool _isJobExpired(Object error) =>
      error is DioException &&
      const {403, 404, 410}.contains(error.response?.statusCode);

  /// Policy files can be picked several at a time (up to the check's policy
  /// limit), as in the app before the redesign; everything else is one file.
  Future<List<XFile>> _pickDocuments(_DocumentSource source, int limit) async {
    if (source == _DocumentSource.file) {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowMultiple: _choosePolicies,
        allowedExtensions: [
          'pdf',
          'jpg',
          'jpeg',
          'png',
          if (_choosePolicies) 'docx',
        ],
      );
      final files = picked?.xFiles ?? const <XFile>[];
      return files.take(_choosePolicies ? limit : 1).toList();
    }
    final image = await _imagePicker.pickImage(
      source: source == _DocumentSource.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      imageQuality: 95,
      requestFullMetadata: false,
    );
    return [?image];
  }

  Future<bool?> _confirmDuplicateFile(
    String filename, {
    required bool isPolicy,
  }) => AppSheet.show<bool>(
    context: context,
    title: context.l10n.analysisAlreadySaved,
    bodyBuilder: (ctx) => AppSheetList(
      rows: [
        Text(
          isPolicy
              ? ctx.l10n.analysisPolicyFileDuplicate(filename)
              : ctx.l10n.analysisPrescriptionFileDuplicate(filename),
          style: AppTextStyles.bodyStrong.copyWith(
            color: ctx.colors.textPrimary,
          ),
        ),
        AppButton(
          label: context.l10n.analysisUseSaved,
          onPressed: () => Navigator.of(ctx).pop(false),
        ),
        AppButton(
          label: context.l10n.analysisSaveCopy,
          style: AppButtonStyle.secondary,
          onPressed: () => Navigator.of(ctx).pop(true),
        ),
      ],
    ),
  );

  Future<bool?> _confirmDuplicatePolicyNumber(
    Policy candidate,
    Policy existing,
  ) {
    final existingName = DocumentSummary.policy(existing).title;
    final numLabel = candidate.policyNumber.trim();
    return AppSheet.show<bool>(
      context: context,
      title: context.l10n.analysisPolicyAlreadySaved,
      bodyBuilder: (ctx) => AppSheetList(
        rows: [
          Text(
            ctx.l10n.analysisPolicyNameDuplicate(
              numLabel.isNotEmpty ? '$existingName ($numLabel)' : existingName,
            ),
            style: AppTextStyles.bodyStrong.copyWith(
              color: ctx.colors.textPrimary,
            ),
          ),
          AppButton(
            label: context.l10n.analysisUseSavedPolicy,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
          AppButton(
            label: context.l10n.analysisSaveAnyway,
            style: AppButtonStyle.secondary,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
  }

  Future<bool?> _confirmWrongDocumentType({required String detectedType}) {
    final isDetectedPolicy = detectedType == 'policy';
    return AppSheet.show<bool>(
      context: context,
      title: isDetectedPolicy
          ? context.l10n.analysisLooksPolicy
          : context.l10n.analysisLooksPrescription,
      bodyBuilder: (ctx) => AppSheetConfirmation(
        message: isDetectedPolicy
            ? context.l10n.analysisSaveMisplacedPolicy
            : context.l10n.analysisSaveMisplacedPrescription,
        actionLabel: isDetectedPolicy
            ? context.l10n.analysisSaveToPolicies
            : context.l10n.analysisSaveToPrescriptions,
        onConfirm: () => Navigator.of(ctx).pop(true),
        onCancel: () => Navigator.of(ctx).pop(false),
      ),
    );
  }

  Future<String?> _savePolicyRecord(
    NewCheckRepository repository,
    String jobId,
    String filename,
    List<int> bytes,
    CancelToken upload,
    ValueChanged<double> onProgress,
  ) async {
    var reading = PolicyContinuityReading.empty;
    final policy = await repository.uploadPolicy(
      jobId: jobId,
      filename: filename,
      bytes: bytes,
      onUploadProgress: onProgress,
      onReading: (value) => reading = value,
      cancelToken: upload,
    );
    if (!await _stillWanted(upload)) {
      await repository.discardPolicy(policy.id);
      throw const _UploadStopped();
    }
    _readings[policy.id] = reading;
    final existing = await repository.findDuplicatePolicyByNumber(policy);
    if (!await _stillWanted(upload)) {
      _readings.remove(policy.id);
      await repository.discardPolicy(policy.id);
      throw const _UploadStopped();
    }
    if (existing != null) {
      final keepNew = await _serial(() => _confirmDuplicatePolicyNumber(policy, existing));
      if (!mounted) return null;
      if (keepNew != true) {
        _readings.remove(policy.id);
        await repository.discardPolicy(policy.id);
        if (!mounted) return null;
        setState(() {
          _newPolicies[existing.id] = existing;
        });
        _showMessage(context.l10n.analysisKeptSavedPolicy, error: false);
        return null;
      }
    }
    setState(() {
      _newPolicies[policy.id] = policy;
    });
    ref.invalidate(checkPoliciesProvider);
    ref.invalidate(policiesProvider);
    return policy.id;
  }

  /// Asks a newly added policy's new / renewed questions (only what its
  /// document doesn't state), then saves the policy for good with the answers,
  /// so waiting periods count from the right date. The policy is saved only
  /// once every question is answered: closing the questions asks whether to
  /// stop, and stopping (or leaving) discards it.
  Future<void> _completePolicyDetails(
    String policyId,
    NewCheckRepository repository,
    CancelToken upload,
  ) async {
    final reading = _readings.remove(policyId) ?? PolicyContinuityReading.empty;
    final policy = _newPolicies[policyId];
    while (policy != null && await _stillWanted(upload)) {
      if (!mounted) break;
      final answers = await askPolicyDetails(
        context,
        reading,
        policyName: DocumentSummary.policy(policy).title,
      );
      if (!await _stillWanted(upload)) break;
      if (answers != null) {
        try {
          await repository.confirmPolicy(policyId, answers);
        } catch (_) {
          _dropNewPolicy(policyId);
          await repository.discardPolicy(policyId);
          if (mounted) {
            _showMessage(context.l10n.sharedConfirmPolicyFailed, error: true);
          }
          return;
        }
        if (mounted) ref.invalidate(checkPoliciesProvider);
        return;
      }
      if (!mounted || await confirmStoppingPolicyDetails(context)) break;
    }
    _dropNewPolicy(policyId);
    await repository.discardPolicy(policyId);
    throw const _UploadStopped(policy: true);
  }

  void _dropNewPolicy(String policyId) {
    if (!mounted) return;
    setState(() {
      _newPolicies.remove(policyId);
      _policyIds = {..._policyIds}..remove(policyId);
    });
    ref.invalidate(checkPoliciesProvider);
    ref.invalidate(policiesProvider);
  }

  /// Uploads a prescription and, once it is read as valid, saves it for good.
  Future<String?> _saveTreatmentRecord(
    NewCheckRepository repository,
    String jobId,
    String filename,
    List<int> bytes,
    CancelToken upload,
    ValueChanged<double> onProgress, {
    bool selectInList = true,
  }) async {
    final treatment = await repository.uploadTreatment(
      jobId: jobId,
      filename: filename,
      bytes: bytes,
      onUploadProgress: onProgress,
      cancelToken: upload,
    );
    if (!await _stillWanted(upload)) {
      await repository.discardPrescription(treatment.id);
      throw const _UploadStopped();
    }
    try {
      await repository.confirmPrescription(treatment.id);
    } catch (_) {
      await repository.discardPrescription(treatment.id);
      rethrow;
    }
    if (!mounted) return null;
    setState(() {
      _newTreatments[treatment.id] = treatment;
      if (selectInList) _treatment = treatment;
    });
    ref.invalidate(checkTreatmentsProvider);
    ref.invalidate(prescriptionProvider);
    return treatment.id;
  }

  Future<void> _addDocument(AppRuntimeConfig config) async {
    if (_busy || _starting) return;
    final isPolicy = _choosePolicies;
    final repository = ref.read(newCheckRepositoryProvider);
    setState(() {
      _busy = true;
      _message = null;
      _isError = false;
    });
    try {
      final canScan =
          kIsWeb ||
          defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS;
      final source = await AppSheet.show<_DocumentSource>(
        context: context,
        title: isPolicy
            ? context.l10n.analysisAddPolicy
            : context.l10n.analysisAddPrescription,
        showClose: true,
        bodyBuilder: (context) {
          final type = isPolicy
              ? DocumentCardType.policy
              : DocumentCardType.prescription;
          return AppRowGroup(
            onSheet: true,
            rows: [
              AppDocumentRow(
                type: type,
                title: context.l10n.analysisScan,
                meta: context.l10n.analysisUseCamera,
                leadingIcon: AppIcons.scan,
                grouped: true,
                onTap: canScan
                    ? () => Navigator.of(context).pop(_DocumentSource.camera)
                    : null,
              ),
              AppDocumentRow(
                type: type,
                title: context.l10n.analysisUploadFile,
                meta: context.l10n.analysisPdfOrImage,
                leadingIcon: Icons.file_upload_outlined,
                grouped: true,
                onTap: () => Navigator.of(context).pop(_DocumentSource.file),
              ),
              AppDocumentRow(
                type: type,
                title: context.l10n.analysisPhotos,
                meta: context.l10n.analysisPickGallery,
                leadingIcon: Icons.photo_outlined,
                grouped: true,
                onTap: () => Navigator.of(context).pop(_DocumentSource.photos),
              ),
              if (!isPolicy)
                AppDocumentRow(
                  type: type,
                  title: context.l10n.analysisTypeIn,
                  meta: context.l10n.analysisTypeTreatment,
                  leadingIcon: AppIcons.pencil,
                  grouped: true,
                  onTap: () => Navigator.of(context).pop(_DocumentSource.typed),
                ),
            ],
          );
        },
      );
      if (!mounted || source == null) return;
      if (source == _DocumentSource.typed) {
        final saved = await context.push<Prescription>('/prescriptions/type');
        if (mounted && saved != null) {
          setState(() {
            _newTreatments[saved.id] = saved;
            _treatment = saved;
          });
        }
        return;
      }
      final files = await _pickDocuments(source, config.maxPolicies);
      if (!mounted || files.isEmpty) return;
      if (files.length > 1 && files.length >= config.maxPolicies) {
        _showMessage(config.policyLimitMessage, error: false);
      }
      // One consent covers everything picked together.
      var consented = false;
      Future<bool> consent() async =>
          consented = consented || await confirmDocumentConsent(context);
      // Questions about each file come first, one at a time; then every file
      // that's going ahead uploads and is read at the same time.
      final ready = <XFile>[];
      for (final file in files) {
        if (!mounted) return;
        if (await _checkFile(file, repository, config, isPolicy)) ready.add(file);
      }
      if (ready.isEmpty || !await consent() || !mounted) return;
      await Future.wait([
        for (final file in ready) _uploadFile(file, repository, config, isPolicy),
      ]);
    } catch (_) {
      if (mounted) _showMessage(context.l10n.analysisAddDocumentFailed, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Checks one picked file before anything uploads: its size, and whether the
  /// same file is already saved (using the saved one instead). True when it
  /// should be uploaded.
  Future<bool> _checkFile(
    XFile file,
    NewCheckRepository repository,
    AppRuntimeConfig config,
    bool isPolicy,
  ) async {
    final length = await file.length();
    if (!mounted) return false;
    if (!config.acceptsFileSize(length)) {
      _showMessage(config.uploadLimitMessage, error: true);
      return false;
    }
    // Phase F §0.7: Warn before saving if a file with the same name & size is already saved.
    if (isPolicy) {
      final existing = await repository.findMatchingPolicyFile(file.name, length);
      if (!mounted || existing == null) return mounted;
      final saveAnyway = await _confirmDuplicateFile(file.name, isPolicy: true);
      if (!mounted || saveAnyway == null) return false;
      if (!saveAnyway) setState(() => _newPolicies[existing.id] = existing);
      return saveAnyway;
    }
    final existing = await repository.findMatchingPrescriptionFile(file.name, length);
    if (!mounted || existing == null) return mounted;
    final saveAnyway = await _confirmDuplicateFile(file.name, isPolicy: false);
    if (!mounted || saveAnyway == null) return false;
    if (!saveAnyway) {
      setState(() {
        _newTreatments[existing.id] = existing;
        _treatment = existing;
      });
    }
    return saveAnyway;
  }

  /// Uploads one checked file with its own reading card. Runs alongside the
  /// other files of the batch; its questions wait their turn.
  Future<void> _uploadFile(
    XFile file,
    NewCheckRepository repository,
    AppRuntimeConfig config,
    bool isPolicy,
  ) async {
    CancelToken? upload;
    _Incoming? incoming;
    try {
      final jobId = await _ensureJob(repository);
      if (!mounted) return;
      final current = upload = _beginUpload();
      final card = incoming = _startIncoming(
        isPolicy ? context.l10n.analysisNewPolicy : context.l10n.analysisNewPrescription,
      );
      final bytes = await file.readAsBytes();

      final savedId = isPolicy
          ? await _savePolicyRecord(repository, jobId, file.name, bytes, current, card.onUploaded)
          : await _saveTreatmentRecord(repository, jobId, file.name, bytes, current, card.onUploaded);
      await _finishIncoming(card, savedId);
      if (!mounted) return;
      ref.invalidate(dashboardStatsProvider);
      if (isPolicy && savedId != null) {
        await _serial(() => _completePolicyDetails(savedId, repository, current));
        if (mounted) ref.invalidate(dashboardStatsProvider);
      }
    } on WrongDocumentTypeException catch (wrong) {
      if (!mounted) return;
      if (incoming != null) _removeIncoming(incoming);
      _endUpload(upload);
      final moveToRightList = await _serial(() => _confirmWrongDocumentType(detectedType: wrong.detectedType));
      if (!mounted || moveToRightList != true) return;
      final movedIsPolicy = wrong.detectedType == 'policy';
      final jobId = await _ensureJob(repository);
      if (!mounted) return;
      final moved = upload = _beginUpload();
      final card = incoming = _startIncoming(
        movedIsPolicy ? context.l10n.analysisNewPolicy : context.l10n.analysisNewPrescription,
      );
      try {
        if (movedIsPolicy) {
          final savedId = await _savePolicyRecord(repository, jobId, wrong.filename, wrong.bytes, moved, card.onUploaded);
          await _finishIncoming(card, savedId);
          if (!mounted) return;
          _showMessage(context.l10n.analysisSavedToPolicies, error: false);
          if (savedId != null) await _serial(() => _completePolicyDetails(savedId, repository, moved));
        } else {
          final savedId = await _saveTreatmentRecord(
            repository,
            jobId,
            wrong.filename,
            wrong.bytes,
            moved,
            card.onUploaded,
            selectInList: false,
          );
          await _finishIncoming(card, savedId);
          if (!mounted) return;
          _showMessage(context.l10n.analysisSavedToPrescriptions, error: false);
        }
      } on _UploadStopped catch (stopped) {
        _uploadStopped(stopped, isPolicy: movedIsPolicy, incoming: card);
        return;
      } on DioException catch (error) {
        if (!CancelToken.isCancel(error) && !moved.isCancelled) rethrow;
        _uploadStopped(const _UploadStopped(), isPolicy: movedIsPolicy, incoming: card);
        return;
      }
      if (mounted) ref.invalidate(dashboardStatsProvider);
    } on _UploadStopped catch (stopped) {
      _uploadStopped(stopped, isPolicy: isPolicy, incoming: incoming);
    } on DuplicateCheckPolicy {
      if (!mounted) return;
      _showMessage(context.l10n.analysisThisPolicySaved, error: false);
    } on UnreadableCheckDocument {
      if (!isPolicy) _resetJob();
      if (!mounted) return;
      _showMessage(
        isPolicy ? context.l10n.analysisUnreadablePolicy : context.l10n.analysisUnreadablePrescription,
        error: true,
      );
    } on InvalidCheckDocument {
      if (!isPolicy) _resetJob();
      if (!mounted) return;
      _showMessage(
        isPolicy ? context.l10n.analysisInvalidPolicy : context.l10n.analysisInvalidPrescription,
        error: true,
      );
    } on DioException catch (error) {
      if (CancelToken.isCancel(error) || (upload?.isCancelled ?? false)) {
        _uploadStopped(const _UploadStopped(), isPolicy: isPolicy, incoming: incoming);
        return;
      }
      if (_isJobExpired(error)) _resetJob();
      if (!mounted) return;
      _showMessage(
        error.response?.statusCode == 413
            ? config.uploadLimitMessage
            : const {400, 415, 422}.contains(error.response?.statusCode)
            ? (isPolicy
                  ? context.l10n.analysisUnreadablePolicy
                  : context.l10n.analysisUnreadablePrescription)
            : context.l10n.analysisAddDocumentFailed,
        error: true,
      );
    } catch (_) {
      if (upload?.isCancelled ?? false) {
        _uploadStopped(const _UploadStopped(), isPolicy: isPolicy, incoming: incoming);
      } else if (mounted) {
        _showMessage(context.l10n.analysisAddDocumentFailed, error: true);
      }
    } finally {
      _endUpload(upload);
      // A card still reading here failed or moved to the other list.
      if (incoming != null && incoming.id == null) _removeIncoming(incoming);
    }
  }

  /// The upload was stopped, left or its questions declined: nothing was saved.
  void _uploadStopped(_UploadStopped stopped, {required bool isPolicy, _Incoming? incoming}) {
    // The analysis job may still hold the discarded prescription.
    if (!isPolicy) _resetJob();
    if (incoming != null) _removeIncoming(incoming);
    if (!mounted) return;
    _showMessage(
      stopped.policy ? context.l10n.policyNotSaved : context.l10n.uploadStopped,
      error: false,
    );
  }

  Future<void> _start(List<String> selection) async {
    final treatment = _treatment;
    if (treatment == null || selection.isEmpty || _starting || _busy) return;
    final repository = ref.read(newCheckRepositoryProvider);
    final monitor = ref.read(checkCompletionMonitorProvider.notifier);
    setState(() {
      _starting = true;
      _leftWhileStarting = false;
      _message = null;
    });
    try {
      final jobId = await _ensureJob(repository);
      if (!mounted) return;
      _startingJobId = jobId;
      try {
        await repository.start(jobId, treatment.id, selection);
      } finally {
        final exit = _startExit;
        if (exit != null) await exit;
        _startingJobId = null;
      }
      // Tracked even if the person left while it started: the check runs in
      // the background and they are notified when it is ready.
      monitor.track(jobId);
      if (!mounted || _leftWhileStarting) return;
      context.pushReplacement('/check/processing/$jobId');
      // The check is running; its ad shows over the progress screen, once.
      unawaited(AdMobInterstitial.showOnce(jobId));
    } catch (error) {
      if (_leftWhileStarting) return;
      if (_isJobExpired(error)) _resetJob();
      _showMessage(context.l10n.analysisStartFailed, error: true);
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  static bool _policyAvailable(Policy policy) =>
      policy.id.isNotEmpty &&
      DocumentSummary.policy(policy).state == AppDocumentState.ready &&
      !const {
        'inactive',
        'cancelled',
        'canceled',
      }.contains(policy.status.trim().toLowerCase());

  void _togglePolicy(String id, Set<String> selected, int limit) {
    if (_busy || _starting) return;
    final updated = {...selected};
    if (!updated.remove(id)) {
      if (updated.length >= limit) {
        final config =
            ref.read(appConfigProvider).value ?? AppRuntimeConfig.defaults;
        _showMessage(config.policyLimitMessage, error: false);
        return;
      }
      updated.add(id);
    }
    setState(() {
      _policyIds = updated;
      _message = null;
    });
  }

  void _setStep(bool choosePolicies) => setState(() {
    _choosePolicies = choosePolicies;
    _message = null;
  });

  @override
  Widget build(BuildContext context) {
    final config =
        ref.watch(appConfigProvider).value ?? AppRuntimeConfig.defaults;
    final treatmentsState = ref.watch(checkTreatmentsProvider);
    final policiesState = _choosePolicies
        ? ref.watch(checkPoliciesProvider)
        : null;
    final savedTreatments =
        treatmentsState.value ??
        (treatmentsState.hasError
            ? ref.read(prescriptionProvider.notifier).cachedPage?.docs
            : null) ??
        const <Prescription>[];
    final savedPolicies =
        policiesState?.value ??
        (policiesState?.hasError == true
            ? ref.read(policiesProvider.notifier).cachedPage?.docs
            : null) ??
        const <Policy>[];
    // Newest additions first, so a document being added and its saved row
    // share the top slot.
    final treatments = {
      for (final item in _newTreatments.values.toList().reversed) item.id: item,
      for (final item in savedTreatments)
        if (item.id.isNotEmpty && !_newTreatments.containsKey(item.id))
          item.id: item,
    }.values;
    final selectedTreatment =
        _treatment ??
        treatments
            .where(
              (item) =>
                  item.id == widget.initialPrescriptionId &&
                  DocumentSummary.prescription(item).state ==
                      AppDocumentState.ready,
            )
            .firstOrNull;
    final policies = {
      for (final item in _newPolicies.values.toList().reversed) item.id: item,
      for (final item in savedPolicies)
        if (item.id.isNotEmpty && !_newPolicies.containsKey(item.id))
          item.id: item,
    }.values;
    final eligible = policies
        .where(_policyAvailable)
        .map((policy) => policy.id)
        .toSet();
    final selected = _policyIds
        .where(eligible.contains)
        .take(config.maxPolicies)
        .toSet();
    final interactionLocked = _busy || _starting;
    final message = _message;
    final incomingIds = {for (final incoming in _incomings) ?incoming.id};
    DocumentSummary? incomingSummary(String? id) {
      if (id == null) return null;
      final policy = _newPolicies[id];
      final treatment = _newTreatments[id];
      return _choosePolicies
          ? (policy == null ? null : DocumentSummary.policy(policy))
          : (treatment == null ? null : DocumentSummary.prescription(treatment));
    }
    final type = _choosePolicies
        ? DocumentCardType.policy
        : DocumentCardType.prescription;

    return PopScope<Object?>(
      canPop: !_choosePolicies && _uploads.isEmpty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (_uploads.isNotEmpty) {
          // Stopping on the first step leaves, as back does when idle.
          if (await _confirmStopUpload() && mounted && !_choosePolicies) {
            _close();
          }
          return;
        }
        if (_choosePolicies && !interactionLocked) _setStep(false);
      },
      child: FlowShell(
        title: _choosePolicies
            ? context.l10n.analysisSelectPolicies
            : context.l10n.analysisSelectPrescription,
        step: _choosePolicies ? 2 : 1,
        onClose: _close,
        action: _choosePolicies
            ? AppIconButton(
                icon: AppIcons.caretLeft,
                label: context.l10n.analysisBackTreatment,
                onPressed: interactionLocked ? null : () => _setStep(false),
              )
            : null,
        body: ListView(
          key: ValueKey(type),
          padding: const EdgeInsets.fromLTRB(
            DsSpace.screenPadding,
            0,
            DsSpace.screenPadding,
            DsSpace.sectionGap,
          ),
          children: [
            Text(
              _choosePolicies
                  ? context.l10n.analysisPickLimit(config.maxPolicies)
                  : context.l10n.analysisPrescriptionDescription,
              style: AppTextStyles.label.copyWith(
                color: context.colors.textSecondary,
              ),
            ),
            const SizedBox(height: DsSpace.s16),
            AppDocumentRow(
              type: type,
              title: context.l10n.analysisAddNew,
              meta: context.l10n.analysisAddMethods,
              addAction: true,
              onTap: interactionLocked ? null : () => _addDocument(config),
            ),
            const SizedBox(height: DsSpace.s8),
            if (message != null) ...[
              AppInlineBanner(
                kind: _isError
                    ? AppInlineBannerKind.error
                    : AppInlineBannerKind.info,
                message: message,
              ),
              const SizedBox(height: DsSpace.s12),
            ],
            const SizedBox(height: DsSpace.s8),
            Text(
              context.l10n.analysisSavedCount(
                _choosePolicies ? policies.length : treatments.length,
              ),
              style: AppTextStyles.captionRegular.copyWith(
                color: context.colors.textSecondary,
              ),
            ),
            const SizedBox(height: DsSpace.s8),
            for (final incoming in _incomings) ...[
              _IncomingRow(
                key: ObjectKey(incoming),
                type: type,
                title: incoming.title,
                summary: incomingSummary(incoming.id),
                selected: _choosePolicies
                    ? selected.contains(incoming.id)
                    : selectedTreatment?.id == incoming.id,
                progress: incoming.progress,
              ),
              const SizedBox(height: DsSpace.s8),
            ],
            if (_choosePolicies) ...[
              if (policiesState?.hasError == true)
                _LoadIssue(
                  message: context.l10n.analysisLoadPoliciesFailed,
                  cached: policies.isNotEmpty,
                  retry: () => ref.invalidate(checkPoliciesProvider),
                ),
              if (policiesState?.isLoading == true && policies.isEmpty)
                const _DocumentPlaceholder(),
              for (final policy in policies.where((p) => !incomingIds.contains(p.id))) ...[
                _ChoiceRow(
                  summary: DocumentSummary.policy(policy),
                  selected: selected.contains(policy.id),
                  onTap: _policyAvailable(policy) && !interactionLocked
                      ? () => _togglePolicy(
                          policy.id,
                          selected,
                          config.maxPolicies,
                        )
                      : null,
                ),
                const SizedBox(height: DsSpace.s8),
              ],
            ] else ...[
              if (treatmentsState.hasError)
                _LoadIssue(
                  message: context.l10n.analysisLoadPrescriptionsFailed,
                  cached: treatments.isNotEmpty,
                  retry: () => ref.invalidate(checkTreatmentsProvider),
                ),
              if (treatmentsState.isLoading && treatments.isEmpty)
                const _DocumentPlaceholder(),
              for (final treatment in treatments.where((t) => !incomingIds.contains(t.id))) ...[
                _ChoiceRow(
                  summary: DocumentSummary.prescription(treatment),
                  selected: selectedTreatment?.id == treatment.id,
                  onTap:
                      interactionLocked ||
                          DocumentSummary.prescription(treatment).state !=
                              AppDocumentState.ready
                      ? null
                      : () => setState(() => _treatment = treatment),
                ),
                const SizedBox(height: DsSpace.s8),
              ],
            ],
          ],
        ),
        bottomAction: AppButton(
          label: _choosePolicies
              ? (_starting
                    ? context.l10n.analysisStartingCheck
                    : context.l10n.analysisCheckPolicies(selected.length))
              : context.l10n.analysisContinue,
          busy: _starting,
          onPressed: interactionLocked
              ? null
              : _choosePolicies
              ? selected.isEmpty
                    ? null
                    : () => _start(selected.toList())
              : selectedTreatment == null
              ? null
              : () {
                  _treatment = selectedTreatment;
                  _setStep(true);
                },
        ),
      ),
    );
  }
}

/// A document being added: the reading card with its own progress, then the
/// same card showing the saved document once it has been read.
class _Incoming {
  _Incoming(this.title);

  final String title;
  String? id;

  /// Share of the file sent (0–1), and the bar shown for it.
  double uploaded = 0;
  final progress = ValueNotifier<double>(0.04);
  Timer? timer;

  void onUploaded(double share) => uploaded = share;

  void dispose() {
    timer?.cancel();
    progress.dispose();
  }
}

class _IncomingRow extends StatelessWidget {
  const _IncomingRow({
    super.key,
    required this.type,
    required this.title,
    required this.summary,
    required this.selected,
    required this.progress,
  });

  final DocumentCardType type;
  final String title;
  final DocumentSummary? summary;
  final bool selected;
  final ValueListenable<double> progress;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
    valueListenable: progress,
    builder: (context, value, _) {
      final summary = this.summary;
      return summary == null
          ? AppDocumentRow(
              type: type,
              title: title,
              state: AppDocumentState.reading,
              progress: value,
              onTap: null,
            )
          : AppDocumentRow(
              type: summary.type,
              title: summary.title,
              meta: summary.meta,
              timestamp: summary.timestamp,
              state: summary.state,
              selected: selected,
              checkbox: summary.type == DocumentCardType.policy,
              onTap: null,
            );
    },
  );
}

class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({
    required this.summary,
    required this.selected,
    required this.onTap,
  });

  final DocumentSummary summary;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: summary.state == AppDocumentState.expired ? 0.6 : 1,
    child: AppDocumentRow(
      type: summary.type,
      title: summary.title,
      meta: summary.meta,
      timestamp: summary.timestamp,
      state: summary.state,
      selected: selected,
      checkbox: summary.type == DocumentCardType.policy,
      onTap: onTap,
    ),
  );
}

class _DocumentPlaceholder extends StatelessWidget {
  const _DocumentPlaceholder();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.only(bottom: DsSpace.s8),
    child: AppSkeleton(kind: AppSkeletonKind.row),
  );
}

class _LoadIssue extends StatelessWidget {
  const _LoadIssue({
    required this.message,
    required this.cached,
    required this.retry,
  });

  final String message;
  final bool cached;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: DsSpace.s8),
    child: AppInlineBanner(
      kind: cached ? AppInlineBannerKind.offline : AppInlineBannerKind.error,
      message: cached ? context.l10n.analysisShowingSavedDocuments : message,
      onRetry: retry,
    ),
  );
}
