// The film, scene by scene. What is said, and when, is in voice.json; the scenes change on the bars of the music.
import {begin, clip, loadTakes, make, mark, move, rise, scene, sound, square, words} from './stage.js';

const voice = await (await fetch('/tool/film/voice/voice.json')).json();
await loadTakes([
  'games', 'report', 'practice', 'insights', 'training', 'own', 'puzzle', 'streak', 'storm', 'openings', 'lines',
  'trap', 'played', 'maia', 'coach', 'bots', 'echo', 'turochamp', 'people', 'match', 'book', 'idea', 'editor', 'engine',
  'marks', 'designs',
]);

/** When each bar of the recording begins, and at last the end of the film. */
const bar = [
  0, 0.81, 5.11, 9.34, 13.66, 17.98, 22.23, 26.5, 30.8, 35.07, 39.43, 43.71, 48.01, 52.36, 56.74, 61.13, 65.79, 70.13,
  74.57, 79.02, 83.4, 87.76, 92.18, 96.67, 101.52, 105.92, 110.32, 114.72, 119.17, 123.55, 128.02, 132.44, 136.88,
  141.54, 146.09, 151.45, 158.5,
];
const end = bar.at(-1);

/** The first notes. */
const notes = [0.81, 1.12, 1.4, 1.63, 1.9, 2.16, 2.44, 2.72, 2.98, 3.3, 3.53, 3.78, 4.07, 4.31, 4.58, 4.85];

/** When a word is spoken. */
function said(line, word) {
  const {at, words} = voice[line];
  const plain = (text) => text.toLowerCase().replace(/[^a-z0-9]/g, '');
  const found = words.find(([text]) => plain(text) === plain(word));
  if (!found) throw new Error(`“${word}” is not said in “${line}”`);
  return at + found[1];
}

const phoneBoard = [0, 56, 412, 412];
const tabletBoard = [104, 56, 708, 708];

/** A phone that shows a take. */
function phone(take, {scale = 1.5, height = 915, ...options}) {
  const {left, top, ...rest} = options;
  return make('div.phone', {left, top}, clip(take, {crop: [0, 0, 412, height], scale, ...rest}));
}

// 1. A game is lost.
scene('mate', 0, bar[4], 'night', (stage) => {
  const size = 960;
  const step = size / 8;
  const rim = 34;
  const board = make(
    'div.board',
    {left: 480, top: 60, width: size, height: size},
    make('img.rim', {src: '/assets/boards/wood09_bg.webp'}),
    make('img.wood', {src: '/assets/boards/wood09.webp'}),
    ...[...'87654321'].map((rank, row) => make('s', {left: -rim, top: row * step, width: rim, height: step}, rank)),
    ...[...'abcdefgh'].map((file, column) => make('s', {left: column * step, top: size, width: step, height: rim}, file)),
  );
  const names = {p: 'P', n: 'N', b: 'B', r: 'R', q: 'Q', k: 'K'};
  const on = new Map();
  '2kr3r/ppp2p2/2nbp2p/3q2p1/3P2b1/P3PN2/1P1BBPPP/R2Q1RK1'.split('/').forEach((row, y) => {
    let x = 0;
    for (const sign of row) {
      if (/\d/.test(sign)) {
        x += Number(sign);
        continue;
      }
      const file = `${sign === sign.toLowerCase() ? 'b' : 'w'}${names[sign.toLowerCase()]}`;
      const image = make('img', {src: `/third_party/chessground/assets/piece_sets/cburnett/4.0x/${file}.webp`});
      on.set(`${x},${y}`, {image, x: [[0, x * step]], y: [[0, y * step]], opacity: [[0, 1]]});
      x++;
    }
  });
  const pieces = [...on.values()];
  const marks = [];
  const spot = (name) => [name.charCodeAt(0) - 97, 8 - Number(name[1])];
  const go = (piece, [x, y], time, seconds) => {
    piece.x.push([time, piece.x.at(-1)[1]], [time + seconds, x * step, 'out']);
    piece.y.push([time, piece.y.at(-1)[1]], [time + seconds, y * step, 'out']);
  };
  const fade = (piece, value, time) => piece.opacity.push([time, 1 - value], [time + 0.08, value]);
  const played = [];
  const show = (squares, time, until) => {
    for (const [x, y] of squares) {
      const mark = make('div.mark', {left: x * step, top: y * step});
      marks.push(move(mark, {opacity: [[time, 0], [time + 0.05, 0.62], [until, 0.62], [until + 0.05, 0]]}));
    }
  };
  const moves = 'a1c1 f7f5 b2b4 h6h5 d1c2 c8b8 b4b5 c6e7 a3a4 b7b6 f3g5 d8g8 g5f7 g4h3 f7h8 d5g2'.split(' ');
  moves.forEach((text, index) => {
    const [from, to] = [spot(text.slice(0, 2)), spot(text.slice(2))];
    const time = notes[index] - 0.06;
    const piece = on.get(`${from}`);
    const taken = on.get(`${to}`);
    if (taken) fade(taken, 0, time + 0.08);
    go(piece, to, time, 0.2);
    on.delete(`${from}`);
    on.set(`${to}`, piece);
    played.push({piece, from, taken});
    show([from, to], time, (notes[index + 1] ?? 7.15) - 0.06);
    sound(time + 0.1, taken ? 'wood/capture' : 'wood/move', index > 11 ? 0.55 : 0.3);
  });
  // Four moves are taken back.
  const back = [7.21, 7.75, 8.27, 8.79];
  for (const time of back) {
    const {piece, from, taken} = played.pop();
    go(piece, from, time, 0.3);
    if (taken) fade(taken, 1, time + 0.1);
    sound(time + 0.12, 'wood/move', 0.2);
  }
  for (const piece of pieces) board.append(move(piece.image, {x: piece.x, y: piece.y, opacity: piece.opacity}));
  board.querySelector('.wood').after(...marks);
  const [kingX, kingY] = spot('g1');
  const lost = make('div.lost', {left: kingX * step + step / 2, top: kingY * step + step / 2});
  marks.at(-1).after(move(lost, {opacity: [[4.95, 0], [5.15, 1], [7, 1], [7.2, 0]]}));

  // The move that changed everything.
  const [fx, fy] = spot('f7');
  const target = make('div.mark', {left: fx * step, top: fy * step});
  const turned = said('somewhere', 'changed');
  marks.at(-1).after(move(target, {opacity: [[turned, 0], [turned + 0.3, 1], [turned + 0.9, 0.45], [turned + 1.5, 1], [turned + 2.1, 0.45], [turned + 2.7, 1], [turned + 3.3, 0.45], [turned + 3.9, 1]]}));

  stage.append(
    move(board, {
      opacity: [[0, 0], [0.7, 1, 'out']],
      x: [[0, 0], [4.7, 0, 'linear'], [5.35, 40, 'swift'], [6.9, 60, 'linear'], [8.9, 260], [bar[4], 300, 'linear']],
      y: [[0, 26], [4.7, 0, 'linear'], [5.35, -440, 'swift'], [6.9, -460, 'linear'], [8.9, 330], [bar[4], 350, 'linear']],
      scale: [[0, 0.95], [4.7, 1.02, 'linear'], [5.35, 2.05, 'swift'], [6.9, 2.1, 'linear'], [8.9, 1.62], [bar[4], 1.7, 'linear']],
    }),
    move(make('div.shadow', {background: 'linear-gradient(90deg, #0e1217 26%, #0e1217e6 40%, #0e121700 68%)'}), {
      opacity: [[4.95, 0], [5.4, 1]],
    }),
  );
  const first = words('h1.a', 'You\nlost.', voice.lost.at - 0.05, {left: 130, top: 300});
  const second = words('h2.b', 'One move\nchanged\neverything.', said('somewhere', 'one') - 0.1, {left: 130, top: 330, step: 0.2});
  const third = words('h1.c', 'Which\none?', voice.which.at - 0.05, {left: 130, top: 300, step: 0.14});
  stage.append(
    move(first, {opacity: [[6.75, 1], [6.95, 0]]}),
    move(second, {opacity: [[voice.which.at - 0.35, 1], [voice.which.at - 0.12, 0]]}),
    third,
  );
}, {opens: false});

// 2. The name.
scene('title', bar[4], bar[5], 'blue', (stage) => {
  const at = bar[4] + 0.1;
  const logo = make('img', {src: '/site/mark.svg', left: 352, top: 330, height: 292});
  stage.append(
    move(logo, {scale: [[at, 0.3], [at + 0.6, 1, 'back']], rotate: [[at, -14], [at + 0.6, 0, 'back']], opacity: [[at, 0], [at + 0.15, 1]]}),
    words('h1', 'RookLab', at + 0.15, {left: 656, top: 352, fontSize: 250}),
    words('p', 'A chess app for getting better at chess', said('title', 'chess') - 0.1, {left: 0, width: 1920, textAlign: 'center', top: 700, fontSize: 72, fontWeight: 550, step: 0.09}),
  );
}, {wave: 'middle'});

// 3. Your own games.
scene('games', bar[5], bar[7], 'blue', (stage) => {
  const type = said('games', 'type');
  const there = said('games', 'and');
  stage.append(
    words('h2', 'Start with\nyour own\ngames', voice.games.at - 0.05, {left: 130, top: 250}),
    rise(make('p', {left: 134, top: 660}, 'From Lichess, Chess.com or a PGN file'), type - 0.1, {by: 40}),
    rise(
      phone('games', {
        left: 1090,
        top: 90,
        scale: 1.66,
        sound: 0.4,
        times: [
          [type - 0.35, 0],
          [type + 0.7, mark('games', 'type')],
          [there - 0.35, mark('games', 'show')],
          [there + 0.6, mark('games', 'games')],
          [there + 2.75, 4.85],
        ],
      }),
      bar[5] + 0.45,
      {by: 500, seconds: 1.1},
    ),
  );
});

// 4. What happened.
scene('report', bar[7], bar[9], 'mist', (stage) => {
  const start = said('report', 'you') - 0.45;
  const turned = said('report', 'turned');
  const why = said('report', 'why') - 0.1;
  const times = [
    [bar[7] + 0.5, 0.62],
    [start - 0.2, 1.85],
    [start + 0.1, mark('report', 'chart')],
    [turned + 0.4, 5.1],
    [why - 0.1, 5.55],
    [why + 0.5, 6.1],
    [bar[9] + 1, 8],
  ];
  const part = (top, scale, crop) => clip('report', {left: 1010, top, scale, crop, touch: false, times});
  stage.append(
    move(clip('report', {left: 90, top: 118, crop: tabletBoard, scale: 1.19, touch: false, sound: 0.22, times}), {
      x: [[bar[7] + 0.4, -1000], [bar[7] + 1.3, 0, 'swift']],
    }),
    // Beside the board stands who is better, once that is known.
    move(clip('report', {left: 940, top: 118, crop: [818, 56, 12, 708], scale: 1.19, touch: false, times, borderRadius: 5}), {
      opacity: [[start, 0], [start + 0.3, 1]],
    }),
    words('h2', 'See where\nit turned', bar[7] + 0.45, {left: 1010, top: 96, fontSize: 112}),
    move(part(430, 2.5, [836, 372, 320, 74]), {
      opacity: [[bar[7] + 0.6, 0], [bar[7] + 1, 1], [start - 0.3, 1], [start, 0]],
      y: [[bar[7] + 0.6, 60], [bar[7] + 1.4, 0, 'swift']],
    }),
    move(part(390, 2.5, [836, 160, 320, 118]), {
      opacity: [[start - 0.3, 0], [start, 1], [why, 1], [why + 0.2, 0]],
      y: [[start - 0.3, 60], [start + 0.3, 0, 'swift']],
    }),
    move(part(716, 2.5, [836, 588, 320, 116]), {
      opacity: [[turned + 0.2, 0], [turned + 0.5, 1], [why, 1], [why + 0.2, 0]],
      y: [[turned + 0.2, 60], [turned + 0.9, 0, 'swift']],
    }),
    move(part(350, 2.3, [836, 160, 320, 304]), {
      opacity: [[why + 0.05, 0], [why + 0.3, 1]],
      y: [[why + 0.05, 70], [why + 0.8, 0, 'swift']],
    }),
  );
});

// 5. The same position again.
scene('practice', bar[9], bar[11], 'blue', (stage) => {
  const again = said('practice', 'second');
  const found = said('practice', 'find') + 0.35;
  const times = [[found - 1.6, 0], [found - 0.35, mark('practice', 'move')], [found + 0.4, mark('practice', 'found')], [found + 1.8, 3.3]];
  stage.append(
    rise(phone('practice', {left: 200, top: 90, scale: 1.6, sound: 0.5, times}), bar[9] + 0.3, {by: 600, seconds: 1.1}),
    words('h2', 'A second\nchance', again - 0.15, {left: 1010, top: 220, step: 0.12}),
    rise(make('p', {left: 1014, top: 510}, 'The same position. A better move.'), said('practice', 'same') - 0.2, {by: 40}),
    move(clip('practice', {left: 1010, top: 690, crop: [0, 528, 330, 52], scale: 2.45, touch: false, times}), {
      opacity: [[found + 0.2, 0], [found + 0.45, 1]],
      scale: [[found + 0.2, 0.8], [found + 0.75, 1, 'back']],
    }),
  );
});

// 6. What the games have in common.
scene('insights', bar[11], bar[13], 'mist', (stage) => {
  const at = bar[11];
  const costs = said('insights', 'costs') - 0.35;
  const well = said('insights', 'well') - 0.55;
  const work = said('insights', 'work') - 0.4;
  const scrolled = [[0, 3.1]];
  stage.append(
    move(phone('insights', {left: 130, top: 90, scale: 1.62, touch: false, times: [[0, 0]]}), {
      y: [[at + 0.45, 1000], [at + 1.4, 0, 'swift']],
    }),
    words('h2', 'See the pattern', said('insights', 'pattern') - 0.35, {left: 960, top: 62, fontSize: 112}),
    rise(clip('insights', {left: 960, top: 226, crop: [4, 414, 404, 278], scale: 2.1, touch: false, times: scrolled}), costs, {by: 120}),
    rise(clip('insights', {left: 960, top: 822, crop: [4, 716, 404, 116], scale: 2.1, touch: false, times: scrolled}), well, {by: 120}),
    // What matters most comes out of the phone.
    move(clip('insights', {left: 96, top: 420, crop: [12, 208, 388, 310], scale: 2.1, touch: false, times: [[0, 0]]}), {
      opacity: [[work, 0], [work + 0.12, 1]],
      scale: [[work, 0.77], [work + 0.7, 1, 'back']],
    }),
  );
});

// 7. Training.
scene('training', bar[13], bar[15], 'amber', (stage) => {
  const mistakes = said('training', 'mistakes') - 0.1;
  const chances = said('training', 'chances') - 0.45;
  stage.append(
    words('h2', 'Train what\nyou need', bar[13] + 0.4, {left: 130, top: 230}),
    rise(make('p', {left: 134, top: 520}, 'Mistakes come back, until you know better.'), mistakes, {by: 40}),
    rise(make('p', {left: 134, top: 590}, 'Missed chances become puzzles.'), chances + 0.3, {by: 40}),
    move(
      phone('training', {
        left: 1130,
        top: 90,
        scale: 1.55,
        sound: 0.4,
        times: [[mistakes - 0.9, 0], [mistakes + 0.3, mark('training', 'mistakes')], [mistakes + 1.9, mark('training', 'solve')], [mistakes + 3, 4.2]],
      }),
      {y: [[bar[13] + 0.3, 1000], [bar[13] + 1.3, 0, 'swift']], x: [[chances, 0], [chances + 0.7, 860, 'in']], rotate: [[chances, 0], [chances + 0.7, 9, 'in']]},
    ),
    move(phone('own', {left: 1130, top: 90, scale: 1.55, sound: 0.4, times: [[chances + 0.7, mark('own', 'list')], [chances + 1.7, mark('own', 'open')], [chances + 4.6, 6.6]]}), {
      y: [[chances + 0.25, 1000], [chances + 1.1, 0, 'swift']],
    }),
  );
}, {wave: 'right'});

// 8. Puzzles.
scene('puzzles', bar[15], bar[16], 'blue', (stage) => {
  const start = bar[15] + 0.9;
  const millions = said('puzzles', 'millions') - 0.35;
  const number = make('h1.count', {left: 124, top: 296, fontSize: 178});
  stage.append(
    rise(move(number, {number: [[bar[15] + 0.3, 0], [bar[15] + 1.9, 12000, 'swift'], [millions, 12000], [millions + 1.3, 6217718, 'swift']]}), bar[15] + 0.3),
    words('h2', 'puzzles', bar[15] + 0.6, {left: 130, top: 490}),
    rise(make('p', {left: 134, top: 660}, 'Picked to match your level'), bar[15] + 1.4, {by: 40}),
    rise(clip('puzzle', {left: 1000, top: 110, crop: phoneBoard, scale: 2.09, sound: 0.5, times: [[start, 0.6], [bar[16] + 1, 5.6]]}), bar[15] + 0.3, {by: 0, x: [[bar[15] + 0.3, 400], [bar[15] + 1.3, 0, 'swift']]}),
  );
});

// 9. Streak and Storm.
scene('runs', bar[16], bar[17], 'night', (stage) => {
  const at = bar[16];
  const race = said('runs', 'race') - 0.25;
  stage.append(
    move(make('div.group', {inset: 0}, words('h2', 'Streak', at + 0.2, {left: 150, top: 60}), rise(clip('streak', {left: 150, top: 230, crop: [0, 4, 412, 464], scale: 1.75, times: [[at, 0], [at + 5.5, 6.6]], sound: 0.25}), at + 0.15, {by: 300})), {
      opacity: [[race, 1], [race + 0.3, 0.35]],
    }),
    move(make('div.group', {inset: 0}, words('h2', 'Storm', race, {left: 1050, top: 60}), rise(clip('storm', {left: 1050, top: 230, crop: [0, 4, 412, 464], scale: 1.75, times: [[race, 0.5], [bar[17] + 1, 6.5]], sound: 0.25}), race - 0.1, {by: 300})), {}),
  );
});

// 10. Openings.
scene('openings', bar[17], bar[19], 'mist', (stage) => {
  const at = bar[17];
  const lines = said('openings', 'learn') - 0.4;
  const traps = said('openings', 'mind') - 0.4;
  const times = [[at + 0.6, 0.45], [lines, 3.4]];
  const mate = bar[19] - 1.15;
  stage.append(
    move(
      make(
        'div.group',
        {inset: 0},
        rise(clip('played', {left: 110, top: 110, crop: tabletBoard, scale: 1.215, touch: false, sound: 0.35, times}), at + 0.3, {by: 0, x: [[at + 0.3, -300], [at + 1.2, 0, 'swift']]}),
        words('h2', 'See what\nyou play', at + 0.5, {left: 1040, top: 100, fontSize: 108}),
        rise(clip('played', {left: 1040, top: 380, crop: [836, 244, 320, 250], scale: 2.4, times}), at + 0.6, {by: 200}),
      ),
      {opacity: [[lines + 0.1, 1], [lines + 0.35, 0]]},
    ),
    move(
      make(
        'div.group',
        {inset: 0},
        rise(clip('lines', {left: 110, top: 110, crop: phoneBoard, scale: 2.088, sound: 0.35, times: [[lines, 0.3], [traps + 0.3, 5.2]]}), lines, {by: 0, seconds: 0.4}),
        words('h2', 'Learn it\nby heart', lines + 0.15, {left: 1040, top: 380}),
      ),
      {opacity: [[traps + 0.1, 1], [traps + 0.35, 0]]},
    ),
    rise(clip('trap', {left: 110, top: 110, crop: phoneBoard, scale: 2.088, sound: 0.5, times: [[traps, 6.1], [mate, 9.35], [mate + 1, 10]]}), traps, {by: 0, seconds: 0.4}),
    words('h2', 'Mind\nthe traps', traps + 0.15, {left: 1040, top: 380}),
  );
}, {wave: 'right'});

// 11. Maia.
scene('maia', bar[19], bar[21], 'night', (stage) => {
  const at = bar[19];
  const slip = said('maia', 'mistakes');
  const pick = said('maia', 'pick') - 0.3;
  const play = [
    [at + 0.4, 3.2],
    [slip - 0.9, mark('maia', 'move11')],
    [slip + 1.6, 14.5],
    [bar[21] + 1, 15.5],
  ];
  stage.append(
    words('h2', 'Maia plays\nlike a person', at + 0.4, {left: 130, top: 170}),
    move(clip('maia', {left: 1000, top: 110, crop: phoneBoard, scale: 2.09, sound: 0.35, times: play}), {
      x: [[at + 0.4, 1000], [at + 1.3, 0, 'swift']],
    }),
    move(clip('maia', {left: 130, top: 500, crop: [0, 564, 330, 58], scale: 2.45, touch: false, times: play}), {
      opacity: [[slip + 0.5, 0], [slip + 0.8, 1], [pick, 1], [pick + 0.2, 0]],
      y: [[slip + 0.5, 50], [slip + 1.1, 0, 'swift']],
    }),
    rise(clip('maia', {left: 130, top: 480, crop: [0, 208, 412, 84], scale: 1.98, times: [[pick + 0.4, 0.6], [pick + 2.1, 2.4]]}), pick, {by: 80}),
    rise(make('p', {left: 134, top: 720}, 'With a clock, or without'), pick + 1.2, {by: 40}),
  );
});

// 12. The coach.
scene('coach', bar[21], bar[23], 'mist', (stage) => {
  const at = bar[21];
  const waits = said('coach', 'waits') - 0.35;
  const why = said('coach', 'why') - 0.35;
  const back = said('coach', 'take') - 0.1;
  const again = said('coach', 'think') - 0.1;
  const times = [
    [at + 0.5, 0.1],
    [waits - 0.8, mark('coach', 'blunder')],
    [waits, mark('coach', 'pause')],
    [back - 0.3, mark('coach', 'back') - 0.25],
    [back + 0.5, mark('coach', 'back') + 0.5],
    [again + 0.3, mark('coach', 'better')],
    [bar[23] + 0.5, 6.9],
  ];
  // What the app says is below the board.
  const says = (from, until) =>
    move(clip('coach', {left: 130, top: 640, crop: [0, 556, 370, 62], scale: 2.25, touch: false, times}), {
      opacity: [[from, 0], [from + 0.25, 1], [until, 1], [until + 0.2, 0]],
      y: [[from, 60], [from + 0.7, 0, 'swift']],
    });
  stage.append(
    move(words('h2', 'The game waits\nwhen you blunder', at + 0.4, {left: 130, top: 230, fontSize: 112}), {opacity: [[back, 1], [back + 0.2, 0]]}),
    words('h2', 'Take it back,\nthink again', back + 0.2, {left: 130, top: 230, fontSize: 112}),
    says(why, back),
    says(again + 1.2, bar[23] + 2),
    move(clip('coach', {left: 1000, top: 110, crop: phoneBoard, scale: 2.09, sound: 0.45, times}), {
      x: [[at + 0.4, 1000], [at + 1.3, 0, 'swift']],
    }),
  );
}, {wave: 'right'});

// 13. The bots.
scene('bots', bar[23], bar[24], 'blue', (stage) => {
  const at = bar[23];
  const copies = said('bots', 'copies') - 0.45;
  stage.append(
    move(
      make(
        'div.group',
        {inset: 0},
        words('h2', 'Eight bots, eight characters', at + 0.2, {left: 160, top: 110}),
        rise(clip('bots', {left: 160, top: 320, crop: [6, 158, 400, 182], scale: 4, touch: false, times: [[at + 0.4, 1.3], [copies, 4.9]]}), at + 0.3, {by: 200}),
      ),
      {y: [[copies, 0], [copies + 0.6, -1100, 'in']]},
    ),
    words('h2', 'Echo copies\nyour every\nmove', copies + 0.35, {left: 130, top: 330}),
    move(clip('echo', {left: 1000, top: 110, crop: phoneBoard, scale: 2.09, sound: 0.4, times: [[copies + 0.3, 1.4], [bar[24] + 1, 9.4]]}), {
      y: [[copies + 0.1, 1100], [copies + 0.9, 0, 'swift']],
    }),
  );
});

// 14. The program of 1948, and the strongest of all.
scene('classics', bar[24], bar[26], 'paper', (stage) => {
  const at = bar[24];
  const strong = said('classics', 'or') - 0.35;
  stage.append(
    move(
      make(
        'div.group',
        {inset: 0},
        words('h1', '1948', at + 0.4, {left: 122, top: 110, fontSize: 440}),
        rise(clip('bots', {left: 134, top: 620, crop: [8, 462, 390, 76], scale: 2.36, touch: false, times: [[0, 7.5]]}), said('classics', 'turing') - 0.3, {by: 80}),
        move(clip('turochamp', {left: 1130, top: 170, crop: phoneBoard, scale: 1.8, sound: 0.35, times: [[at + 0.6, 0.6], [strong + 0.5, 8.6]]}), {
          x: [[at + 0.4, 900], [at + 1.4, 0, 'swift']],
        }),
      ),
      {x: [[strong, 0], [strong + 0.6, -2000, 'in']]},
    ),
    words('h1', 'Or Stockfish itself', strong + 0.4, {left: 130, top: 190, fontSize: 190}),
    rise(clip('bots', {left: 130, top: 500, crop: [8, 226, 396, 84], scale: 4.2, times: [[strong + 0.9, 9.4], [strong + 2.3, 11.2]]}), strong + 0.35, {by: 200}),
  );
}, {wave: 'middle'});

// 15. Two players, and two bots.
scene('pairs', bar[26], bar[27], 'mist', (stage) => {
  const at = bar[26];
  const bots = said('pairs', 'or') - 0.3;
  const card = (take, title, left, start, times) =>
    move(
      make(
        'div.group',
        {left, top: 0, width: 800, height: 1080},
        make('h2.d', {left: 0, top: 48, fontSize: 96}, title),
        clip(take, {left: 0, top: 200, crop: [0, 0, 412, 424], scale: 1.94, sound: 0.4, times}),
      ),
      {y: [[start, 1100], [start + 0.8, 0, 'swift']]},
    );
  stage.append(
    // The board turns to whoever has to move.
    card('people', 'Play a friend', 130, at + 0.2, [[at + 0.7, 0.3], [bar[27] + 0.8, 5.2]]),
    card('match', 'Watch two bots', 990, bots, [[bots + 0.2, 1.2], [bar[27] - 0.35, mark('match', 'mate')], [bar[27] + 1, 5]]),
  );
});

// 16. Books.
scene('books', bar[27], bar[28], 'paper', (stage) => {
  const at = bar[27];
  const turns = [[at + 0.5, 2.9], [bar[28] + 1, 8.4]];
  stage.append(
    move(clip('book', {left: 110, top: 110, crop: [104, 80, 692, 692], scale: 1.243, touch: false, sound: 0.35, times: turns}), {
      x: [[at + 0.3, -1000], [at + 1.1, 0, 'swift']],
    }),
    words('h2', 'The board\nfollows the text', said('books', 'board') - 0.5, {left: 1030, top: 104, fontSize: 104}),
    rise(clip('book', {name: 'clip.fade', left: 1030, top: 384, crop: [104, 890, 692, 262], scale: 1.13, touch: false, times: turns}), at + 0.5, {by: 200}),
    rise(make('p', {left: 1034, top: 760}, 'Three books are free,\none of them by Capablanca'), said('books', 'text') - 0.2, {by: 40, seconds: 0.6}),
  );
});

// 17. The board.
scene('board', bar[28], bar[31], 'night', (stage) => {
  const at = bar[28];
  const editor = said('board', 'set') - 0.35;
  const engine = said('board', 'ask') - 0.35;
  const signs = said('board', 'signs') - 0.45;
  const scale = 1.13;
  const part = (take, from, until, times) =>
    move(clip(take, {scale, sound: 0.4, times}), {
      opacity: [[from, 0], [from + 0.2, 1], [until + 0.25, 1], [until + 0.26, 0]],
    });
  const idea = said('board', 'idea');
  const frame = make('div.window', {left: 169, top: 176, width: 1400 * scale, height: 760 * scale + 44}, ...[24, 50, 76].map((x) => make('u', {left: x})));
  frame.append(
    part('idea', 0, editor, [[idea - 0.3, 0.45], [idea + 1.9, 3.1]]),
    part('editor', editor, engine, [[editor + 0.2, 0.25], [engine, 4.2]]),
    part('engine', engine, signs, [[engine + 0.5, 0.35], [engine + 0.8, 0.6], [signs + 1, 5.6]]),
    part('marks', signs, end, [[signs + 0.3, 0.2], [bar[31] + 1, 4.2]]),
  );
  const title = (text, from, until) => move(words('h2', text, from + 0.05, {left: 0, width: 1920, top: 48, fontSize: 104, textAlign: 'center'}), {opacity: [[until - 0.02, 1], [until + 0.15, 0]]});
  stage.append(
    move(frame, {y: [[at + 0.3, 1000], [at + 1.3, 0, 'swift']]}),
    title('And always, the board', at + 0.5, idea - 0.45),
    title('Try an idea', idea - 0.35, editor),
    title('Set up any position', editor + 0.05, engine),
    title('Ask Stockfish', engine + 0.05, signs),
    title('See what is pinned or trapped', signs + 0.05, end),
    move(clip('engine', {left: 900, top: 690, crop: [968, 508, 404, 142], scale: 2.35, touch: false, times: [[engine + 0.5, 0.35], [engine + 0.8, 0.6], [signs + 1, 5.6]]}), {
      opacity: [[engine + 1.1, 0], [engine + 1.4, 1], [signs - 0.05, 1], [signs + 0.1, 0]],
      y: [[engine + 1.1, 80], [engine + 1.8, 0, 'swift']],
    }),
  );
});

// 18. All the boards.
scene('designs', bar[31], bar[33], 'night', (stage) => {
  const at = bar[31];
  const wide = said('designs', 'and') - 0.2;
  const tile = 120;
  const columns = 20;
  const middle = [9, 4];
  const near = 860 / tile;
  const wall = make('div.group', {left: 0, top: 0, width: columns * tile, height: 9 * tile, transformOrigin: '0 0'});
  // The first picture is the board that the app starts with. Then there is one of each.
  const picture = (index) => ({crop: [0, 64, 412, 412], scale: tile / 412, touch: false, times: [[0, index / 60]], name: 'clip.plain'});
  const chosen = [0, 2, 14, 27, 42, 63, 89, 98, 109, 123, 138, 165, 172, 180];
  const flips = chosen.flatMap((index, step) => {
    const time = at + 0.9 + step * ((wide - at - 0.9) / chosen.length);
    return [[time - 0.001, (chosen[step - 1] ?? 0) / 60], [time, index / 60]];
  });
  for (let index = 0; index < columns * 9; index++) {
    const [column, row] = [index % columns, Math.floor(index / columns)];
    const place = {left: column * tile, top: row * tile};
    const isMiddle = column === middle[0] && row === middle[1];
    if (isMiddle) {
      wall.append(clip('designs', {...picture(0), ...place, times: flips, zIndex: 1}));
    } else {
      const delay = Math.hypot(column - middle[0], row - middle[1]) * 0.09;
      wall.append(move(clip('designs', {...picture(index), ...place}), {
        opacity: [[wide + delay, 0], [wide + delay + 0.25, 1]],
        scale: [[wide + delay, 0.6], [wide + delay + 0.45, 1, 'back']],
      }));
    }
  }
  // Where the middle of the stage is, when the board in the middle is there.
  const x = (left, scale) => left - (middle[0] + 0.5) * tile * scale;
  const y = (top, scale) => top - (middle[1] + 0.5) * tile * scale;
  stage.append(
    move(words('h2', 'Make it\nyours', at + 0.4, {left: 130, top: 400, fontSize: 150}), {opacity: [[wide - 0.15, 1], [wide + 0.15, 0]]}),
    move(wall, {
      scale: [[wide, near], [wide + 2.2, 1]],
      x: [[at + 0.4, x(2500, near)], [at + 1.3, x(1410, near), 'swift'], [wide, x(1410, near)], [wide + 2.2, x(900, 1)]],
      y: [[wide, y(540, near)], [wide + 2.2, y(540, 1)]],
      // As a camera would see it. It also keeps the film small.
      blur: [[wide + 0.3, 0], [wide + 1, 1], [wide + 1.5, 1.6], [wide + 2.2, 0]],
    }),
    move(make('div.shadow', {background: 'radial-gradient(60% 40%, #0c0e12d9, #0c0e1200)'}), {opacity: [[wide + 2.2, 0], [wide + 2.8, 1]]}),
    words('h2', '180 boards and 140 sets of pieces', wide + 2.3, {left: 0, width: 1920, top: 410, textAlign: 'center', fontSize: 104, step: 0.09}),
    rise(make('div.chips', {left: 0, width: 1920, top: 580}, ...['Dark or light', 'Five sets of sounds', 'Large text', 'Screen readers'].map((text) => make('span', {}, text))), wide + 3.4, {by: 50}),
  );
});

// 19. Every device.
scene('devices', bar[33], bar[34], 'blue', (stage) => {
  const at = bar[33];
  const show = (word) => said('devices', word) - 0.35;
  const desktop = make('div.window', {left: 316, top: 230, width: 1400 * 0.92, height: 760 * 0.92 + 44}, ...[24, 50, 76].map((x) => make('u', {left: x})), clip('engine', {scale: 0.92, touch: false, times: [[at, 4], [at + 5, 6.5]]}));
  const tablet = make('div.phone.tablet', {left: 60, top: 470}, clip('report', {scale: 0.62, touch: false, times: [[0, 5.2]]}));
  const small = make('div.phone', {left: 1450, top: 300}, clip('insights', {scale: 0.82, touch: false, times: [[at + 1, 0], [at + 5, 3]]}));
  stage.append(
    words('h2', 'Phone, tablet and computer', at + 0.3, {left: 0, width: 1920, top: 66, textAlign: 'center', step: 0.35}),
    move(desktop, {y: [[show('computer'), 1000], [show('computer') + 0.9, 0, 'swift']]}),
    move(tablet, {y: [[show('tablet'), 800], [show('tablet') + 0.9, 0, 'swift']]}),
    move(small, {y: [[show('phone'), 900], [show('phone') + 0.9, 0, 'swift']]}),
  );
});

// 20. The promise.
scene('promise', bar[34], bar[35], 'mist', (stage) => {
  // Each promise stands beside a piece on its square.
  const line = (text, word, piece, column, row) => {
    const at = said('promise', word) - 0.15;
    const image = make('img', {src: `/third_party/chessground/assets/piece_sets/cburnett/4.0x/${piece}.webp`, left: column * square + 10, top: row * square + 10, width: 220, height: 220});
    sound(at + 0.12, 'wood/move', 0.4);
    return [
      move(image, {opacity: [[at - 0.05, 0], [at + 0.05, 1]], y: [[at - 0.05, -70], [at + 0.13, 0, 'in']], scale: [[at - 0.05, 1.25], [at + 0.13, 1, 'in']]}),
      words('h2', text, at, {left: (column + 1) * square + 24, top: row * square + 62, fontSize: 108, step: 0.08}),
    ];
  };
  stage.append(
    ...line('No account', 'account', 'wK', 0, 1),
    ...line('No ads', 'ads', 'bQ', 4, 1),
    ...line('Works offline', 'works', 'wR', 2, 3),
  );
}, {wave: 'middle'});

// 21. The name again.
scene('end', bar[35], end, 'blue', (stage) => {
  const at = bar[35] + 0.1;
  const logo = make('img', {src: '/site/mark.svg', left: 500, top: 258, height: 250});
  stage.append(
    move(logo, {scale: [[at, 0.3], [at + 0.7, 1, 'back']], opacity: [[at, 0], [at + 0.15, 1]]}),
    words('h1', 'RookLab', at + 0.2, {left: 760, top: 276, fontSize: 214}),
    words('p', 'Free, and open source', said('end', 'free') - 0.1, {left: 0, width: 1920, top: 590, textAlign: 'center', fontSize: 72, fontWeight: 600, step: 0.1}),
    rise(make('p.accent', {left: 0, width: 1920, top: 730, textAlign: 'center', fontSize: 56, fontWeight: 700}, 'rooklab.mansour.co.nz'), said('end', 'open') + 0.1, {by: 30}),
    rise(make('p', {left: 0, width: 1920, top: 830, textAlign: 'center', fontSize: 42}, 'Android · Windows · macOS · Linux'), said('end', 'source') + 0.3, {by: 30}),
  );
}, {wave: 'middle'});

await begin(end);
