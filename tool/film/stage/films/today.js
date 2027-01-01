// The page "Today", and all that it leads to.
import {clip, make, mark, move, rise, scene} from '../stage.js';
import {begin, during, ending, goUp, line, opening, phone, phoneBoard, prepare, run, said, short, slide, tabletBoard, text} from '../parts.js';

await prepare('today', ['today', 'mine', 'puzzle', 'streak', 'storm', 'openings', 'trap', 'progress']);
const {bar} = short;

opening('Today', 'The page where your training begins', bar[2], 'blue', (stage) => {
  stage.append(slide(phone('today', {left: 1240, top: 90, touch: false, times: [[0, 0]]}), 0.5, {from: 'below'}));
});

scene('due', bar[2], bar[4], 'mist', (stage) => {
  const press = said('due', 'press');
  stage.append(
    ...text('It knows\nwhat is due', line('due') + 0.2, {lines: [['Nothing to plan. Just press Start.', said('due', 'plan') - 0.2]]}),
    slide(phone('today', {left: 1120, top: 90, sound: 0.4, times: [[bar[2], 0.2], [press, mark('today', 'start') - 0.1], [press + 3, mark('today', 'start') + 2.9]]}), bar[2] + 0.3),
    // The card at the top of the page is what this is about.
    move(clip('today', {left: 130, top: 690, crop: [12, 60, 388, 216], scale: 1.72, touch: false, times: [[0, 0.2]]}), {
      opacity: [[line('due') + 1.2, 0], [line('due') + 1.5, 1]],
      y: [[line('due') + 1.2, 70], [line('due') + 2, 0, 'swift']],
    }),
  );
});

scene('run', bar[4], bar[6], 'night', (stage) => {
  const at = bar[4];
  stage.append(
    slide(clip('today', {left: 110, top: 110, crop: phoneBoard, scale: 2.088, sound: 0.4, times: run(at + 0.5, mark('today', 'exercise2'), {speed: 1.3})}), at + 0.25, {from: 'left'}),
    ...text('Everything\ncomes back', at + 0.4, {left: 1040, top: 230, lines: [
      ['Openings', said('run', 'openings') - 0.1], ['Traps', said('run', 'traps') - 0.1], ['Puzzles from your sets', said('run', 'puzzles') - 0.1],
    ], gap: 74}),
  );
}, {wave: 'right'});

scene('own', bar[6], bar[8], 'amber', (stage) => {
  const see = said('own', 'see');
  stage.append(
    ...text('Learn from\nyour own\ngames', bar[6] + 0.3, {top: 210, lines: [['Repeat your mistakes', said('own', 'repeat') - 0.1], ['See what to work on first', see - 0.1]]}),
    slide(phone('mine', {left: 1120, top: 90, sound: 0.3, times: [[see - 0.3, 0.6], [see + 0.1, mark('mine', 'scroll')], [see + 4, mark('mine', 'scroll') + 3.2]]}), bar[6] + 0.3, {from: 'below'}),
  );
});

scene('puzzles', bar[8], bar[10], 'blue', (stage) => {
  const at = bar[8];
  const number = make('h1.count', {left: 124, top: 210, fontSize: 200});
  stage.append(
    rise(move(number, {number: [[said('puzzles', 'twelve') - 0.5, 0], [said('puzzles', 'twelve') + 1.1, 12000, 'swift']]}), said('puzzles', 'twelve') - 0.5),
    ...text('puzzles', at + 0.4, {top: 430, lines: [['Picked to match your level', at + 1]]}),
    slide(clip('puzzle', {left: 1000, top: 110, crop: phoneBoard, scale: 2.09, sound: 0.5, times: run(at + 0.7, 0.4)}), at + 0.25),
  );
}, {wave: 'right'});

scene('runs', bar[10], bar[12], 'night', (stage) => {
  const at = bar[10];
  const race = said('runs', 'or') - 0.1;
  const card = (take, title, left, from, times) => move(
    make('div.group', {inset: 0}, ...text(title, from + 0.05, {left, top: 60}), clip(take, {left, top: 230, crop: [0, 4, 412, 464], scale: 1.75, times, sound: 0.25})),
    {y: [[from, 1100], [from + 0.9, 0, 'swift']]},
  );
  stage.append(
    card('streak', 'Streak', 150, at + 0.15, run(at + 0.5, 0)),
    card('storm', 'Storm', 1050, race, run(race + 0.4, 0.4)),
  );
});

scene('openings', bar[12], bar[14], 'mist', (stage) => {
  const at = bar[12];
  const traps = said('openings', 'learn') - 0.3;
  const mate = bar[14] - 1.3;
  stage.append(
    during(make('div.group', {inset: 0},
      slide(clip('openings', {left: 110, top: 110, crop: tabletBoard, scale: 1.114, touch: false, sound: 0.35, times: run(at + 0.5, 0.4, {speed: 1.2})}), at + 0.25, {from: 'left'}),
      ...text('What people\nreally play', at + 0.4, {left: 1040, top: 100, size: 108}),
      rise(clip('openings', {left: 1040, top: 400, crop: [828, 144, 320, 260], scale: 2.4, times: run(at + 0.5, 0.4, {speed: 1.2})}), at + 0.6, {by: 200}),
    ), at, traps),
    rise(clip('trap', {left: 110, top: 110, crop: phoneBoard, scale: 2.088, sound: 0.5, times: [[traps, 5.4], [mate, mark('trap', 'mate') - 0.3], [mate + 2, mark('trap', 'mate') + 1.2]]}), traps, {by: 0, seconds: 0.4}),
    ...text('Mind\nthe traps', traps + 0.15, {left: 1040, top: 380}),
  );
});

scene('progress', bar[14], bar[16], 'amber', (stage) => {
  const at = bar[14];
  const themes = said('progress', 'strong');
  stage.append(
    ...text('See how\nfar you are', at + 0.3, {top: 210, lines: [['Your rating', said('progress', 'rating') - 0.2], ['Your strong themes', themes - 0.1], ['Your days in a row', said('progress', 'days') - 0.1]], gap: 74}),
    goUp(slide(phone('progress', {left: 1120, top: 90, touch: false, times: [[themes - 0.6, 0.6], [themes - 0.2, mark('progress', 'scroll1')], [themes + 5, mark('progress', 'scroll1') + 2.2]]}), at + 0.3, {from: 'below'}), said('progress', 'days') + 0.4, 420),
  );
}, {wave: 'right'});

ending(bar[16]);
await begin(short);
