// The page "Games": how they get there, what the analysis says, and what comes of it.
import {clip, make, mark, move, rise, scene, words} from '../stage.js';
import {begin, during, ending, line, opening, phone, phoneBoard, prepare, run, said, short, slide, tabletBoard, text} from '../parts.js';

await prepare('games', ['games', 'player', 'played', 'report', 'practice', 'insights', 'own']);
const {bar} = short;

opening('Games', 'Your own are the best teachers', bar[2], 'blue', (stage) => {
  stage.append(slide(phone('player', {left: 1240, top: 90, touch: false, times: [[0, 0]]}), 0.5, {from: 'below'}));
});

scene('add', bar[2], bar[4], 'mist', (stage) => {
  const type = said('add', 'type');
  const there = said('add', 'there') - 0.3;
  stage.append(
    ...text('All your\ngames', bar[2] + 0.3, {top: 230, lines: [['From Lichess', said('add', 'lee') - 0.2], ['From Chess.com', said('add', 'dot') - 0.5], ['From a PGN file', said('add', 'p') - 0.2]], gap: 74}),
    slide(phone('games', {left: 1120, top: 90, sound: 0.4, times: [
      [type - 0.1, 0.1], [type + 0.7, mark('games', 'type')], [there - 0.3, mark('games', 'show')], [there + 0.6, mark('games', 'games')], [there + 4, mark('games', 'games') + 2.6],
    ]}), bar[2] + 0.3),
  );
});

scene('player', bar[4], bar[6], 'night', (stage) => {
  const at = bar[4];
  const plays = said('player', 'see') - 0.2;
  const rating = said('player', 'how') - 0.2;
  stage.append(
    words('h2', 'A page\nfor every\nplayer', at + 0.3, {left: 110, top: 230, fontSize: 116}),
    slide(phone('player', {left: 680, top: 110, scale: 1.38, touch: true, sound: 0.3, times: [[said('player', 'filter') - 0.7, mark('player', 'filter') - 0.3], [rating, mark('player', 'filter') + 1.5], [rating + 0.05, mark('player', 'ratings')], [rating + 3, mark('player', 'ratings') + 1.5]]}), at + 0.3, {from: 'below'}),
    slide(phone('played', {left: 1306, top: 110, scale: 1.38, sound: 0.25, times: run(plays, mark('played', 'e4') - 0.5, {speed: 1.1})}), plays - 0.2, {from: 'below'}),
  );
}, {wave: 'right'});

scene('report', bar[6], bar[8], 'mist', (stage) => {
  const at = bar[6];
  const runs = said('report', 'runs') - 0.3;
  const times = [[at + 0.6, mark('report', 'open') + 0.1], [runs, mark('report', 'chart')], [runs + 4, mark('report', 'chart') + 2.4]];
  stage.append(
    slide(clip('report', {left: 90, top: 118, crop: tabletBoard, scale: 1.091, touch: false, sound: 0.2, times}), at + 0.25, {from: 'left'}),
    move(clip('report', {left: 940, top: 118, crop: [802, 24, 12, 772], scale: 1.091, touch: false, times, borderRadius: 5}), {opacity: [[runs - 0.2, 0], [runs + 0.1, 1]]}),
    ...text('Every move,\nanalysed', at + 0.3, {left: 1010, top: 96, size: 112}),
    rise(clip('report', {left: 1010, top: 400, crop: [828, 132, 320, 114], scale: 2.5, touch: false, times}), at + 1.6, {by: 80}),
    rise(make('div.chips', {left: 1010, top: 760}, ...['On your device', 'No internet'].map((it) => make('span', {}, it))), said('report', 'device') - 0.2, {by: 50}),
  );
});

scene('why', bar[8], bar[10], 'night', (stage) => {
  const at = bar[8];
  const turned = said('why', 'turned');
  const why = said('why', 'why') - 0.1;
  const times = [[at + 0.3, mark('report', 'chart') + 0.3], [turned + 0.5, mark('report', 'why') - 0.5], [why, mark('report', 'why')], [why + 0.7, mark('report', 'why') + 0.6], [bar[10] + 1, mark('report', 'why') + 3]];
  const part = (top, scale, crop) => clip('report', {left: 1010, top, scale, crop, touch: false, times});
  stage.append(
    clip('report', {left: 90, top: 118, crop: tabletBoard, scale: 1.091, touch: false, sound: 0.2, times}),
    clip('report', {left: 940, top: 118, crop: [802, 24, 12, 772], scale: 1.091, touch: false, times, borderRadius: 5}),
    ...text('See where\nit turned', at + 0.3, {left: 1010, top: 96, size: 112}),
    during(part(390, 2.5, [828, 132, 320, 114]), at + 0.3, why),
    during(part(716, 2.5, [828, 582, 320, 116]), turned + 0.2, why),
    move(part(350, 2.15, [828, 132, 320, 310]), {opacity: [[why + 0.05, 0], [why + 0.3, 1]], y: [[why + 0.05, 70], [why + 0.8, 0, 'swift']]}),
  );
}, {wave: 'middle'});

scene('practice', bar[10], bar[12], 'blue', (stage) => {
  const at = bar[10];
  const found = said('practice', 'find') + 0.2;
  const times = [[found - 1.6, 0], [found - 0.35, mark('practice', 'move')], [found + 0.4, mark('practice', 'found')], [found + 2.8, mark('practice', 'found') + 1.8]];
  stage.append(
    slide(phone('practice', {left: 200, top: 90, sound: 0.5, times}), at + 0.25, {from: 'left'}),
    ...text('A second\nchance', at + 0.4, {left: 1010, top: 220, lines: [['The same position. A better move.', said('practice', 'same') - 0.2]]}),
    move(clip('practice', {left: 1010, top: 690, crop: [4, 474, 330, 38], scale: 2.45, touch: false, times}), {opacity: [[found + 0.2, 0], [found + 0.45, 1]], scale: [[found + 0.2, 0.8], [found + 0.75, 1, 'back']]}),
  );
});

scene('insights', bar[12], bar[14], 'amber', (stage) => {
  const at = bar[12];
  const costs = said('insights', 'costs') - 0.35;
  const work = said('insights', 'work') - 0.4;
  const end = mark('insights', 'scroll') + 1.8;
  stage.append(
    slide(phone('insights', {left: 130, top: 90, touch: false, times: [[0, 0]]}), at + 0.3, {from: 'below'}),
    ...text('See the pattern', at + 0.5, {left: 960, top: 62, size: 112}),
    rise(clip('insights', {left: 960, top: 226, crop: [4, 322, 404, 272], scale: 2.1, touch: false, times: [[0, end]]}), costs, {by: 120}),
    move(clip('insights', {left: 96, top: 400, crop: [12, 112, 388, 262], scale: 2, touch: false, times: [[0, 0]]}), {opacity: [[work, 0], [work + 0.12, 1]], scale: [[work, 0.77], [work + 0.7, 1, 'back']]}),
  );
}, {wave: 'right'});

scene('own', bar[14], bar[16], 'blue', (stage) => {
  const at = bar[14];
  stage.append(
    ...text('Your games,\nyour puzzles', at + 0.3, {lines: [['Made from the chances that you missed', said('own', 'chances') - 0.1]]}),
    slide(phone('own', {left: 1120, top: 90, sound: 0.4, times: [[at + 1.2, mark('own', 'list')], [at + 2.4, mark('own', 'open')], [at + 12, mark('own', 'open') + 9.6]]}), at + 0.25),
  );
});

ending(bar[16]);
await begin(short);
