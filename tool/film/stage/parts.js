// What the films about the sections have in common. They all begin and end in the same way, and use the same music.
import {begin as beginStage, clip, loadTakes, make, move, rise, scene, words} from './stage.js';

/** When each bar of the recording begins, without a cut. */
const recorded = [
  0, 0.81, 5.11, 9.34, 13.66, 17.98, 22.23, 26.5, 30.8, 35.07, 39.43, 43.71, 48.01, 52.36, 56.74, 61.13, 65.79, 70.13,
  74.57, 79.02, 83.4, 87.76, 92.18, 96.67, 101.52, 105.92, 110.32, 114.72, 119.17, 123.55, 128.02, 132.44, 136.88,
  141.54, 146.09, 151.45, 158.5,
];

/** Leaves out the bars from [from] to [to]. Where the harmony is the same, nobody hears that. */
function cutTo(from, to) {
  const cut = [recorded[from], recorded[to]];
  const bar = [...recorded.slice(0, from), ...recorded.slice(to).map((time) => time - cut[1] + cut[0])];
  return {cut, bar, end: bar.at(-1)};
}

/** 74 seconds: from G major in bar 11 to the G that leads to the end. */
export const short = cutTo(12, 31);

/** 105 seconds: from C major in bar 19 to the last four bars. */
export const long = cutTo(20, 32);

export const phoneBoard = [0, 56, 412, 412];
export const tabletBoard = [24, 24, 772, 772];

let voice;

/** When a word is spoken. Names are written as the voice says them: Lichess is “Lee Chess” there. */
export function said(line, word) {
  const {at, words} = voice[line];
  const plain = (text) => text.toLowerCase().replace(/[^a-z0-9]/g, '');
  const found = words.find(([text]) => plain(text) === plain(word));
  if (!found) throw new Error(`“${word}” is not said in “${line}”`);
  return at + found[1];
}

/** When a line begins. */
export const line = (name) => voice[name].at;

export async function prepare(film, takes) {
  voice = await (await fetch(`/tool/film/voice/${film}/voice.json`)).json();
  await loadTakes(takes);
}

/** A phone that shows a take. */
export function phone(take, {scale = 1.55, height = 915, ...options}) {
  const {left, top, ...rest} = options;
  return make('div.phone', {left, top}, clip(take, {crop: [0, 0, 412, height], scale, ...rest}));
}

/** The window of a computer, as wide as [width]. */
export function desktop(take, {width = 1560, left, top, ...rest}) {
  const scale = width / 1400;
  return make(
    'div.window',
    {left, top, width, height: 760 * scale + 44},
    ...[24, 50, 76].map((x) => make('u', {left: x})),
    clip(take, {scale, ...rest}),
  );
}

/** Comes in from a side, and goes out again if it is told when. */
export function slide(element, at, {from = 'right', until} = {}) {
  const far = from === 'left' ? -1100 : 1100;
  const keys = [[at, far], [at + 0.95, 0, 'swift']];
  if (from === 'below') {
    return move(element, {
      y: until ? [...keys, [until, 0], [until + 0.5, -1200, 'in']] : keys,
    });
  }
  return move(element, {x: keys, ...(until ? {opacity: [[until, 1], [until + 0.25, 0]]} : {})});
}

/** Something that goes up by so much at a time, so that one sees what is below the edge of the picture. */
export const goUp = (element, at, by) => move(make('div.group', {inset: 0}, element), {y: [[at, 0], [at + 1.1, -by, 'swift']]});

/** Is there from one moment until another. */
export function during(element, from, until) {
  return move(element, {opacity: [[from, 0], [from + 0.25, 1], [until, 1], [until + 0.25, 0]]});
}

/** A heading with some lines below it. Each line is [the text, when it comes]. */
export function text(heading, at, {left = 130, top = 250, size = 118, lines = [], gap = 64} = {}) {
  const rows = heading.split('\n').length;
  const below = top + rows * size * 1.04 + 44;
  return [
    words('h2', heading, at, {left, top, fontSize: size}),
    ...lines.map(([line, time], index) => rise(make('p', {left: left + 4, top: below + index * gap}, line), time, {by: 40})),
  ];
}

/** The mark of RookLab. It is white, which nobody would see on the light [colours]. */
export const markOn = (colours) =>
  ['mist', 'paper'].includes(colours) ? '/tool/film/stage/mark-dark.svg' : '/site/mark.svg';

/** How a film begins: what it is about, and a part of the app beside it. */
export function opening(name, say, at, colours, build) {
  scene(
    'title',
    0,
    at,
    colours,
    (stage) => {
      const logo = make('img', {src: markOn(colours), left: 130, top: 118, height: 74});
      stage.append(
        move(logo, {opacity: [[0.2, 0], [0.7, 1]]}),
        move(make('p.label', {left: 212, top: 128, fontSize: 48}, 'RookLab'), {opacity: [[0.3, 0], [0.8, 1]]}),
        words('h1', name, line('title') - 0.15, {left: 122, top: 330, fontSize: name.length > 14 ? 168 : 250}),
        words('p', say, line('title') + 1, {left: 134, top: 690, fontSize: 60, fontWeight: 550, step: 0.07}),
      );
      build?.(stage);
    },
    {opens: false},
  );
}

/** How every film ends. */
export function ending(from) {
  scene('end', from, from + 20, 'blue', (stage) => {
    const at = from + 0.1;
    const logo = make('img', {src: '/site/mark.svg', left: 500, top: 258, height: 250});
    stage.append(
      move(logo, {scale: [[at, 0.3], [at + 0.7, 1, 'back']], opacity: [[at, 0], [at + 0.15, 1]]}),
      words('h1', 'RookLab', at + 0.2, {left: 760, top: 276, fontSize: 214}),
      words('p', 'Free, and open source', said('end', 'free') - 0.1, {left: 0, width: 1920, top: 590, textAlign: 'center', fontSize: 72, fontWeight: 600, step: 0.1}),
      rise(make('p.accent', {left: 0, width: 1920, top: 730, textAlign: 'center', fontSize: 56, fontWeight: 700}, 'rooklab.mansour.co.nz'), said('end', 'open') + 0.1, {by: 30}),
      rise(make('p', {left: 0, width: 1920, top: 830, textAlign: 'center', fontSize: 42}, 'Android · Windows · macOS · Linux'), said('end', 'source') + 0.3, {by: 30}),
    );
  }, {wave: 'middle'});
}

/** To be called when everything is built. */
export async function begin({end, cut}) {
  await beginStage(end);
  window.film.cut = cut;
}

/** The times of a take that runs as fast as it was filmed, from one of its moments on. */
export const run = (at, from, {speed = 1, seconds = 30} = {}) => [[at, from], [at + seconds, from + seconds * speed]];
