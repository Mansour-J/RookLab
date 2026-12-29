import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/notice.dart';
import 'package:rooklab/features/settings/feedback_draft.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';

/// Lets the user write to the maker of RookLab.
Future<void> showFeedbackDialog(BuildContext context) =>
    showDialog(context: context, builder: (_) => const _FeedbackDialog());

class _FeedbackDialog extends ConsumerStatefulWidget {
  const _FeedbackDialog();

  @override
  ConsumerState<_FeedbackDialog> createState() => _FeedbackDialogState();
}

class _FeedbackDialogState extends ConsumerState<_FeedbackDialog> {
  late final _message = TextEditingController(text: ref.read(feedbackProvider).message);
  late final _email = TextEditingController(text: ref.read(feedbackProvider).email);
  final _emailFocus = FocusNode();
  final _notice = GlobalKey();
  bool _isWrong = false;

  /// Enough to notice a slip. Only a message to it can tell whether an address exists.
  static final _possible = RegExp(r'^[^\s@]+@[^\s@]+$');

  @override
  void initState() {
    super.initState();
    ref.read(countProvider)(Event.feedbackOpen());
  }

  @override
  void dispose() {
    _message.dispose();
    _email.dispose();
    _emailFocus.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final email = _email.text.trim();
    if (email.isNotEmpty && !_possible.hasMatch(email)) {
      setState(() => _isWrong = true);
      // Brings it into view on a small screen.
      _emailFocus.requestFocus();
      return;
    }
    // The dialog may be closed before there is an answer.
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    final isSent = await ref.read(feedbackProvider.notifier).send();
    // The dialog says itself what went wrong, as long as it is open.
    if (!isSent && mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(isSent ? l10n.feedbackSent : l10n.feedbackNotSent)));
  }

  /// The dialog that sees the end of the sending need not be the one in which it began.
  void _follow(FeedbackDraft? before, FeedbackDraft after) {
    if (!(before?.isSending ?? false) || after.isSending) return;
    if (after.problem == null) {
      // While it is closing already, this would close the page behind it.
      if (ModalRoute.of(context)?.isCurrent ?? false) Navigator.pop(context);
      return;
    }
    // With large text or on its side, a phone has no room for all of the dialog.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_notice.currentContext case final notice?) Scrollable.ensureVisible(notice);
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(feedbackProvider, _follow);
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final draft = ref.watch(feedbackProvider);
    final controller = ref.read(feedbackProvider.notifier);
    final canSend = !draft.isSending && draft.message.trim().isNotEmpty;
    return AlertDialog(
      title: Text(l10n.sendFeedback),
      // With an open keyboard there is little room on a phone.
      scrollable: true,
      content: SizedBox(
        width: 480,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _message,
              enabled: !draft.isSending,
              autofocus: true,
              minLines: 5,
              maxLines: 8,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (text) => controller.write(message: text),
              decoration: InputDecoration(hintText: l10n.feedbackHint),
            ),
            const SizedBox(height: 16),
            // Above the field and not in it, because a phone would cut it off there.
            MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(l10n.feedbackEmail, style: theme.textTheme.bodyMedium),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _email,
                    focusNode: _emailFocus,
                    enabled: !draft.isSending,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    enableSuggestions: false,
                    // Leaves room for what is wrong with it.
                    scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
                    onChanged: (text) {
                      controller.write(email: text);
                      if (_isWrong) setState(() => _isWrong = false);
                    },
                    decoration: InputDecoration(
                      errorText: _isWrong ? l10n.notAnEmailAddress : null,
                      errorMaxLines: 2,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.explainFeedback,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            Semantics(
              container: true,
              liveRegion: true,
              child: switch (draft.problem) {
                null => null,
                OnlineProblem.notConnected => Notice.error(l10n.feedbackNotConnected, key: _notice),
                _ => Notice.error(l10n.feedbackNotSent, key: _notice),
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
        FilledButton(
          onPressed: canSend ? _send : null,
          child: Text(draft.isSending ? l10n.sendingFeedback : l10n.send),
        ),
      ],
    );
  }
}
