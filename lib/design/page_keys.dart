import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/pointer.dart';

/// Something that can be done on a page with the keyboard.
final class PageKey {
  const PageKey(this.keys, this.label, this.onPressed, {this.worksWhileTyping = false});

  /// The first is the one to tell people about.
  final List<SingleActivator> keys;

  /// What it does.
  final String label;

  /// Null if there is nothing to do at the moment.
  final VoidCallback? onPressed;

  /// Whether it means nothing in a field for text, so that it does the same there.
  final bool worksWhileTyping;

  /// Does what the first of the [keys] for [event] does. Returns whether there is one.
  static bool press(List<PageKey> keys, KeyEvent event) {
    for (final PageKey(:keys, :onPressed) in keys) {
      if (keys.any((key) => key.accepts(event, HardwareKeyboard.instance))) {
        onPressed?.call();
        return true;
      }
    }
    return false;
  }
}

/// Lets the [keys] work while the focus is on a page, and F1 and `?` show them.
class PageKeys extends StatefulWidget {
  const PageKeys({super.key, required this.keys, required this.onShowKeys, required this.child});

  final List<PageKey> keys;
  final VoidCallback onShowKeys;
  final Widget child;

  /// Whether the user is writing, and letters are only text.
  static bool get isTyping =>
      FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>() !=
      null;

  /// Whether [event] asks for the list of keys. On many keyboards `?` is somewhere else, so this goes by what was
  /// typed.
  static bool asksForKeys(KeyEvent event) =>
      event is KeyDownEvent &&
      (event.logicalKey == LogicalKeyboardKey.f1 || !isTyping && event.character == '?');

  @override
  State<PageKeys> createState() => _PageKeysState();
}

class _PageKeysState extends State<PageKeys> {
  final _focus = FocusNode(debugLabel: 'Page', skipTraversal: true);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The navigation takes the focus away from a screen that it hides, and does not give it back.
    if (TickerMode.valuesOf(context).enabled && !_focus.hasFocus) _focus.requestFocus();
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  KeyEventResult _onKeyEvent(FocusNode _, KeyEvent event) {
    if (PageKeys.asksForKeys(event)) {
      widget.onShowKeys();
      return KeyEventResult.handled;
    }
    final keys = PageKeys.isTyping
        ? widget.keys.where((key) => key.worksWhileTyping).toList()
        : widget.keys;
    // These press the button that the user went to with Tab.
    final isForButton =
        {LogicalKeyboardKey.enter, LogicalKeyboardKey.space}.contains(event.logicalKey) &&
        !_focus.hasPrimaryFocus;
    return !isForButton && PageKey.press(keys, event)
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) =>
      Focus(focusNode: _focus, autofocus: true, onKeyEvent: _onKeyEvent, child: widget.child);
}

/// The name of a key on [platform], such as `Ctrl+Z`.
String keyName(SingleActivator key, TargetPlatform platform) {
  final name = switch (key.trigger) {
    LogicalKeyboardKey.arrowLeft => '←',
    LogicalKeyboardKey.arrowRight => '→',
    LogicalKeyboardKey.arrowUp => '↑',
    LogicalKeyboardKey.arrowDown => '↓',
    final other => other.keyLabel,
  };
  return platform == TargetPlatform.macOS
      ? '${key.shift ? '⇧' : ''}${key.meta ? '⌘' : ''}$name'
      : '${key.control ? 'Ctrl+' : ''}${key.shift ? 'Shift+' : ''}$name';
}

/// What to say about a button with this [label]: also its [key], where there is a keyboard.
String withKey(BuildContext context, String label, SingleActivator? key) =>
    key == null || !context.hasMouse
    ? label
    : '$label (${keyName(key, Theme.of(context).platform)})';
