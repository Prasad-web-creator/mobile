import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:claimsupport/core/design/design.dart';
import 'package:claimsupport/core/design/widgets/app_buttons.dart';
import 'package:claimsupport/core/design/widgets/app_illustration.dart';
import 'package:claimsupport/core/design/widgets/app_options.dart';
import 'package:claimsupport/core/design/widgets/app_selection_checkbox.dart';
import 'package:claimsupport/core/design/widgets/app_shells.dart';
import 'package:claimsupport/core/localization/localization.dart';
import 'package:claimsupport/core/localization/translation_mapper.dart' show dateFormatLocale;
import 'package:claimsupport/features/analysis/presentation/widgets/clarification_dialog.dart';

/// The questions a check pauses on ("Needs info"), one at a time in a sheet:
/// the question, why it matters, its options (the server includes "Don't know"
/// where it applies), then Next / Check again. Returns the answers keyed by
/// question id, in the same format the clarification dialog sends.
class CheckQuestionsSheet extends StatefulWidget {
  const CheckQuestionsSheet({
    super.key,
    required this.questions,
    required this.onDone,
    this.policyName,
    this.questionsFor,
    this.doneLabel,
  });

  final List<Map<String, dynamic>> questions;

  /// When later questions depend on earlier answers: the questions to show for
  /// the answers given so far (replaces [questions] once the user answers).
  final List<Map<String, dynamic>> Function(Map<String, dynamic> answers)? questionsFor;

  /// The last button's label; "Check again" by default.
  final String? doneLabel;

  /// The policy asking, shown with the policy illustration at the top.
  final String? policyName;
  final ValueChanged<Map<String, dynamic>> onDone;

  static Future<Map<String, dynamic>?> show(
    BuildContext context, {
    required List<Map<String, dynamic>> questions,
    String? policyName,
    String? title,
    String? doneLabel,
    List<Map<String, dynamic>> Function(Map<String, dynamic> answers)? questionsFor,
  }) {
    final l10n = context.l10n;
    return AppSheet.show<Map<String, dynamic>>(
      context: context,
      title: title ?? (questions.length > 1 ? l10n.questionsTitleMany : l10n.questionsTitleOne),
      showClose: true,
      bodyBuilder: (context) => CheckQuestionsSheet(
        questions: questions,
        policyName: policyName,
        questionsFor: questionsFor,
        doneLabel: doneLabel,
        onDone: (answers) => Navigator.of(context).pop(answers),
      ),
    );
  }

  @override
  State<CheckQuestionsSheet> createState() => _CheckQuestionsSheetState();
}

class _CheckQuestionsSheetState extends State<CheckQuestionsSheet> {
  final _answers = <String, dynamic>{};

  /// For options that need a typed value ("Other", "Specify…"), per question.
  final _typed = <String, TextEditingController>{};

  /// The option picked for a question whose answer became a typed/picked value.
  final _chosenOption = <String, String>{};
  final _pickedDates = <String, DateTime>{};
  int _index = 0;
  bool _forward = true;

  List<Map<String, dynamic>> get _questions => widget.questionsFor?.call(_answers) ?? widget.questions;
  Map<String, dynamic> get _question => _questions[_index.clamp(0, _questions.length - 1)];
  String get _id => (_question['id'] ?? '').toString();
  bool get _last => _index >= _questions.length - 1;

  @override
  void dispose() {
    for (final controller in _typed.values) {
      controller.dispose();
    }
    super.dispose();
  }

  bool _answered(Map<String, dynamic> q) {
    if (q['required'] != true) return true;
    final answer = _answers[(q['id'] ?? '').toString()];
    if (answer == null) return false;
    if (answer is String) return answer.trim().isNotEmpty;
    if (answer is List) return answer.isNotEmpty;
    return true;
  }

  void _next() {
    if (_last) {
      // Only the answers to the questions still asked (an answer to a question
      // that a later change removed is dropped).
      final ids = {for (final q in _questions) (q['id'] ?? '').toString()};
      widget.onDone({
        for (final entry in _answers.entries)
          if (ids.contains(entry.key)) entry.key: entry.value,
      });
    } else {
      setState(() {
        _forward = true;
        _index++;
      });
    }
  }

  void _back() => setState(() {
    _forward = false;
    _index--;
  });

  TextEditingController _controller(String id) => _typed.putIfAbsent(id, TextEditingController.new);

  Future<void> _pickDate({String? option}) async {
    final q = _question;
    final id = _id;
    final picked = await pickClarificationDate(context, q, current: _pickedDates[id]);
    if (picked == null || !mounted) return;
    setState(() {
      _pickedDates[id] = picked;
      _answers[id] = clarificationDateAnswer(picked);
      if (option != null) _chosenOption[id] = option;
    });
  }

  void _choose(String option) {
    final q = _question;
    final id = _id;
    if (!clarificationOptionNeedsInput(option)) {
      setState(() {
        _chosenOption.remove(id);
        _answers[id] = option;
      });
      return;
    }
    if (clarificationOptionIsDate(q, option)) {
      setState(() {
        _chosenOption[id] = option;
        _answers[id] = _pickedDates[id] == null ? option : clarificationDateAnswer(_pickedDates[id]!);
      });
      if (_pickedDates[id] == null) _pickDate(option: option);
      return;
    }
    final typed = _controller(id).text.trim();
    setState(() {
      _chosenOption[id] = option;
      _answers[id] = typed.isEmpty ? option : '$option: $typed';
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final reduced = DsMotion.reduced(context);
    final q = _question;
    final policyName = widget.policyName?.trim() ?? '';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (policyName.isNotEmpty) ...[
          // Which policy is asking: its illustration and name.
          Semantics(
            label: l10n.questionsFor(policyName),
            child: ExcludeSemantics(
              child: Row(
                children: [
                  const SizedBox(
                    width: 30,
                    height: 34,
                    child: FittedBox(child: AppIllustration(AppIllustrationKind.policySheet)),
                  ),
                  const SizedBox(width: DsSpace.s8),
                  Expanded(
                    child: Text(
                      policyName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.label.copyWith(color: context.colors.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: DsSpace.s16),
        ],
        Flexible(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: AnimatedSwitcher(
              duration: reduced ? Duration.zero : DsMotion.slow,
              switchInCurve: DsMotion.slowCurve,
              switchOutCurve: DsMotion.fastCurve,
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topCenter,
                children: [...previous, ?current],
              ),
              transitionBuilder: (child, animation) {
                final incoming = child.key == ValueKey(_index);
                final from = Offset((incoming == _forward) ? 0.12 : -0.12, 0);
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween(begin: from, end: Offset.zero).animate(animation),
                    child: child,
                  ),
                );
              },
              child: KeyedSubtree(key: ValueKey(_index), child: _questionBody(context, q)),
            ),
          ),
        ),
        const SizedBox(height: DsSpace.s20),
        AppButton(
          // When questions depend on answers, an unanswered question may still
          // lead to more, so it says Next until answered.
          label: _last && (widget.questionsFor == null || _answered(q))
              ? widget.doneLabel ?? l10n.questionsCheckAgain
              : l10n.questionsNext,
          haptic: true,
          onPressed: _answered(q) ? _next : null,
        ),
        if (_index > 0)
          Padding(
            padding: const EdgeInsets.only(top: DsSpace.s8),
            child: Center(child: AppLink(label: l10n.sharedBack, onPressed: _back)),
          ),
      ],
    );
  }

  Widget _questionBody(BuildContext context, Map<String, dynamic> q) {
    final c = context.colors;
    final l10n = context.l10n;
    final text = clarificationQuestionText(context, q, _index);
    final reason = clarificationReason(context, q);
    final total = _questions.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          total > 1 ? '${l10n.questionsCounter(_index + 1, total)} · ${text.title}' : text.title,
          style: AppTextStyles.captionRegular.copyWith(color: c.textSecondary),
        ),
        const SizedBox(height: DsSpace.s6),
        if (text.lead.isNotEmpty) ...[
          Text(text.lead, style: AppTextStyles.secondary.copyWith(color: c.textSecondary)),
          const SizedBox(height: DsSpace.s6),
        ],
        Semantics(
          header: true,
          child: Text(text.question, style: AppTextStyles.headline.copyWith(color: c.textPrimary)),
        ),
        const SizedBox(height: DsSpace.s16),
        _input(context, q),
        if (reason != null) ...[
          const SizedBox(height: DsSpace.s16),
          Text(l10n.questionsWhy, style: AppTextStyles.captionRegular.copyWith(color: c.textSecondary)),
          const SizedBox(height: DsSpace.s4),
          Text(reason, style: AppTextStyles.secondary.copyWith(color: c.textPrimary)),
        ],
      ],
    );
  }

  Widget _input(BuildContext context, Map<String, dynamic> q) {
    final id = (q['id'] ?? '').toString();
    final l10n = context.l10n;
    final options = (q['options'] as List? ?? const []).whereType<String>().toList();
    switch (clarificationInputType(q)) {
      case 'date':
        final picked = _pickedDates[id];
        return AppOptionGroup(
          rows: [
            AppOptionRow(
              label: picked == null
                  ? l10n.questionsPickDate
                  : DateFormat.yMMMd(dateFormatLocale(l10n.localeName)).format(picked),
              trailing: AppOptionRow.chevron(context),
              onTap: _pickDate,
            ),
          ],
        );
      case 'boolean':
        return AppOptionGroup(
          rows: [
            for (final (value, label) in [(true, l10n.analysisYes), (false, l10n.analysisNo)])
              AppOptionRow(
                label: label,
                trailing: AppRadioMark(selected: _answers[id] == value),
                selected: _answers[id] == value,
                onTap: () => setState(() => _answers[id] = value),
              ),
          ],
        );
      case 'multi_choice':
        final chosen = ((_answers[id] as List?) ?? const []).cast<String>();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: DsSpace.s8,
          children: [
            Text(l10n.questionsSelectAll, style: AppTextStyles.captionRegular.copyWith(color: context.colors.textSecondary)),
            AppOptionGroup(
              rows: [
                for (final option in options)
                  AppOptionRow(
                    label: clarificationOptionLabel(context, q, option),
                    trailing: AppSelectionCheckbox(checked: chosen.contains(option)),
                    selected: chosen.contains(option),
                    onTap: () => setState(() {
                      final next = [...chosen];
                      if (!next.remove(option)) next.add(option);
                      _answers[id] = next;
                    }),
                  ),
              ],
            ),
          ],
        );
      case 'single_choice':
        final current = _chosenOption[id] ?? _answers[id];
        final typingFor = _chosenOption[id];
        final picked = _pickedDates[id];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: DsSpace.s12,
          children: [
            AppOptionGroup(
              rows: [
                for (final option in options)
                  AppOptionRow(
                    label: clarificationOptionLabel(context, q, option),
                    detail: option == typingFor && picked != null && clarificationOptionIsDate(q, option)
                        ? DateFormat.yMMMd(dateFormatLocale(l10n.localeName)).format(picked)
                        : null,
                    trailing: AppRadioMark(selected: current == option),
                    selected: current == option,
                    onTap: () => _choose(option),
                  ),
              ],
            ),
            if (typingFor != null && !clarificationOptionIsDate(q, typingFor))
              AppAnswerField(
                controller: _controller(id),
                onChanged: (value) => setState(
                  () => _answers[id] = value.trim().isEmpty ? typingFor : '$typingFor: ${value.trim()}',
                ),
              ),
          ],
        );
      default:
        return AppAnswerField(
          controller: _controller(id),
          onChanged: (value) => setState(() => _answers[id] = value),
        );
    }
  }
}
