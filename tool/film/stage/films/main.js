// The film about everything: play, puzzles from one's own games, the analysis, Woodpecker and spaced repetition.
import {clip, make, mark, move, rise, scene, sound, square, words} from '../stage.js';
import {begin, desktop, during, ending, line, long, opening, phone, phoneBoard, prepare, run, said, slide, tabletBoard, text} from '../parts.js';

await prepare('main', ['today', 'maia', 'help', 'bots', 'games', 'own', 'report', 'pecker', 'cycles', 'rhythm', 'memory', 'marks', 'insights']);
const {bar} = long;

scene('title', 0, bar[2], 'blue', (stage) => {
  const at = bar[1] - 0.2;
  const logo = make('img', {src: '/site/mark.svg', left: 352, top: 300, height: 292});
  stage.append(
    move(logo, {scale: [[at, 0.3], [at + 0.6, 1, 'back']], rotate: [[at, -14], [at + 0.6, 0, 'back']], opacity: [[at, 0], [at + 0.15, 1]]}),
    words('h1', 'RookLab', at + 0.15, {left: 656, top: 322, fontSize: 250}),
    words('p', 'Play chess. Get better at it.', said('title', 'play') - 0.1, {left: 0, width: 1920, textAlign: 'center', top: 690, fontSize: 72, fontWeight: 550, step: 0.14}),
  );
}, {opens: false});

// 1. Play.
scene('play', bar[2], bar[4], 'night', (stage) => {
  const at = bar[2];
  stage.append(
    words('h2', 'Play Maia,\nwho plays\nlike a person', at + 0.35, {left: 130, top: 130}),
    rise(make('p', {left: 134, top: 540}, 'Mistakes included'), at + 3.4, {by: 40}),
    slide(clip('maia', {left: 1000, top: 110, crop: phoneBoard, scale: 2.09, sound: 0.35, times: run(at + 0.5, mark('maia', 'move7') - 0.4, {speed: 1.25})}), at + 0.25),
  );
});

scene('choose', bar[4], bar[5], 'mist', (stage) => {
  const at = bar[4];
  const help = said('play', 'help') - 1.2;
  stage.append(
    words('h2', 'Your rules', at + 0.1, {left: 130, top: 100}),
    rise(clip('maia', {left: 130, top: 330, crop: [0, 276, 412, 84], scale: 2.1, times: [[at + 0.1, 0.6], [at + 1.9, 2.4]]}), at + 0.15, {by: 120}),
    rise(make('div.chips', {left: 130, top: 590}, ...['Any rating', 'Any clock'].map((it) => make('span', {}, it))), said('play', 'clock') - 0.2, {by: 50}),
    rise(make('div.chips', {left: 130, top: 700}, make('span', {}, 'As much help as you like')), help + 0.9, {by: 50}),
    slide(phone('help', {left: 1220, top: 90, sound: 0.3, times: [[help, mark('help', 'switch1') - 0.2], [help + 3, mark('help', 'switch3') + 0.6]]}), at + 0.15, {from: 'below'}),
  );
}, {wave: 'right'});

scene('bots', bar[5], bar[7], 'blue', (stage) => {
  const at = bar[5];
  const strong = said('play', 'or') - 0.35;
  stage.append(
    move(make('div.group', {inset: 0},
      words('h2', 'Eight bots, eight characters', at + 0.2, {left: 160, top: 110}),
      rise(clip('bots', {left: 160, top: 320, crop: [6, 226, 400, 182], scale: 4, touch: false, times: [[at + 0.4, 1.3], [strong, 4.9]]}), at + 0.3, {by: 200}),
    ), {x: [[strong, 0], [strong + 0.55, -2000, 'in']]}),
    words('h1', 'Or Stockfish itself', strong + 0.35, {left: 130, top: 190, fontSize: 190}),
    rise(clip('bots', {left: 130, top: 500, crop: [8, 294, 396, 84], scale: 4.2, times: [[strong + 0.7, mark('bots', 'level') - 0.1], [strong + 2, mark('bots', 'level') + 1.3]]}), strong + 0.3, {by: 200}),
  );
});

// 2. Puzzles from one's own games.
scene('name', bar[7], bar[9], 'mist', (stage) => {
  const at = bar[7];
  const type = said('extract', 'type');
  stage.append(
    ...text('Your games\nare full of\npuzzles', at + 0.35, {top: 200, lines: [['From Lichess or Chess.com', said('extract', 'lee') - 0.2]]}),
    slide(phone('games', {left: 1120, top: 90, sound: 0.4, times: [
      [type - 0.5, 0.1], [type + 0.3, mark('games', 'type')], [type + 2.2, mark('games', 'show')], [type + 3, mark('games', 'games')], [type + 6, mark('games', 'games') + 2.6],
    ]}), at + 0.3),
  );
});

scene('extract', bar[9], bar[11], 'amber', (stage) => {
  const at = bar[9];
  stage.append(
    slide(phone('own', {left: 200, top: 90, sound: 0.45, times: [[at + 1, mark('own', 'list')], [at + 2, mark('own', 'open')], [at + 12, mark('own', 'open') + 10]]}), at + 0.25, {from: 'left'}),
    ...text('Missed chances\nbecome puzzles', at + 0.35, {left: 1010, top: 260, size: 104, lines: [['Found by the app, made for you', said('extract', 'made') - 0.1]]}),
  );
}, {wave: 'right'});

// 3. The analysis.
scene('offline', bar[11], bar[14], 'mist', (stage) => {
  const at = bar[11];
  const turned = said('offline', 'turned');
  const why = said('offline', 'why') - 0.25;
  const see = said('offline', 'see') - 0.2;
  const times = [[at + 0.6, mark('report', 'open') + 0.1], [see - 0.1, mark('report', 'chart')], [turned + 0.5, mark('report', 'why') - 0.5], [why, mark('report', 'why')], [why + 0.7, mark('report', 'why') + 0.6], [bar[14] + 1, mark('report', 'why') + 3]];
  const part = (top, scale, crop) => clip('report', {left: 1010, top, scale, crop, touch: false, times});
  stage.append(
    slide(clip('report', {left: 90, top: 118, crop: tabletBoard, scale: 1.091, touch: false, sound: 0.2, times}), at + 0.25, {from: 'left'}),
    move(clip('report', {left: 940, top: 118, crop: [802, 24, 12, 772], scale: 1.091, touch: false, times, borderRadius: 5}), {opacity: [[see, 0], [see + 0.3, 1]]}),
    during(make('div.group', {inset: 0}, ...text('Analysis\nthat works\noffline', at + 0.35, {left: 1010, top: 150, size: 118})), at, see),
    during(make('div.chips', {left: 1010, top: 640}, ...['On your device', 'No internet'].map((it) => make('span', {}, it))), said('offline', 'own') - 0.2, see),
    // The analysis of the app, as it goes on.
    during(clip('report', {left: 1010, top: 770, scale: 2.4, crop: [828, 382, 320, 54], touch: false, times: [[at + 1.2, mark('report', 'open') + 0.4], [see, 1.75]]}), at + 1.2, see),
    words('h2', 'See where\nit turned', see + 0.1, {left: 1010, top: 96, fontSize: 112}),
    during(part(390, 2.5, [828, 132, 320, 114]), see + 0.1, why),
    during(part(716, 2.5, [828, 582, 320, 116]), turned, why),
    move(part(350, 2.15, [828, 132, 320, 310]), {opacity: [[why + 0.05, 0], [why + 0.3, 1]], y: [[why + 0.05, 70], [why + 0.8, 0, 'swift']]}),
  );
});

// 4. Woodpecker.
scene('woodpecker', bar[14], bar[17], 'amber', (stage) => {
  const at = bar[14];
  const until = said('woodpecker', 'until') - 0.3;
  stage.append(
    ...text('Woodpecker', at + 0.35, {top: 260, size: 132, lines: [['The same puzzles, again and again', said('woodpecker', 'again') - 0.3], ['Faster each time', said('woodpecker', 'faster') - 0.1]], gap: 74}),
    move(phone('pecker', {left: 1120, top: 90, sound: 0.4, times: run(at + 0.7, 0.2, {speed: 1.3})}), {x: [[at + 0.25, 1100], [at + 1.2, 0, 'swift'], [until, 0], [until + 0.6, 1000, 'in']]}),
    slide(phone('cycles', {left: 1120, top: 90, touch: false, times: [[until + 0.8, 0.4], [until + 1.2, mark('cycles', 'scroll')], [until + 5, mark('cycles', 'scroll') + 2.8]]}), until + 0.25, {from: 'below'}),
  );
});

// 5. Spaced repetition.
scene('spaced', bar[17], bar[20], 'blue', (stage) => {
  const at = bar[17];
  const after = said('spaced', 'after') - 0.3;
  stage.append(
    slide(phone('rhythm', {left: 200, top: 90, sound: 0.4, times: run(at + 0.7, 0.2, {speed: 1.15})}), at + 0.25, {from: 'left'}),
    ...text('Spaced\nrepetition', at + 0.35, {left: 1010, top: 130, size: 132, lines: [['Each puzzle comes back in time', said('spaced', 'comes') - 0.2]]}),
    ...['Days', 'Weeks', 'Months'].map((it, index) => {
      const when = said('spaced', it) - 0.15;
      return move(make('div.chips', {left: 1014 + [0, 200, 440][index], top: 620}, make('span', {}, it)), {opacity: [[when, 0], [when + 0.15, 1]], scale: [[when, 0.5], [when + 0.5, 1, 'back']]});
    }),
  );
}, {wave: 'right'});

// 6. Every device, and the promise.
scene('devices', bar[20], bar[21] + 2.3, 'mist', (stage) => {
  const show = (word) => said('devices', word) - 0.35;
  const tablet = make('div.phone.tablet', {left: 60, top: 470}, clip('report', {scale: 0.62, touch: false, times: [[0, mark('report', 'why') - 0.5]]}));
  const small = make('div.phone', {left: 1450, top: 300}, clip('today', {scale: 0.82, touch: false, times: [[0, 0.2]]}));
  stage.append(
    words('h2', 'Phone, tablet and computer', bar[20] + 0.3, {left: 0, width: 1920, top: 66, textAlign: 'center', step: 0.35}),
    move(desktop('marks', {left: 316, top: 230, width: 1288, touch: false, times: run(bar[20], 1.5)}), {y: [[show('computer'), 1000], [show('computer') + 0.9, 0, 'swift']]}),
    move(tablet, {y: [[show('tablet'), 800], [show('tablet') + 0.9, 0, 'swift']]}),
    move(small, {y: [[show('phone'), 900], [show('phone') + 0.9, 0, 'swift']]}),
  );
});

scene('promise', bar[21] + 2.3, bar[23], 'night', (stage) => {
  const row = (text, word, piece, column, line) => {
    const at = said('promise', word) - 0.15;
    const image = make('img', {src: `/third_party/chessground/assets/piece_sets/cburnett/4.0x/${piece}.webp`, left: column * square + 10, top: line * square + 10, width: 220, height: 220});
    sound(at + 0.12, 'wood/move', 0.4);
    return [
      move(image, {opacity: [[at - 0.05, 0], [at + 0.05, 1]], y: [[at - 0.05, -70], [at + 0.13, 0, 'in']], scale: [[at - 0.05, 1.25], [at + 0.13, 1, 'in']]}),
      words('h2', text, at, {left: (column + 1) * square + 24, top: line * square + 62, fontSize: 108, step: 0.08}),
    ];
  };
  stage.append(...row('No account', 'account', 'wK', 0, 1), ...row('No ads', 'ads', 'wQ', 4, 1), ...row('Nothing to pay', 'nothing', 'wR', 2, 3));
}, {wave: 'middle'});

ending(bar[23]);
await begin(long);
