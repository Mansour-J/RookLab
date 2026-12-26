import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/online/online_game.dart';

/// Tells the sites apart by colour. Their logos are theirs.
class SiteIcon extends StatelessWidget {
  const SiteIcon(this.site, {super.key, this.size = 44});

  final GameSite site;
  final double size;

  @override
  Widget build(BuildContext context) => AccentIcon(
    Icons.person,
    size: size,
    accent: switch (site) {
      GameSite.lichess => Accent.blue,
      GameSite.chessCom => Accent.green,
    },
  );
}
