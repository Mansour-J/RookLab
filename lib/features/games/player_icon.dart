import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/player_picture.dart';

/// The picture of a player. Whoever has none gets an icon, in a colour that tells the sites apart.
class PlayerIcon extends ConsumerWidget {
  const PlayerIcon({super.key, required this.site, required this.name, this.size = 44});

  final GameSite site;
  final String name;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accent = switch (site) {
      GameSite.lichess => Accent.blue,
      GameSite.chessCom => Accent.green,
    };
    final picture = ref.watch(playerPictureProvider((site: site, name: name)));
    if (picture == null) return AccentIcon(Icons.person, size: size, accent: accent);
    // Those of Chess.com are photos that fill the square. Those of Lichess are small figures.
    final isPhoto = site == GameSite.chessCom;
    return Container(
      width: size,
      height: size,
      padding: isPhoto ? null : EdgeInsets.all(size * 0.16),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        // Can be seen through some pictures.
        color: accent.of(context).withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: Image.memory(
        picture,
        fit: isPhoto ? BoxFit.cover : BoxFit.contain,
        cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
        excludeFromSemantics: true,
        errorBuilder: (context, _, _) => Icon(Icons.person, color: accent.of(context)),
      ),
    );
  }
}
