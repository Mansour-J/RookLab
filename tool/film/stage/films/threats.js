// Threats and key elements: the signs on the board, what they mean, and where one sees them.
import {clip, make, mark, move, rise, scene, words} from '../stage.js';
import {begin, desktop, ending, goUp, opening, phone, phoneBoard, prepare, run, said, short, slide, text} from '../parts.js';

await prepare('threats', ['redsigns', 'bluesigns', 'marks', 'signsinplay', 'choose']);
const {bar} = short;

/** The board of an example. */
const example = [16, 108, 380, 380];

opening('Threats and\nkey elements', '', bar[2], 'night', (stage) => {
  stage.append(
    rise(make('p', {left: 134, top: 730, fontSize: 60, fontWeight: 550}, 'Signs for what is easy to miss'), said('title', 'signs') - 0.1, {by: 40}),
    slide(phone('signsinplay', {left: 1240, top: 90, touch: false, times: [[0, 0.5]]}), 0.5, {from: 'below'}),
  );
});

scene('undefended', bar[2], bar[4], 'mist', (stage) => {
  const at = bar[2];
  const knight = said('undefended', 'nothing');
  stage.append(
    slide(clip('redsigns', {left: 110, top: 110, crop: example, scale: 2.26, touch: false, times: [[0, mark('redsigns', 'undefended') + 0.9]]}), at + 0.25, {from: 'left'}),
    ...text('Red signs\nare threats', at + 0.35, {left: 1040, top: 170, lines: [['Nothing protects the knight on d4', knight - 0.1], ['The rook on d8 can take it', said('undefended', 'rook') - 0.2]], gap: 74}),
    rise(clip('redsigns', {left: 1040, top: 660, crop: [8, 62, 396, 44], scale: 2, touch: false, times: [[0, mark('redsigns', 'undefended') + 0.9]]}), knight + 0.3, {by: 80}),
  );
});

scene('threats', bar[4], bar[6], 'night', (stage) => {
  const mate = said('threats', 'mate') - 0.5;
  const attack = said('threats', 'discovered') - 0.35;
  const best = said('threats', 'best') - 0.5;
  const card = (kind, title, left, from) => slide(
    make('div.group', {left, top: 0, width: 560, height: 1080},
      make('h2.d', {left: 0, top: 226, fontSize: 58}, title),
      clip('redsigns', {left: 0, top: 322, crop: example, scale: 1.45, touch: false, times: [[0, mark('redsigns', kind) + 0.9]]}),
    ), from, {from: 'below'});
  stage.append(words('h2', 'What could happen next', bar[4] + 0.25, {left: 104, top: 64, fontSize: 104}));
  stage.append(card('mateThreat', 'Mate threat', 104, mate), card('discoveredAttack', 'Discovered attack', 685, attack), card('bestMove', 'Their best move', 1266, best));
}, {wave: 'right'});

scene('keys', bar[6], bar[8], 'blue', (stage) => {
  const at = bar[6];
  const pinned = at + 1;
  const trapped = said('keys', 'and') - 0.2;
  const card = (kind, title, left, from) => slide(
    make('div.group', {left, top: 0, width: 660, height: 1080},
      clip('bluesigns', {left: 0, top: 300, crop: example, scale: 1.72, touch: false, times: [[0, mark('bluesigns', kind) + 0.9]]}),
      make('h2.d', {left: 0, top: 210, fontSize: 64}, title),
    ), from, {from: 'below'});
  stage.append(
    words('h2', 'Blue signs are key elements', at + 0.25, {left: 130, top: 56, fontSize: 108}),
    card('pin', 'Pinned', 230, pinned),
    card('trapped', 'Trapped', 1040, trapped),
  );
});

scene('pawns', bar[8], bar[10], 'mist', (stage) => {
  const weak = bar[8] + 0.35;
  const passed = said('pawns', 'passed') - 0.3;
  const squares = said('pawns', 'squares') - 0.9;
  const card = (kind, title, left, from) => slide(
    make('div.group', {left, top: 0, width: 560, height: 1080},
      make('h2.d', {left: 0, top: 226, fontSize: 58}, title),
      clip('bluesigns', {left: 0, top: 322, crop: example, scale: 1.45, touch: false, times: [[0, mark('bluesigns', kind) + 0.9]]}),
    ), from, {from: 'below'});
  stage.append(words('h2', 'What makes a position good or bad', bar[8] + 0.25, {left: 104, top: 64, fontSize: 104}));
  stage.append(card('backwardPawn', 'Backward pawn', 104, weak), card('passedPawn', 'Passed pawn', 685, passed), card('mobility', 'Squares to go to', 1266, squares));
}, {wave: 'middle'});

scene('board', bar[10], bar[12], 'night', (stage) => {
  const at = bar[10];
  stage.append(
    move(desktop('marks', {left: 170, top: 190, width: 1580, sound: 0.4, times: [[at + 0.8, 0.3], [said('board', 'follow') - 0.2, mark('marks', 'next')], [bar[12] + 1, mark('marks', 'next') + 3.6]]}), {y: [[at + 0.25, 1000], [at + 1.2, 0, 'swift']]}),
    words('h2', 'The signs follow every move', at + 0.4, {left: 0, width: 1920, top: 48, fontSize: 104, textAlign: 'center'}),
  );
}, {wave: 'right'});

scene('playing', bar[12], bar[14], 'blue', (stage) => {
  const at = bar[12];
  stage.append(
    slide(clip('signsinplay', {left: 1000, top: 110, crop: phoneBoard, scale: 2.09, sound: 0.45, times: run(at + 0.7, mark('signsinplay', 'moves') - 0.5, {speed: 1.15})}), at + 0.25),
    ...text('Help while\nyou play', at + 0.35, {top: 230, lines: [['In games against the computer', said('playing', 'while') + 0.2], ['Or when you retry a mistake', said('playing', 'or') - 0.1]], gap: 74}),
  );
});

scene('choose', bar[14], bar[16], 'amber', (stage) => {
  const at = bar[14];
  const begins = said('choose', 'begin');
  stage.append(
    goUp(slide(phone('choose', {left: 200, top: 90, sound: 0.35, times: [[begins - 0.3, 0.5], [begins + 0.3, mark('choose', 'open')], [begins + 8, mark('choose', 'open') + 7.7]]}), at + 0.25, {from: 'left'}), said('choose', 'example') + 0.9, 400),
    ...text('You choose\nthe signs', at + 0.35, {left: 1010, top: 230, lines: [['Begin with one or two kinds', said('choose', 'one') - 0.2], ['Each comes with an example', said('choose', 'example') - 0.9]], gap: 74}),
  );
}, {wave: 'right'});

ending(bar[16]);
await begin(short);
