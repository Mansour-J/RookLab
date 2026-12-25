import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/pointer.dart';

/// What the keys do on the Board screen.
enum BoardShortcut {
  back([SingleActivator(LogicalKeyboardKey.arrowLeft)], isForEditing: true),
  forward([SingleActivator(LogicalKeyboardKey.arrowRight)], isForEditing: true),
  previousVariation([SingleActivator(LogicalKeyboardKey.arrowUp)], isForEditing: true),
  nextVariation([SingleActivator(LogicalKeyboardKey.arrowDown)], isForEditing: true),
  toStart([SingleActivator(LogicalKeyboardKey.home)], isForEditing: true),
  toEnd([SingleActivator(LogicalKeyboardKey.end)], isForEditing: true),
  undo([SingleActivator(LogicalKeyboardKey.keyZ, control: true)], isForEditing: true),
  redo([
    SingleActivator(LogicalKeyboardKey.keyY, control: true),
    SingleActivator(LogicalKeyboardKey.keyZ, control: true, shift: true),
  ], isForEditing: true),
  flip([SingleActivator(LogicalKeyboardKey.keyF, control: true)]),
  newGame([SingleActivator(LogicalKeyboardKey.keyN, control: true)]);

  const BoardShortcut(this._keys, {this.isForEditing = false});

  /// As they are on Windows and Linux.
  final List<SingleActivator> _keys;

  /// Whether the same keys do something else while text is being edited.
  final bool isForEditing;

  static final _onApple = {
    toStart: const [SingleActivator(LogicalKeyboardKey.arrowLeft, meta: true)],
    toEnd: const [SingleActivator(LogicalKeyboardKey.arrowRight, meta: true)],
    redo: const [SingleActivator(LogicalKeyboardKey.keyZ, meta: true, shift: true)],
  };

  /// The keys on [platform]. The first is the one to tell people about.
  List<SingleActivator> keysOn(TargetPlatform platform) => switch (platform) {
    TargetPlatform.macOS || TargetPlatform.iOS =>
      _onApple[this] ??
          [
            for (final key in _keys)
              SingleActivator(key.trigger, meta: key.control, shift: key.shift),
          ],
    _ => _keys,
  };

  /// [label] with the keys behind it, for a tooltip. Without them where there is no keyboard.
  String describe(BuildContext context, String label) {
    if (!context.hasMouse) return label;
    final platform = Theme.of(context).platform;
    final key = keysOn(platform).first;
    final name = switch (key.trigger) {
      LogicalKeyboardKey.arrowLeft => '←',
      LogicalKeyboardKey.arrowRight => '→',
      final other => other.keyLabel,
    };
    final keys = platform == TargetPlatform.macOS
        ? '${key.shift ? '⇧' : ''}${key.meta ? '⌘' : ''}$name'
        : '${key.control ? 'Ctrl+' : ''}${key.shift ? 'Shift+' : ''}$name';
    return '$label ($keys)';
  }
}
