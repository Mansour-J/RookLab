// What the film is made of. The time decides everything: seek(t) draws that moment, whatever was there before,
// so the pictures can be taken in any order and by several browsers at once.

const stage = document.querySelector('#stage');
const scenes = [];
const tracks = [];
const clips = [];
const cues = [];

/** The scene that is being built. */
let current;

const curves = {
  linear: (x) => x,
  in: (x) => x ** 3,
  out: (x) => 1 - (1 - x) ** 3,
  swift: (x) => 1 - (1 - x) ** 5,
  soft: (x) => (x < 0.5 ? 4 * x ** 3 : 1 - (2 - 2 * x) ** 3 / 2),
  back: (x) => 1 + 2.4 * (x - 1) ** 3 + 1.4 * (x - 1) ** 2,
  hold: () => 0,
};

/** A value over time. Each key is [time, value, the curve that leads to it]. */
export function valueAt(keys, time) {
  let [start, value] = keys[0];
  for (const [end, next, curve = 'soft'] of keys.slice(1)) {
    if (time < start) return value;
    if (time < end) return value + (next - value) * curves[curve]((time - start) / (end - start));
    [start, value] = [end, next];
  }
  return value;
}

const withoutUnit = ['opacity', 'zIndex', 'fontWeight', 'lineHeight'];

/** Makes an element: make('p.big', {style}, 'text', another). */
export function make(name, style = {}, ...content) {
  const [tag, ...classes] = name.split('.');
  const element = document.createElement(tag || 'div');
  element.className = classes.join(' ');
  for (const [key, value] of Object.entries(style)) {
    if (key === 'src') element.src = value;
    else element.style[key] = typeof value === 'number' && !withoutUnit.includes(key) ? `${value}px` : value;
  }
  element.append(...content);
  return element;
}

/** Lets an element move. The names are x, y, scale, scaleX, rotate, opacity, blur, or a style in pixels. */
export function move(element, values) {
  tracks.push({element, values, scene: current});
  return element;
}

const still = {x: 0, y: 0, scale: 1, scaleX: 1, rotate: 0};

function apply({element, values}, time) {
  const now = {};
  for (const [name, keys] of Object.entries(values)) now[name] = valueAt(keys, time);
  if (Object.keys(still).some((name) => name in now)) {
    const {x, y, scale, scaleX, rotate} = {...still, ...now};
    element.style.transform = `translate(${x}px, ${y}px) rotate(${rotate}deg) scale(${scale * scaleX}, ${scale})`;
  }
  for (const [name, value] of Object.entries(now)) {
    if (name in still) continue;
    if (name === 'opacity') element.style.opacity = value;
    else if (name === 'blur') element.style.filter = value > 0.01 ? `blur(${value}px)` : '';
    else if (name === 'reveal') element.style.clipPath = `inset(-20% ${100 - value}% -20% 0)`;
    else if (name === 'number') element.textContent = Math.round(value).toLocaleString('en-GB');
    else element.style[name] = `${value}px`;
  }
}

/** Whether a moment of a take is shown evenly is up to the film. This is how long it is in seconds. */
export const lengthOf = (take) => takes[take].frames.length / takes[take].rate;

/** The size of a square of the stage. It is eight squares wide, as a chessboard is. */
export const square = 240;

const waves = {
  left: (column, row) => column + row,
  right: (column, row) => 7 - column + row,
  middle: (column, row) => Math.abs(column - 3.5) + Math.abs(row - 2),
};

/** A scene covers the one before it, square by square. Its [board] is the name of its colours in stage.css. */
export function scene(name, from, to, board, build, {opens = true, wave = 'left'} = {}) {
  const element = make(`section.scene.${board}`, {zIndex: scenes.length + 1});
  element.dataset.name = name;
  stage.append(element);
  current = {element, from, to: to + 1.1};
  scenes.push(current);
  for (let row = 0; row < 5; row++) {
    for (let column = 0; column < 8; column++) {
      const tile = make((row + column) % 2 ? 'i.dark' : 'i.light', {left: column * square, top: row * square});
      element.append(tile);
      if (!opens) continue;
      const start = from + waves[wave](column, row) * 0.032;
      move(tile, {
        scaleX: [[start, 0], [start + 0.3, 1, 'out']],
        opacity: [[start, 0], [start + 0.01, 1, 'linear']],
      });
    }
  }
  build(element);
}

/** Words that come up one after the other, from behind the line. */
export function words(name, text, at, {step = 0.055, ...style} = {}) {
  const line = make(name, style);
  let count = 0;
  text.split('\n').forEach((part, index) => {
    if (index) line.append(document.createElement('br'));
    for (const word of part.split(' ')) {
      const inner = make('span.inner', {}, word);
      line.append(make('span.word', {}, inner), ' ');
      const start = at + step * count++;
      move(inner, {
        y: [[start, 130], [start + 0.6, 0, 'swift']],
        opacity: [[start, 0], [start + 0.2, 1, 'out']],
      });
    }
  });
  return line;
}

/** Comes in from below, and stays. */
export function rise(element, at, {by = 60, seconds = 0.8, ...more} = {}) {
  return move(element, {
    y: [[at, by], [at + seconds, 0, 'swift']],
    opacity: [[at, 0], [at + seconds / 2, 1, 'out']],
    ...more,
  });
}

const takes = {};

export async function loadTakes(names) {
  await Promise.all(
    names.map(async (name) => {
      takes[name] = await (await fetch(`/build/film/takes/${name}/take.json`)).json();
    }),
  );
}

/** The time of a mark in a take. */
export const mark = (take, name) => takes[take].marks[name] / takes[take].rate;

/**
 * A part of a take, as large as the film needs it.
 * @param crop [x, y, width, height] in the pixels of the app
 * @param times [time in the film, time in the take], and in between it runs evenly
 * @param sound how loud the sounds of the app are, or 0
 * @param touch whether to show where the finger is
 */
export function clip(take, {crop, scale = 1, times, sound = 0, touch = true, name = 'clip', ...style}) {
  const {width, height, scale: density, rate, sounds} = takes[take];
  const [x, y, w, h] = crop ?? [0, 0, width / density, height / density];
  const picture = make('img', {width: (width / density) * scale, left: -x * scale, top: -y * scale});
  const finger = make('b.finger', {width: 46 * scale, height: 46 * scale});
  const element = make(`div.${name}`, {width: w * scale, height: h * scale, ...style}, picture, finger);
  clips.push({take, picture, finger, times, scale, x, y, touch, scene: current});
  if (sound) {
    for (const {frame, sound: file} of sounds) {
      const time = filmTime(times, frame / rate);
      if (time !== null) cues.push({time, file, volume: sound});
    }
  }
  return element;
}

const takeTime = (times, time) => valueAt(times.map(([film, take]) => [film, take, 'linear']), time);

function filmTime(times, wanted) {
  for (let i = 1; i < times.length; i++) {
    const [[film, take], [nextFilm, nextTake]] = [times[i - 1], times[i]];
    if (nextTake > take && wanted >= take && wanted < nextTake) {
      return film + ((nextFilm - film) * (wanted - take)) / (nextTake - take);
    }
  }
  return null;
}

async function show({take, picture, finger, times, scale, x, y, touch}, time) {
  const {frames, taps, rate} = takes[take];
  const frame = Math.min(frames.length - 1, Math.floor(takeTime(times, time) * rate + 0.001));
  const address = `/build/film/takes/${take}/${frames[frame]}.png`;
  if (picture.dataset.shown !== address) {
    picture.dataset.shown = address;
    picture.src = address;
    await picture.decode();
  }
  if (!touch) return;
  // The finger comes a little earlier than the tap, and leaves a little later.
  const before = 9;
  const after = 15;
  const tap = taps.findLast((it) => it.frame - (it.drag ? 0 : before) <= frame);
  const since = tap ? frame - tap.frame : Infinity;
  if (since > after) {
    finger.style.opacity = 0;
    return;
  }
  const press = since < 0 ? 1 + since / before : 1 - since / after;
  const size = since < 0 ? 1.5 - 0.5 * press : 1 + 0.35 * (1 - press);
  finger.style.opacity = press;
  finger.style.transform = `translate(${(tap.x - x - 23) * scale}px, ${(tap.y - y - 23) * scale}px) scale(${size})`;
}

/** A sound at a moment. */
export function sound(time, file, volume = 1) {
  cues.push({time, file, volume});
}

async function seek(time) {
  const shown = new Set(scenes.filter(({from, to}) => time >= from && time < to));
  for (const it of scenes) it.element.style.display = shown.has(it) ? '' : 'none';
  for (const track of tracks) if (shown.has(track.scene)) apply(track, time);
  await Promise.all(clips.filter((it) => shown.has(it.scene)).map((it) => show(it, time)));
}

/** To be called when everything is built. */
export async function begin(seconds) {
  await document.fonts.ready;
  await Promise.all([...document.images].filter((it) => it.src).map((it) => it.decode()));
  Object.assign(window, {seek, film: {seconds, cues: cues.toSorted((a, b) => a.time - b.time)}});
  const asked = new URLSearchParams(location.search);
  if (!asked.has('play')) return seek(Number(asked.get('at') ?? 0));
  // To watch it here: index.html?play, once the sound is mixed.
  const film = asked.get('film');
  const audio = new Audio(film ? `/build/film/${film}/sound.wav` : '/build/film/sound.wav');
  audio.controls = true;
  document.body.append(audio);
  for (;;) {
    await seek(audio.currentTime);
    await new Promise(requestAnimationFrame);
  }
}
