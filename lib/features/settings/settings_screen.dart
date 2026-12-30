import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/features/settings/settings_part.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// A list that says what is set, and leads to a page for each part. Where there is room, the page is beside it.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key, this.part, required this.playOptions});

  /// The page that is open. Null for the list, with the first page beside it if there is room.
  final SettingsPart? part;

  /// The page about playing. Another feature has it, and the app brings both together.
  final Widget Function({required bool hasBack}) playOptions;

  static const _listWidth = 340.0;

  /// What the page needs beside the list.
  static const _minPageWidth = 420.0;

  Widget _page(SettingsPart part, {required bool hasBack}) => KeyedSubtree(
    key: ValueKey(part),
    child: part == SettingsPart.play
        ? playOptions(hasBack: hasBack)
        : _Page(part, hasBack: hasBack),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) => LayoutBuilder(
    builder: (context, constraints) {
      final parts = SettingsPart.all(ref);
      final part = parts.contains(this.part) ? this.part : null;
      final width = constraints.maxWidth;
      final isBeside = columnsIn(context, width, minWidth: (_listWidth + _minPageWidth) / 2) > 1;
      if (!isBeside) return part == null ? _List(parts) : _page(part, hasBack: true);
      final open = part ?? parts.first;
      return Row(
        children: [
          SizedBox(
            width: math.max(_listWidth, (width - PageWidth.full.pixels) / 2 + _listWidth),
            child: _List(parts, open: open, isBeside: true),
          ),
          const VerticalDivider(width: 1),
          Expanded(child: _page(open, hasBack: false)),
        ],
      );
    },
  );
}

class _List extends ConsumerWidget {
  const _List(this.parts, {this.open, this.isBeside = false});

  final List<SettingsPart> parts;
  final SettingsPart? open;
  final bool isBeside;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        // Next to a page, it stays close to that.
        final margin = isBeside
            ? math.max(0.0, constraints.maxWidth - SettingsScreen._listWidth)
            : 0.0;
        return Padding(
          padding: EdgeInsetsDirectional.only(start: margin),
          child: PageFrame(
            width: PageWidth.choices,
            title: Text(l10n.destinationSettings),
            body: SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 24),
                children: [
                  for (final part in parts)
                    Semantics(
                      selected: part == open ? true : null,
                      child: ListTile(
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.all(Radius.circular(12)),
                        ),
                        tileColor: part == open ? colors.secondaryContainer : null,
                        leading: Icon(part.icon),
                        title: Text(part.title(l10n)),
                        subtitle: Text(part.summary(l10n, ref)),
                        trailing: isBeside ? null : const Icon(Icons.chevron_right),
                        onTap: () => context.go(part.location),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Page extends StatelessWidget {
  const _Page(this.part, {required this.hasBack});

  final SettingsPart part;
  final bool hasBack;

  @override
  Widget build(BuildContext context) => PageFrame(
    width: PageWidth.choices,
    leading: hasBack ? const BackButton() : null,
    title: Text(part.title(AppLocalizations.of(context))),
    body: SafeArea(
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [part.section]),
    ),
  );
}
