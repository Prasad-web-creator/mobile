import 'package:claimsupport/core/localization/localization.dart';
import 'dart:async';

import 'package:claimsupport/core/design/widgets/app_design_surface.dart';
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
Future<bool> confirmLeavingAnalysis(BuildContext context) => _confirm(
  context,
  title: context.l10n.analysisLeaveTitle,
  message: context.l10n.analysisLeaveMessage,
  stayLabel: context.l10n.analysisStay,
  leaveLabel: context.l10n.analysisLeave,
);

/// Asked before leaving while a document is still uploading or being read.
/// True to stop: nothing of that document is saved.
Future<bool> confirmStoppingUpload(BuildContext context) => _confirm(
  context,
  title: context.l10n.uploadStopTitle,
  message: context.l10n.uploadStopMessage,
  stayLabel: context.l10n.uploadKeepUploading,
  leaveLabel: context.l10n.uploadStopAndDiscard,
);

/// Asked when the new / renewed questions are closed unanswered. True to stop:
/// the policy is not saved.
Future<bool> confirmStoppingPolicyDetails(BuildContext context) => _confirm(
  context,
  title: context.l10n.policyDetailsStopTitle,
  message: context.l10n.policyDetailsStopMessage,
  stayLabel: context.l10n.policyDetailsKeepAnswering,
  leaveLabel: context.l10n.uploadStopAndDiscard,
);

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String stayLabel,
  required String leaveLabel,
}) async {
  return await showDialog<bool>(
        context: context,
        builder: (context) => AppDesignSurface(
          child: AlertDialog(
            title: Text(title),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(stayLabel),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: Text(leaveLabel),
              ),
            ],
          ),
        ),
      ) ??
      false;
}
