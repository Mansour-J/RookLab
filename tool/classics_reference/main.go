// Writes what the classic programs of Morlock think of positions from random games, for
// test/bots/classics_test.dart to compare ours with:
//
//	git clone https://github.com/herohde/morlock && cd morlock
//	git checkout 63db3e6adb6ba0daaccd4f151ccdd53cc8606565
//	mkdir cmd/reference && cp <RookLab>/tool/classics_reference/main.go cmd/reference
//	go run ./cmd/reference 0 30 > <RookLab>/test/bots/classics.json
//
// The numbers are those of the first and the last game, which are always the same.
//
// Three slips in Morlock have to be corrected first, because ours does not have them:
//
//   - In PseudoLegalMoves of pkg/board/position.go, both sides can take en passant. Only the side whose turn
//     it is may: `if p.enpassant != ZeroSquare && (p.enpassant.Rank() == Rank6) == (turn == White) {`
//   - Evaluate in cmd/sargon/sargon/eval.go looks at the board control before the search from the right
//     side, but then does not use that: `eval.Limit(brdc-brdc0, 6)`
//   - Less in pkg/eval/score.go prefers to be mated soon. Its last case has to begin with
//     `if (s.Mate < 0) != (o.Mate < 0) { return s.Mate < 0 }`
package main

import (
	"context"
	"encoding/json"
	"math/rand"
	"os"
	"strconv"
	"strings"

	"github.com/herohde/morlock/cmd/bernstein/bernstein"
	"github.com/herohde/morlock/cmd/sargon/sargon"
	"github.com/herohde/morlock/cmd/turochamp/turochamp"
	"github.com/herohde/morlock/pkg/board"
	"github.com/herohde/morlock/pkg/board/fen"
	"github.com/herohde/morlock/pkg/eval"
	"github.com/herohde/morlock/pkg/search"
)

type entry struct {
	Moves string `json:"moves"`

	// Of the position itself, for the side to move.
	Turochamp float64  `json:"turochamp"`
	Bernstein [4]int   `json:"bernstein"` // Mobility, control, defence of the king, material.
	Plausible []string `json:"plausible"`
	Sargon    float64  `json:"sargon"`

	// The value of every move, by the program and how far it looks ahead. Mates are written as "#3".
	Searches map[string]map[string]any `json:"searches"`
}

func main() {
	ctx := context.Background()
	first, _ := strconv.Atoi(os.Args[1])
	last, _ := strconv.Atoi(os.Args[2])
	var entries []entry
	for seed := first; seed <= last; seed++ {
		random := rand.New(rand.NewSource(int64(seed)))
		b, _ := fen.NewBoard(fen.Initial)
		var moves []string
		for i := 4 + random.Intn(70); i > 0 && !isOver(b); i-- {
			next := pick(b, random)
			b.PushMove(next)
			moves = append(moves, uci(next))
		}
		if !isOver(b) {
			entries = append(entries, look(ctx, b, moves))
		}
	}
	_ = json.NewEncoder(os.Stdout).Encode(entries)
}

// pick returns a random move, but often one that takes something, so that games do not drag on.
func pick(b *board.Board, random *rand.Rand) board.Move {
	moves := b.Position().LegalMoves(b.Turn())
	special := board.FindMoves(moves, func(m board.Move) bool { return m.Type > board.Jump })
	if len(special) > 0 && random.Intn(3) == 0 {
		moves = special
	}
	return moves[random.Intn(len(moves))]
}

func isOver(b *board.Board) bool {
	return b.Result().Outcome == board.Draw || len(b.Position().LegalMoves(b.Turn())) == 0
}

func look(ctx context.Context, b *board.Board, moves []string) entry {
	pos, turn := b.Position(), b.Turn()
	ret := entry{
		Moves:     strings.Join(moves, " "),
		Turochamp: float64(turochamp.Eval{}.Evaluate(ctx, b)),
		Bernstein: [4]int{
			bernstein.Mobility(pos, turn),
			bernstein.Control(pos, turn),
			bernstein.KingDefense(pos, turn),
			bernstein.Material(pos, turn),
		},
		Sargon:   float64((&sargon.Points{}).Evaluate(ctx, b)),
		Searches: map[string]map[string]any{},
	}
	for _, m := range bernstein.FindPlausibleMoves(b) {
		ret.Plausible = append(ret.Plausible, uci(m))
	}

	points := &sargon.Points{}
	points.Reset(ctx, b)
	for name, s := range map[string]struct {
		search search.Search
		depth  int
	}{
		"turochamp 1": {search.AlphaBeta{Eval: search.Quiescence{Explore: turochamp.ConsiderableMovesOnly, Eval: search.Leaf{Eval: turochamp.Eval{}}}}, 1},
		"turochamp 2": {search.AlphaBeta{Eval: search.Quiescence{Explore: turochamp.ConsiderableMovesOnly, Eval: search.Leaf{Eval: turochamp.Eval{}}}}, 2},
		"bernstein 2": {search.AlphaBeta{Explore: bernstein.PlausibleMoveTable{Limit: 7}.Explore, Eval: search.Leaf{Eval: bernstein.Eval{Factor: 20}}}, 2},
		"bernstein 4": {search.AlphaBeta{Explore: bernstein.PlausibleMoveTable{Limit: 7}.Explore, Eval: search.Leaf{Eval: bernstein.Eval{Factor: 20}}}, 4},
		"sargon 1":    {search.AlphaBeta{Explore: sargon.SkipUnderPromotions, Eval: sargon.OnePlyIfChecked{Leaf: search.Leaf{Eval: points}}}, 1},
		"sargon 2":    {search.AlphaBeta{Explore: sargon.SkipUnderPromotions, Eval: sargon.OnePlyIfChecked{Leaf: search.Leaf{Eval: points}}}, 2},
		"sargon 3":    {search.AlphaBeta{Explore: sargon.SkipUnderPromotions, Eval: sargon.OnePlyIfChecked{Leaf: search.Leaf{Eval: points}}}, 3},
	} {
		values := map[string]any{}
		for _, m := range pos.LegalMoves(turn) {
			b.PushMove(m)
			_, score, _, _ := s.search.Search(ctx, search.EmptyContext, b, s.depth-1)
			b.PopMove()
			values[uci(m)] = write(eval.IncrementMateDistance(score).Negate())
		}
		ret.Searches[name] = values
	}
	return ret
}

func write(score eval.Score) any {
	if distance, ok := score.MateDistance(); ok {
		if score.Less(eval.ZeroScore) {
			distance = -distance
		}
		return "#" + strconv.Itoa(int(distance))
	}
	return float64(score.Pawns)
}

func uci(m board.Move) string {
	ret := strings.ToLower(m.From.String() + m.To.String())
	if m.IsPromotion() {
		ret += strings.ToLower(m.Promotion.String())
	}
	return ret
}
