import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/game_speed.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/web.dart';

/// A rating at the end of a day.
typedef RatingPoint = ({DateTime day, int rating});

/// All ratings that a player on Lichess ever had, the oldest first. Fails with an [OnlineException]. Chess.com does not
/// tell the ratings of the past.
final lichessRatingsProvider = FutureProvider.autoDispose
    .family<Map<GameSpeed, List<RatingPoint>>, String>((ref, name) async {
      final text = await ref.watch(getTextProvider)(
        Uri.https('lichess.org', '/api/user/$name/rating-history'),
      );
      // Not again each time that the page is opened.
      ref.keepAlive();
      try {
        return {
          for (final kind in jsonDecode(text) as List<dynamic>)
            if (kind case {'name': final String kind, 'points': final List<dynamic> points})
              if (GameSpeed.values.asNameMap()[kind.toLowerCase()] case final speed?)
                if (points.isNotEmpty) speed: [for (final point in points) _read(point)],
        };
      } on FormatException {
        throw const OnlineException(OnlineProblem.siteFailed);
      } on TypeError {
        throw const OnlineException(OnlineProblem.siteFailed);
      }
    }, retry: (_, _) => null);

/// See https://lichess.org/api#tag/Users/operation/apiUserRatingHistory. The months begin with 0.
RatingPoint _read(dynamic point) => switch (point) {
  [final int year, final int month, final int day, final int rating] => (
    day: DateTime.utc(year, month + 1, day),
    rating: rating,
  ),
  _ => throw const FormatException('Not a rating'),
};
