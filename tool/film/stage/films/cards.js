// The screenshots with a headline beside them, one for each second. shots_test.dart takes the pictures, and
// render.mjs --film cards --cards FOLDER writes them as files.
import {markOn} from '../parts.js';
import {begin, make, scene, words} from '../stage.js';

const shots = '/build/film/pictures/shots';

/** The name of the picture, its colours, the headline, and what there is to say below it. */
const cards = [
  ['today-1-page', 'blue', 'Your training,\nready every day', 'Press Start, and it begins with what is due'],
  ['today-2-exercise', 'night', 'Everything\ncomes back', 'Openings, traps and puzzles,\nwhen it is time to see them again'],
  ['today-3-own-games', 'amber', 'Learn from your\nown games', 'Repeat your mistakes,\nand see what to work on first'],
  ['today-4-puzzle', 'mist', '12,000 puzzles', 'Picked to match your level'],
  ['today-5-progress', 'blue', 'See how far\nyou are', 'Your rating, your themes, your days in a row'],
  ['today-6-computer', 'night', 'Today, on your computer', ''],
  ['play-1-maia', 'blue', 'Maia plays\nlike a person', 'Any rating from 600 to 2600,\nmistakes included'],
  ['play-2-bots', 'mist', 'Eight bots,\neight characters', 'And three programs\nfrom the history of chess'],
  ['play-3-coach', 'night', 'You blunder,\nthe game waits', 'See why, take it back, think again'],
  ['play-4-help', 'amber', 'As much help\nas you like', 'Comments, hints, an evaluation bar,\nor nothing at all'],
  ['play-5-two-bots', 'blue', 'Watch two bots', 'Or play a friend on the same device'],
  ['play-6-computer', 'night', 'A game against Mirage, who sets traps', ''],
  ['games-1-player', 'blue', 'All your games\nin one place', 'From Lichess, Chess.com or a PGN file'],
  ['games-2-report', 'mist', 'See where\nit turned', 'Stockfish runs on your device,\nwithout the internet'],
  ['games-3-insights', 'amber', 'See the pattern', 'What costs you points,\nand what to work on first'],
  ['games-4-practice', 'night', 'A second chance', 'The same position, and a better move to find'],
  ['games-5-ratings', 'blue', 'How your\nrating moves', 'For every speed'],
  ['games-6-computer', 'night', 'The report on a game, on a computer', ''],
  ['books-1-reader', 'paper', 'The board follows the text', ''],
  ['books-2-phone', 'paper', 'Chess books\nin your pocket', 'Three of them are free'],
  ['books-3-new-set', 'mist', 'Your own sets\nof puzzles', 'You choose the themes, how hard,\nand how many'],
  ['books-4-woodpecker', 'amber', 'Woodpecker', 'The same puzzles again and again,\nfaster each time'],
  ['books-5-spaced', 'blue', 'Spaced\nrepetition', 'What comes next,\nand how much you remember'],
  ['books-6-comes-back', 'night', 'Each puzzle has\nits own rhythm', 'It comes back just before you would forget it'],
  ['threats-1-computer', 'night', 'See what is easy to miss', ''],
  ['threats-2-undefended', 'mist', 'Undefended\npiece', 'Red signs are threats'],
  ['threats-3-mateThreat', 'night', 'Mate threat', 'What the other side would like to play'],
  ['threats-4-discoveredAttack', 'amber', 'Discovered\nattack', 'When one piece leaves,\nthe one behind it attacks'],
  ['threats-5-pin', 'blue', 'Pin', 'Blue signs are key elements'],
  ['threats-6-passedPawn', 'mist', 'Passed pawn', 'No pawn can stop it any more'],
  ['threats-7-trapped', 'night', 'Trapped piece', 'It has nowhere safe to go'],
  ['threats-8-while-you-play', 'blue', 'Help while\nyou play', 'Signs in your games against the computer'],
  ['threats-9-choose', 'amber', 'You choose\nthe signs', 'Twelve kinds, and where you see them'],
];

cards.forEach(([name, colours, headline, says], index) => {
  const isWide = says === '';
  scene(name, index, index + 1 - 1.1, colours, (stage) => {
    // The words of a still picture are all there.
    const at = index - 5;
    if (isWide) {
      const width = 1560;
      const scale = width / 1400;
      stage.append(
        words('h2', headline, at, {left: 0, width: 1920, top: 40, fontSize: 84, textAlign: 'center'}),
        make('div.window', {left: 180, top: 160, width, height: 760 * scale + 44}, ...[24, 50, 76].map((x) => make('u', {left: x})),
          make('div.clip', {width, height: 760 * scale}, make('img', {src: `${shots}/${name}.png`, width, left: 0, top: 0}))),
      );
      return;
    }
    const isLeft = index % 2 === 1;
    const scale = 1.02;
    const text = isLeft ? 860 : 130;
    const size = Math.max(...headline.split('\n').map((it) => it.length)) > 15 ? 104 : 118;
    const rows = headline.split('\n').length;
    stage.append(
      make('div.phone', {left: isLeft ? 230 : 1270, top: 60}, make('div.clip', {width: 412 * scale, height: 915 * scale}, make('img', {src: `${shots}/${name}.png`, width: 412 * scale, left: 0, top: 0}))),
      words('h2', headline, at, {left: text, top: 330 - rows * 20, fontSize: size}),
      make('p', {left: text + 4, top: 330 - rows * 20 + rows * size * 1.04 + 44}, says),
      make('img', {src: markOn(colours), left: text, top: 900, height: 64}),
      make('p.label', {left: text + 72, top: 907}, 'RookLab'),
    );
  }, {opens: false});
});

await begin(cards.length);
window.film.names = cards.map(([name]) => name);
