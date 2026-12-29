import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/features/settings/app_version.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/web.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';

/// Where the website takes its forms.
final feedbackAddress = Uri.https('rooklab.mansour.co.nz', '/');

/// What the user wants to tell the maker of RookLab, and how sending it goes.
@immutable
class FeedbackDraft {
  const FeedbackDraft({this.message = '', this.email = '', this.isSending = false, this.problem});

  final String message;
  final String email;
  final bool isSending;

  /// Why it could not be sent the last time, if that is so.
  final OnlineProblem? problem;

  /// The form in `site/feedback.html` must have the same fields, or the website does not keep them.
  Map<String, String> get fields => {
    'form-name': 'feedback',
    'message': message.trim(),
    'email': email.trim(),
    'version': appVersion,
    'system': defaultTargetPlatform.name,
    // Only programs that fill in every form they find write something here.
    'bot-field': '',
  };
}

/// Outlives the dialog, so that nobody has to write anything twice. It is not saved.
final feedbackProvider = NotifierProvider<FeedbackController, FeedbackDraft>(
  FeedbackController.new,
);

class FeedbackController extends Notifier<FeedbackDraft> {
  @override
  FeedbackDraft build() => const FeedbackDraft();

  void write({String? message, String? email}) => state = FeedbackDraft(
    message: message ?? state.message,
    email: email ?? state.email,
    problem: state.problem,
  );

  /// Returns whether the website has taken the message.
  Future<bool> send() async {
    final FeedbackDraft(:message, :email, :isSending, :fields) = state;
    if (isSending) return false;
    state = FeedbackDraft(message: message, email: email, isSending: true);
    OnlineProblem? problem;
    try {
      await ref.read(sendFormProvider)(feedbackAddress, fields);
    } on OnlineException catch (exception) {
      problem = exception.problem;
    }
    if (ref.mounted) {
      ref.read(countProvider)(problem == null ? Event.feedbackSend() : Event.feedbackFail(problem));
      state = problem == null
          ? const FeedbackDraft()
          : FeedbackDraft(message: message, email: email, problem: problem);
    }
    return problem == null;
  }
}
