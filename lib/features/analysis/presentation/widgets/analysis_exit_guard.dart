import 'package:claimsupport/core/localization/localization.dart';
import 'dart:async';

import 'package:claimsupport/core/design/widgets/app_sheet_content.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

final _exitGuards = Provider((ref) => <String, Future<bool> Function()>{});

VoidCallback registerAnalysisExitGuard(
  WidgetRef ref,
  String key,
  Future<bool> Function() guard,
) {
  final guards = ref.read(_exitGuards);
  guards[key] = guard;
  return () {
    if (guards[key] == guard) guards.remove(key);
  };
}

FutureOr<bool> confirmAnalysisRouteExit(
  BuildContext context,
  GoRouterState state,
) {
  final guards = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(_exitGuards);
  return guards[state.pathParameters['jobId'] ?? state.matchedLocation]
          ?.call() ??
      true;
}

/// Leaving a running check keeps it running in the background; the person is
/// notified when the result is ready. True to leave.
Future<bool> confirmLeavingAnalysis(BuildContext context) => showAppConfirmation(
  context,
  title: context.l10n.analysisLeaveTitle,
  message: context.l10n.analysisLeaveMessage,
  confirmLabel: context.l10n.analysisLeave,
  cancelLabel: context.l10n.analysisStay,
);

/// Asked before leaving while a document is still uploading or being read.
/// True to stop: nothing of that document is saved.
Future<bool> confirmStoppingUpload(BuildContext context) => showAppConfirmation(
  context,
  title: context.l10n.uploadStopTitle,
  message: context.l10n.uploadStopMessage,
  confirmLabel: context.l10n.uploadStopAndDiscard,
  cancelLabel: context.l10n.uploadKeepUploading,
  destructive: true,
);

/// Asked when the new / renewed questions are closed unanswered. True to stop:
/// the policy is not saved.
Future<bool> confirmStoppingPolicyDetails(BuildContext context) => showAppConfirmation(
  context,
  title: context.l10n.policyDetailsStopTitle,
  message: context.l10n.policyDetailsStopMessage,
  confirmLabel: context.l10n.uploadStopAndDiscard,
  cancelLabel: context.l10n.policyDetailsKeepAnswering,
  destructive: true,
);
