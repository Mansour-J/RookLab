// The page "Play": everybody that one can play against, and how much help there is.
import {clip, make, mark, move, rise, scene, words} from '../stage.js';
import {begin, during, ending, line, opening, phone, phoneBoard, prepare, run, said, short, slide, text} from '../parts.js';

await prepare('play', ['maia', 'setup', 'bots', 'echo', 'turochamp', 'coach', 'help', 'helped', 'people', 'match']);
const {bar} = short;

opening('Play', 'There is always somebody\nto play against', bar[2], 'blue', (stage) => {
  stage.append(slide(phone('maia', {left: 1240, top: 90, touch: false, times: [[0, 0]]}), 0.5, {from: 'below'}));
});

scene('maia', bar[2], bar[4], 'night', (stage) => {
  const at = bar[2];
  const pick = said('maia', 'pick') - 0.2;
  const play = mark('maia', 'move7') - 0.4;
  stage.append(
    words('h2', 'Maia plays\nlike a person', at + 0.3, {left: 130, top: 200}),
    rise(make('p', {left: 134, top: 490}, 'Mistakes included'), said('maia', 'mistakes') - 0.1, {by: 40}),
    slide(clip('maia', {left: 1000, top: 110, crop: phoneBoard, scale: 2.09, sound: 0.35, times: run(at + 0.5, play, {speed: 1.25})}), at + 0.25),
    rise(clip('maia', {left: 130, top: 640, crop: [0, 276, 412, 84], scale: 1.98, times: [[pick + 0.2, 0.6], [pick + 1.9, 2.4]]}), pick, {by: 80}),
  );
});

scene('setup', bar[4], bar[6], 'mist', (stage) => {
  const at = bar[4];
  const clock = said('setup', 'clock');
  stage.append(
    slide(phone('setup', {left: 200, top: 90, sound: 0.3, times: [[at + 0.6, 0.3], [clock, mark('setup', 'clock') - 1.7], [clock + 5, mark('setup', 'clock') + 2]]}), at + 0.25, {from: 'left'}),
    ...text('The game\nyou want', at + 0.3, {left: 1010, top: 190, lines: [
      ['Any clock', clock - 0.2], ['Either side', said('setup', 'side') - 0.3], ['Chess960', said('setup', 'chess') - 0.2], ['Your own position', said('setup', 'position') - 0.3],
    ], gap: 74}),
  );
}, {wave: 'right'});

scene('bots', bar[6], bar[8], 'blue', (stage) => {
  const at = bar[6];
  const copies = said('bots', 'copies') - 0.7;
  stage.append(
    move(make('div.group', {inset: 0},
      words('h2', 'Eight bots, eight characters', at + 0.2, {left: 160, top: 110}),
      rise(clip('bots', {left: 160, top: 320, crop: [6, 226, 400, 182], scale: 4, touch: false, times: [[at + 0.4, 1.3], [copies, 4.9]]}), at + 0.3, {by: 200}),
    ), {y: [[copies, 0], [copies + 0.5, -1100, 'in']]}),
    words('h2', 'Echo copies\nyour every\nmove', copies + 0.45, {left: 130, top: 330}),
    slide(clip('echo', {left: 1000, top: 110, crop: phoneBoard, scale: 2.09, sound: 0.4, times: run(copies + 0.3, 1.4, {speed: 2})}), copies + 0.25, {from: 'below'}),
  );
});

scene('strong', bar[8], bar[10], 'paper', (stage) => {
  const at = bar[8];
  const old = said('strong', 'or') - 0.3;
  stage.append(
    move(make('div.group', {inset: 0},
      words('h1', 'Stockfish', at + 0.25, {left: 130, top: 190, fontSize: 230}),
      rise(clip('bots', {left: 130, top: 530, crop: [8, 294, 396, 84], scale: 4.2, times: [[at + 0.9, mark('bots', 'level') - 0.1], [at + 2.4, mark('bots', 'level') + 1.3]]}), at + 0.4, {by: 200}),
    ), {x: [[old, 0], [old + 0.55, -2000, 'in']]}),
    words('h1', '1948', old + 0.35, {left: 122, top: 110, fontSize: 440}),
    rise(clip('bots', {left: 134, top: 620, crop: [8, 526, 390, 70], scale: 2.36, touch: false, times: [[0, mark('bots', 'Turochamp') + 1.5]]}), said('strong', 'turing') - 0.3, {by: 80}),
    slide(clip('turochamp', {left: 1130, top: 170, crop: phoneBoard, scale: 1.8, sound: 0.35, times: run(old + 0.4, 0.6, {speed: 1.6})}), old + 0.35),
  );
}, {wave: 'middle'});

scene('coach', bar[10], bar[12], 'night', (stage) => {
  const at = bar[10];
  const waits = said('coach', 'waits') - 0.35;
  const why = said('coach', 'why') - 0.35;
  const back = said('coach', 'take') - 0.1;
  const again = said('coach', 'think') - 0.1;
  const times = [
    [at + 0.4, 0.1], [waits - 0.8, mark('coach', 'blunder')], [waits, mark('coach', 'pause')], [back - 0.3, mark('coach', 'back') - 0.25],
    [back + 0.5, mark('coach', 'back') + 0.5], [again + 0.3, mark('coach', 'better')], [bar[12] + 1, mark('coach', 'better') + 2.4],
  ];
  const says = (from, until) => during(clip('coach', {left: 130, top: 640, crop: [0, 556, 370, 62], scale: 2.25, touch: false, times}), from, until);
  stage.append(
    during(words('h2', 'You blunder,\nthe game waits', at + 0.3, {left: 130, top: 230, fontSize: 112}), at, back),
    words('h2', 'Take it back,\nthink again', back + 0.2, {left: 130, top: 230, fontSize: 112}),
    says(why, back),
    slide(clip('coach', {left: 1000, top: 110, crop: phoneBoard, scale: 2.09, sound: 0.45, times}), at + 0.25),
  );
}, {wave: 'right'});

scene('help', bar[12], bar[14], 'mist', (stage) => {
  const at = bar[12];
  const first = said('help', 'comments');
  stage.append(
    slide(phone('help', {left: 680, top: 110, scale: 1.38, sound: 0.4, times: [[first - 0.6, mark('help', 'switch1') - 0.2], [first + 3.4, mark('help', 'switch3') + 1]]}), at + 0.25, {from: 'below'}),
    slide(phone('helped', {left: 1306, top: 110, scale: 1.38, touch: false, sound: 0.3, times: run(at + 1, 0.3, {speed: 1.1})}), at + 0.5, {from: 'below'}),
    words('h2', 'As much\nhelp as\nyou like', at + 0.35, {left: 110, top: 230, fontSize: 116}),
  );
});

scene('friends', bar[14], bar[16], 'blue', (stage) => {
  const at = bar[14];
  const bots = said('friends', 'or') - 0.2;
  const card = (take, title, left, start, times) => move(
    make('div.group', {left, top: 0, width: 800, height: 1080},
      make('h2.d', {left: 0, top: 48, fontSize: 96}, title),
      clip(take, {left: 0, top: 200, crop: [0, 0, 412, 474], scale: 1.77, sound: 0.4, times}),
    ), {y: [[start, 1100], [start + 0.8, 0, 'swift']]});
  stage.append(
    card('people', 'Play a friend', 130, at + 0.2, run(at + 0.6, 0.3)),
    card('match', 'Watch two bots', 990, bots, [[bots + 0.2, mark('match', 'start')], [bar[16] - 0.6, mark('match', 'mate')], [bar[16] + 1, mark('match', 'mate') + 1.5]]),
  );
}, {wave: 'right'});

ending(bar[16]);
await begin(short);
