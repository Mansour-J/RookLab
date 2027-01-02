import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// How the pieces of one side compare to those of the other.
extension MaterialOf on Board {
  /// The usual worth of the pieces, in pawns.
  static const _values = {
    Role.queen: 9,
    Role.rook: 5,
    Role.bishop: 3,
    Role.knight: 3,
    Role.pawn: 1,
  };

  /// How many more of each piece [side] has. What it has fewer of is left out.
  Map<Role, int> surplusOf(Side side) => {
    for (final role in _values.keys)
      if (_count(side, role) - _count(side.opposite, role) case final more when more > 0)
        role: more,
  };

  /// By how many pawns [side] is ahead. Negative if it is behind.
  int leadOf(Side side) => _values.entries.fold(
    0,
    (sum, it) => sum + it.value * (_count(side, it.key) - _count(side.opposite, it.key)),
  );

  int _count(Side side, Role role) => (bySide(side) & byRole(role)).size;
}

/// What [side] has more of than the other side, and by how much it is ahead: `♞♟♟ +5`.
///
/// Empty while it has nothing more.
class MaterialBalance extends StatelessWidget {
  const MaterialBalance({
    super.key,
    required this.board,
    required this.side,
    this.name,
    this.maxLines = 1,
  });

  final Board board;
  final Side side;

  /// Shown in front, where it is not clear which side this is about.
  final String? name;
  final int maxLines;

  static const _figurines = {
    Role.queen: '♛',
    Role.rook: '♜',
    Role.bishop: '♝',
    Role.knight: '♞',
    Role.pawn: '♟',
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final surplus = board.surplusOf(side);
    final lead = board.leadOf(side);
    if (surplus.isEmpty) return const SizedBox();
    final faint = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final words = switch (lead) {
      0 => l10n.materialEven,
      > 0 => l10n.materialAhead(lead),
      _ => l10n.materialBehind(-lead),
    };
    return Text.rich(
      TextSpan(
        children: [
          if (name case final name?) TextSpan(text: '$name '),
          TextSpan(
            text: [
              for (final MapEntry(key: role, value: count) in surplus.entries)
                _figurines[role]! * count,
            ].join(),
            style: const TextStyle(letterSpacing: -1),
          ),
          if (lead > 0)
            TextSpan(
              // Beside the pieces, also if the name is on a line of its own.
              text: '\u00A0\u00A0+$lead',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
        ],
      ),
      semanticsLabel: [?name, words].join(' '),
      style: faint,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
    );
  }
}
