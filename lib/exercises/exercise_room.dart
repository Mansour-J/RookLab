import 'package:flutter/widgets.dart';

/// Lets the app know which exercises are open, so that the navigation can give way to them. Some have no address of
/// their own that would say so, for example those on the page of a report.
class ExerciseRoom extends InheritedWidget {
  const ExerciseRoom({super.key, required this.onChanged, required super.child});

  /// Called with something that stands for an exercise when it opens or closes, or is covered by another page. This can
  /// be while widgets are built.
  final void Function(Object exercise, {required bool isOpen}) onChanged;

  static ExerciseRoom? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ExerciseRoom>();

  @override
  bool updateShouldNotify(ExerciseRoom oldWidget) => false;
}
