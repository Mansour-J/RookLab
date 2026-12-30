/// A move that was played in a position, and how those games ended.
typedef PlayedMove = ({String san, int white, int draws, int black});

extension PlayedMoveTotal on PlayedMove {
  int get games => white + draws + black;
}
