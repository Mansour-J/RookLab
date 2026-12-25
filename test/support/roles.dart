import 'dart:ui' show CheckedState, Tristate;

import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

/// What can be tapped on the screen, but does not tell a screen reader what it is, such as a button.
Set<String> tappableWithoutRole(WidgetTester tester) {
  final found = <String>{};
  void visit(SemanticsNode node) {
    if (!node.isMergedIntoParent && !node.isInvisible) {
      final data = node.getSemanticsData();
      final flags = data.flagsCollection;
      final hasRole =
          flags.isButton ||
          flags.isLink ||
          flags.isTextField ||
          flags.isSlider ||
          flags.isChecked != CheckedState.none ||
          flags.isToggled != Tristate.none ||
          flags.isInMutuallyExclusiveGroup ||
          data.role != SemanticsRole.none;
      // Something to close what is open by tapping next to it is part of the system.
      final isBarrier = data.hasAction(SemanticsAction.dismiss);
      if (data.hasAction(SemanticsAction.tap) && !hasRole && !isBarrier && !flags.isHidden) {
        found.add(data.label.replaceAll('\n', ' / '));
      }
    }
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  for (final view in tester.binding.renderViews) {
    if (view.owner?.semanticsOwner?.rootSemanticsNode case final root?) visit(root);
  }
  return found;
}
