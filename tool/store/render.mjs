// Takes the pictures for Google Play out of page.html: build/store/cards. README.md says what comes before that.
//
//     node tool/store/render.mjs                  all of them
//     node tool/store/render.mjs threats bots     only these
import {execFile} from 'node:child_process';
import {mkdir, mkdtemp, rm} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join, resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {promisify} from 'node:util';

const chrome = process.env.CHROME ?? 'google-chrome';
const output = resolve(import.meta.dirname, '../../build/store/cards');
const page = pathToFileURL(join(import.meta.dirname, 'page.html'));

/** What the store wants: how large, and how many points there are to each of them. */
const phone = {size: [1080, 1920], density: 2};
const tablet = {size: [1280, 720], density: 2};
const sizes = {
  threats: phone,
  puzzles: phone,
  bots: phone,
  analysis: phone,
  nologin: phone,
  coach: phone,
  repeat: phone,
  boards: phone,
  'tablet-threats': tablet,
  'tablet-puzzle': tablet,
  'tablet-bots': tablet,
  'tablet-report': tablet,
  'tablet-analysis': tablet,
  'tablet-coach': tablet,
  feature: {size: [1024, 500], density: 1},
};

async function take(name) {
  const {size, density} = sizes[name];
  const profile = await mkdtemp(join(tmpdir(), 'store-'));
  await promisify(execFile)(chrome, [
    '--headless=new',
    `--user-data-dir=${profile}`,
    '--no-first-run',
    '--hide-scrollbars',
    '--force-color-profile=srgb',
    `--force-device-scale-factor=${density}`,
    `--window-size=${size.join()}`,
    '--virtual-time-budget=4000',
    `--screenshot=${join(output, `${name}.png`)}`,
    `${page}?card=${name}`,
  ]);
  await rm(profile, {recursive: true, force: true, maxRetries: 5, retryDelay: 200});
}

const wanted = process.argv.length > 2 ? process.argv.slice(2) : Object.keys(sizes);
await mkdir(output, {recursive: true});
for (let next = 0; next < wanted.length; next += 4) await Promise.all(wanted.slice(next, next + 4).map(take));
