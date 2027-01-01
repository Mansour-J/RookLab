// The page "Books", and the sets of puzzles: what one reads and solves to remember it.
import {clip, make, mark, move, rise, scene, words} from '../stage.js';
import {begin, during, ending, goUp, line, opening, phone, phoneBoard, prepare, run, said, short, slide, text} from '../parts.js';

await prepare('books', ['book', 'guess', 'newset', 'pecker', 'cycles', 'rhythm', 'memory']);
const {bar} = short;

opening('Books and\npuzzle sets', '', bar[2], 'paper', (stage) => {
  stage.append(
    rise(make('p', {left: 134, top: 730, fontSize: 60, fontWeight: 550}, 'For everything worth remembering'), said('title', 'for') - 0.1, {by: 40}),
    slide(phone('memory', {left: 1240, top: 90, touch: false, times: [[0, 0]]}), 0.5, {from: 'below'}),
  );
});

scene('book', bar[2], bar[4], 'paper', (stage) => {
  const at = bar[2];
  const times = run(at + 0.5, mark('book', 'read') + 0.4, {speed: 1.1});
  stage.append(
    slide(clip('book', {left: 110, top: 110, crop: [24, 80, 772, 772], scale: 1.114, touch: false, sound: 0.35, times}), at + 0.25, {from: 'left'}),
    words('h2', 'The board\nfollows the text', said('book', 'board') - 0.5, {left: 1030, top: 104, fontSize: 104}),
    rise(clip('book', {name: 'clip.fade', left: 1030, top: 384, crop: [24, 890, 772, 262], scale: 1.04, touch: false, times}), at + 0.5, {by: 200}),
    rise(make('p', {left: 1034, top: 760}, 'Three books are free,\none of them by Capablanca'), said('book', 'three') - 0.2, {by: 40, seconds: 0.6}),
  );
}, {wave: 'right'});

scene('guess', bar[4], bar[6], 'night', (stage) => {
  const at = bar[4];
  const guess = said('guess', 'guess');
  stage.append(
    ...text('Guess the\nnext move', guess - 0.25, {lines: [['And see what the master played', said('guess', 'see') - 0.1]]}),
    slide(phone('guess', {left: 1120, top: 90, sound: 0.45, times: [[guess - 0.4, mark('guess', 'guess') - 0.3], [guess + 1.2, mark('guess', 'move1')], [guess + 12, mark('guess', 'move1') + 10.8]]}), at + 0.25),
  );
});

scene('set', bar[6], bar[8], 'mist', (stage) => {
  const at = bar[6];
  const themes = said('set', 'themes');
  const hard = said('set', 'hard');
  const many = said('set', 'many');
  stage.append(
    slide(phone('newset', {left: 200, top: 90, sound: 0.3, times: [[themes - 0.8, mark('newset', 'about') - 0.1], [hard - 0.4, mark('newset', 'Skewer') + 0.5], [hard - 0.1, mark('newset', 'hard')], [many, mark('newset', 'many')], [many + 2, mark('newset', 'many') + 1.7]]}), at + 0.25, {from: 'left'}),
    ...text('Make your\nown set', at + 0.35, {left: 1010, top: 210, lines: [['Which themes', themes - 0.2], ['How hard', hard - 0.2], ['How many', many - 0.2]], gap: 74}),
  );
}, {wave: 'right'});

scene('pecker', bar[8], bar[10], 'amber', (stage) => {
  const at = bar[8];
  stage.append(
    ...text('Woodpecker', at + 0.3, {top: 260, size: 132, lines: [['The same puzzles, again and again', said('pecker', 'again') - 0.2], ['Faster each time', said('pecker', 'faster') - 0.1]], gap: 74}),
    slide(phone('pecker', {left: 1120, top: 90, sound: 0.45, times: run(at + 0.7, 0.2, {speed: 1.2})}), at + 0.25),
  );
});

scene('cycles', bar[10], bar[12], 'amber', (stage) => {
  const at = bar[10];
  stage.append(
    slide(phone('cycles', {left: 200, top: 90, touch: false, times: [[at + 2.4, 0.4], [at + 2.7, mark('cycles', 'scroll')], [at + 8, mark('cycles', 'scroll') + 4]]}), at + 0.25, {from: 'left'}),
    ...text('See how much\nfaster you are', at + 0.35, {left: 1010, top: 260, size: 108, lines: [['Until you see the answers at once', said('cycles', 'until') - 0.1]]}),
  );
}, {wave: 'middle'});

scene('rhythm', bar[12], bar[14], 'blue', (stage) => {
  const at = bar[12];
  stage.append(
    ...text('Spaced\nrepetition', at + 0.3, {top: 190, size: 132, lines: [['After days', said('rhythm', 'days') - 0.2], ['Then weeks', said('rhythm', 'weeks') - 0.2], ['Then months', said('rhythm', 'months') - 0.2]], gap: 78}),
    slide(phone('rhythm', {left: 1120, top: 90, sound: 0.45, times: run(at + 0.8, 0.2, {speed: 1.1})}), at + 0.25),
  );
});

scene('memory', bar[14], bar[16], 'night', (stage) => {
  const at = bar[14];
  const much = said('memory', 'how') - 0.2;
  const slipping = said('memory', 'which') - 0.3;
  stage.append(
    goUp(slide(phone('memory', {left: 200, top: 90, touch: false, times: [[0, 0.3]]}), at + 0.25, {from: 'left'}), much - 0.1, 440),
    ...text('Nothing\ngets lost', at + 0.35, {left: 1010, top: 210, lines: [['What comes next', said('memory', 'what') - 0.1], ['How much you remember', much], ['Which puzzles keep slipping', slipping + 0.1]], gap: 74}),
  );
}, {wave: 'right'});

ending(bar[16]);
await begin(short);
