// Takes the pictures of the film: opens the stage in Chrome, goes from moment to moment, and gives what is there
// to ffmpeg. Needs Node 22 or newer, Chrome and ffmpeg.
//
//     node tool/film/render.mjs                      the whole film, without sound: build/film/pictures.mkv
//     node tool/film/render.mjs --stills 5,18.5,30   single pictures: build/film/stills
//     node tool/film/render.mjs --sounds             only when the app makes which sound: build/film/cues.json
//
// --fps 30 and --from 10 --to 20 are quicker, to try something. --jobs says how many browsers work at once.
// --film play takes stage/films/play.js instead, and writes to build/film/play. With --cards, this takes the
// pictures with a text beside them: each one that the page cards.js names.
import {spawn} from 'node:child_process';
import {createReadStream} from 'node:fs';
import {mkdir, mkdtemp, readFile, rm, stat, writeFile} from 'node:fs/promises';
import {createServer} from 'node:http';
import {tmpdir} from 'node:os';
import {join, normalize, resolve} from 'node:path';
import {parseArgs} from 'node:util';

const root = resolve(import.meta.dirname, '../..');
const {values: options} = parseArgs({
  options: {
    fps: {type: 'string', default: '60'},
    from: {type: 'string', default: '0'},
    to: {type: 'string'},
    jobs: {type: 'string', default: '3'},
    stills: {type: 'string'},
    sounds: {type: 'boolean'},
    film: {type: 'string', default: ''},
    cards: {type: 'string'},
    width: {type: 'string', default: '1920'},
    chrome: {type: 'string', default: 'google-chrome'},
    ffmpeg: {type: 'string', default: 'ffmpeg'},
  },
});

const output = join(root, 'build/film', options.film);

const types = {
  css: 'text/css',
  html: 'text/html',
  js: 'text/javascript',
  json: 'application/json',
  png: 'image/png',
  svg: 'image/svg+xml',
  webp: 'image/webp',
  woff2: 'font/woff2',
};

/** Shows the files of the repository to a browser on this computer. */
async function serve() {
  const server = createServer(async (request, response) => {
    const path = join(root, normalize(decodeURIComponent(new URL(request.url, 'http://localhost').pathname)));
    const found = await stat(path).catch(() => null);
    if (!found?.isFile()) return response.writeHead(404).end();
    response.writeHead(200, {'Content-Type': types[path.split('.').pop()] ?? 'application/octet-stream'});
    createReadStream(path).pipe(response);
  });
  await new Promise((done) => server.listen(0, '127.0.0.1', done));
  return server;
}

const browsers = [];

/** Opens a page in a browser of its own. */
async function open(address) {
  const profile = await mkdtemp(join(tmpdir(), 'film-'));
  const browser = spawn(
    options.chrome,
    [
      '--headless=new',
      '--remote-debugging-port=0',
      `--user-data-dir=${profile}`,
      '--no-first-run',
      '--hide-scrollbars',
      '--force-color-profile=srgb',
      '--disable-extensions',
      '--mute-audio',
      'about:blank',
    ],
    {stdio: 'ignore'},
  );
  browsers.push(browser);
  let port;
  while (!port) {
    await new Promise((done) => setTimeout(done, 100));
    port = await readFile(join(profile, 'DevToolsActivePort'), 'utf8').then(
      (text) => text.split('\n')[0],
      () => null,
    );
  }
  const target = await (await fetch(`http://127.0.0.1:${port}/json/new?about:blank`, {method: 'PUT'})).json();
  const socket = new WebSocket(target.webSocketDebuggerUrl);
  await new Promise((done) => socket.addEventListener('open', done, {once: true}));

  const waiting = new Map();
  let last = 0;
  let mistake;
  socket.addEventListener('message', ({data}) => {
    const {id, result, error, method, params} = JSON.parse(data);
    if (method === 'Runtime.exceptionThrown') mistake = params.exceptionDetails.exception?.description ?? params.exceptionDetails.text;
    waiting.get(id)?.(error ? Promise.reject(new Error(error.message)) : result);
    waiting.delete(id);
  });
  const send = (method, params = {}) =>
    new Promise((done) => {
      waiting.set(++last, done);
      socket.send(JSON.stringify({id: last, method, params}));
    });
  const evaluate = async (expression) => {
    const answer = await send('Runtime.evaluate', {expression, awaitPromise: true, returnByValue: true});
    const problem = answer.exceptionDetails;
    if (problem) throw new Error(problem.exception?.description ?? problem.text);
    return answer.result.value;
  };

  await send('Emulation.setDeviceMetricsOverride', {
    width: 1920,
    height: 1080,
    deviceScaleFactor: Number(options.width) / 1920,
    mobile: false,
  });
  await send('Runtime.enable');
  await send('Page.navigate', {url: address});
  while (!(await evaluate('Boolean(window.film)'))) {
    if (mistake) throw new Error(mistake);
    await new Promise((done) => setTimeout(done, 100));
  }
  return {
    evaluate,
    async picture(time) {
      await evaluate(`seek(${time})`);
      const {data} = await send('Page.captureScreenshot', {format: 'png', optimizeForSpeed: true});
      return Buffer.from(data, 'base64');
    },
    async close() {
      const isGone = new Promise((done) => browser.once('exit', done));
      browser.kill();
      await isGone;
      await rm(profile, {recursive: true, force: true, maxRetries: 5, retryDelay: 200});
    },
  };
}

/** Resolves when a program has ended well. */
const ended = (program) =>
  new Promise((done, fail) => {
    program.on('exit', (code) => (code ? fail(new Error(`${program.spawnfile}: ${code}`)) : done()));
  });

const ffmpeg = (...args) =>
  spawn(options.ffmpeg, ['-y', '-loglevel', 'error', ...args], {stdio: ['pipe', 'inherit', 'inherit']});

/** Lets several browsers take one piece of work after the other. */
async function share(address, jobs, count, work) {
  let next = 0;
  await Promise.all(
    Array.from({length: Math.min(jobs, count)}, async () => {
      const page = await open(address);
      while (next < count) await work(page, next++);
      await page.close();
    }),
  );
}

async function takeStills(address, times) {
  await mkdir(join(output, 'stills'), {recursive: true});
  await share(address, Number(options.jobs), times.length, async (page, index) => {
    await writeFile(join(output, `stills/${times[index]}.png`), await page.picture(times[index]));
  });
}

/** Each card is a second of its own. They go to build/film/cards, with the names that they have. */
async function takeCards(address, folder) {
  const page = await open(address);
  const names = await page.evaluate('film.names');
  await page.close();
  await mkdir(folder, {recursive: true});
  await share(address, Number(options.jobs), names.length, async (page, index) => {
    await writeFile(join(folder, `${names[index]}.png`), await page.picture(index + 0.5));
  });
}

/** Says how long the film is, and when which sound is made. */
async function takeCues(address) {
  const page = await open(address);
  const film = await page.evaluate('film');
  await page.close();
  await writeFile(join(output, 'cues.json'), JSON.stringify(film));
  return film;
}

async function takeFilm(address) {
  const film = await takeCues(address);
  const fps = Number(options.fps);
  const start = Math.round(Number(options.from) * fps);
  const end = Math.round(Number(options.to ?? film.seconds) * fps);
  // Short parts, because some take longer than others.
  const length = fps * 4;
  const count = Math.ceil((end - start) / length);
  const name = (index) => join(output, `part-${index}.mkv`);
  const began = Date.now();
  let done = 0;
  await share(address, Number(options.jobs), count, async (page, index) => {
    const encoder = ffmpeg(
      ...['-f', 'image2pipe', '-c:v', 'png', '-framerate', `${fps}`, '-i', '-'],
      // Nothing is lost here.
      ...['-c:v', 'libx264rgb', '-preset', 'ultrafast', '-crf', '0', '-threads', '2', name(index)],
    );
    const isWritten = ended(encoder);
    const first = start + index * length;
    for (let frame = first; frame < Math.min(end, first + length); frame++) {
      const isFull = !encoder.stdin.write(await page.picture(frame / fps));
      if (isFull) await new Promise((go) => encoder.stdin.once('drain', go));
      done++;
    }
    encoder.stdin.end();
    await isWritten;
    const left = ((Date.now() - began) / done) * (end - start - done);
    console.log(`${Math.round((100 * done) / (end - start))} %, ${Math.round(left / 1000)} s left`);
  });

  const list = join(output, 'parts.txt');
  const parts = Array.from({length: count}, (_, index) => name(index));
  await writeFile(list, parts.map((part) => `file '${part}'\n`).join(''));
  await ended(ffmpeg('-f', 'concat', '-safe', '0', '-i', list, '-c', 'copy', join(output, 'pictures.mkv')));
  await Promise.all([list, ...parts].map((file) => rm(file)));
}

// Nothing stays open, also when something goes wrong.
process.on('exit', () => browsers.forEach((browser) => browser.kill()));

const server = await serve();
const address = `http://127.0.0.1:${server.address().port}/tool/film/stage/index.html${options.film && `?film=${options.film}`}`;
await mkdir(output, {recursive: true});
if (options.cards) {
  await takeCards(address, options.cards);
} else if (options.stills) {
  await takeStills(address, options.stills.split(',').map(Number));
} else if (options.sounds) {
  await takeCues(address);
} else {
  await takeFilm(address);
}
server.close();
