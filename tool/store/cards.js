// Puts the pictures of the app together with a headline. page.html?card=threats shows one of them, 1080 by 1920.
const shots = '../../build/store/shots';

/** How wide the phone in the pictures is, in its own units. */
const phone = 412;

const colours = {
  blue: {light: '#3a5b90', dark: '#26406c', glow: '#6fa0f2', accent: '#ffcb6b'},
  teal: {light: '#1d7372', dark: '#12504f', glow: '#47cdbb', accent: '#ffd479'},
  violet: {light: '#5d4a9e', dark: '#413377', glow: '#a78bfa', accent: '#ffcf70'},
  green: {light: '#39754e', dark: '#245238', glow: '#74d492', accent: '#ffdb80'},
  amber: {light: '#a9662a', dark: '#82481a', glow: '#ffc25c', accent: '#ffe08a'},
  red: {light: '#97424a', dark: '#702c35', glow: '#ff8a7a', accent: '#ffd27a'},
  sea: {light: '#286b99', dark: '#194a70', glow: '#5cc0f5', accent: '#ffd479'},
  plum: {light: '#8a3f82', dark: '#642a60', glow: '#f08ae0', accent: '#ffd27a'},
};

function make(tag, style = {}, ...children) {
  const [name, ...classes] = tag.split('.');
  const element = document.createElement(name);
  element.classList.add(...classes);
  for (const [key, value] of Object.entries(style)) {
    if (key in element && key !== 'width' && key !== 'height') element[key] = value;
    else element.style[key] = typeof value === 'number' ? `${value}px` : value;
  }
  element.append(...children);
  return element;
}

/** What is between two heights and two sides of a page of the app, in the units of the phone. */
function cut(tag, name, {rows: [top, bottom], columns: [left, right] = [0, phone], width, ...style}) {
  const scale = width / (right - left);
  return make(tag, {position: 'absolute', overflow: 'hidden', width, height: (bottom - top) * scale, ...style},
    make('img', {src: `${shots}/${name}.png`, width: phone * scale, left: -left * scale, top: -top * scale}));
}

/**
 * A page of the app in pieces, one below the other. Those with a width of their own are larger than the page, and stand
 * out of it. `gap` is what there is above a piece.
 */
function screen(name, {left, top, width, transform = ''}, ...pieces) {
  const all = make('div', {position: 'absolute', left, top, width, transform});
  const page = make('div.screen', {left: 0, top: 0, width});
  all.append(page);
  let height = 0;
  for (const {gap = 0, width: own, radius = 34, ...piece} of pieces) {
    height += gap;
    const part = own
      ? cut('div.part', name, {...piece, width: own, left: (width - own) / 2, top: height, borderRadius: `${radius}px`})
      : cut('div', name, {...piece, width, left: 0, top: height});
    (own ? all : page).append(part);
    height += parseFloat(part.style.height);
  }
  page.style.height = `${height}px`;
  return all;
}

const board = (name, {width, ...place}) => make('img.board', {src: `${shots}/${name}.png`, width, height: width, ...place});

/** What a sign means, beside it. The sign is where the board has it, and `isLeft` is the text if it is on the left. */
const label = (sign, text, {x, y, isLeft, color}) =>
  make(`div.label${isLeft ? '.left' : ''}`, {top: y - 36, [isLeft ? 'right' : 'left']: isLeft ? 1080 - x - 36 : x - 36, background: color},
    make('img', {src: `${shots}/sign-${sign}.png`}), make('span', {}, text));

const red = '#b3261e';
const blue = '#1b3fa6';

const cards = {
  threats: {
    look: 'blue',
    headline: 'See <em>every threat</em>\non the board',
    draw(scene) {
      const width = 1000;
      const top = 372;
      const scale = 900 / phone;
      scene.append(screen('phone-threats', {left: 90, top, width: 900},
        {rows: [0, 55]}, {rows: [56, 452], columns: [8, 404], width, radius: 14}, {rows: [452, 624], gap: 8}));
      // Where the signs are, in squares from the corner of the board.
      const at = (x, y) => ({x: 40 + width * (0.0393 + 0.1152 * x), y: top + 55 * scale + width * (0.0393 + 0.1152 * y)});
      scene.append(
        label('undefended', 'Hanging', {...at(4.14, 1.14), isLeft: true, color: red}),
        label('mateThreat', 'Mate threat', {...at(4.14, 7.14), isLeft: true, color: red}),
        label('pin', 'Pinned', {...at(5.3, 5.5), color: blue}),
      );
    },
  },
  puzzles: {
    look: 'teal',
    headline: '<em>Free</em> offline\nchess puzzles',
    says: 'No login, no account needed',
    draw(scene) {
      scene.append(
        screen('phone-storm', {left: 424, top: 462, width: 600, transform: 'rotate(8deg)'}, {rows: [0, 620]}),
        screen('phone-puzzle', {left: 78, top: 500, width: 726, transform: 'rotate(-3deg)'},
          {rows: [0, 474]}, {rows: [478, 532], columns: [6, 236], width: 810}, {rows: [538, 646], gap: 12}, {rows: [668, 740]}),
      );
    },
  },
  bots: {
    look: 'violet',
    headline: 'Play bots with\n<em>character</em>',
    says: 'Or Maia, who plays like a person',
    draw(scene) {
      scene.append(screen('phone-bots', {left: 100, top: 442, width: 880},
        {rows: [0, 224]}, {rows: [226, 404], width: 1020}, {rows: [404, 648], gap: 12}));
    },
  },
  analysis: {
    look: 'green',
    headline: '<em>Analyse</em>\nevery game',
    says: 'See where it turned, and what was better',
    draw(scene) {
      scene.append(screen('phone-report', {left: 130, top: 436, width: 820},
        {rows: [0, 468]}, {rows: [525, 572]}, {rows: [624, 738], width: 1010, gap: 10}, {rows: [800, 853], gap: 18}));
    },
  },
  nologin: {
    look: 'amber',
    headline: 'No login.\n<em>No account needed.</em>',
    says: 'No ads, and it works offline',
    size: 108,
    draw(scene) {
      scene.append(screen('phone-today', {left: 100, top: 436, width: 880},
        {rows: [0, 376]}, {rows: [377, 629], columns: [4, 408], width: 1020, gap: 16}));
    },
  },
  coach: {
    look: 'red',
    headline: 'Learn <em>why</em> it\nwas a mistake',
    says: 'The game waits while you think again',
    draw(scene) {
      scene.append(screen('phone-coach', {left: 100, top: 462, width: 880},
        {rows: [0, 508]}, {rows: [509, 562], width: 1020}, {rows: [562, 676], gap: 14}));
    },
  },
  repeat: {
    look: 'sea',
    headline: '<em>Remember</em>\nwhat you learn',
    says: 'Puzzles come back before you forget them',
    draw(scene) {
      scene.append(screen('phone-spaced', {left: 100, top: 462, width: 880},
        {rows: [0, 394]}, {rows: [398, 586], columns: [14, 398], width: 1000}, {rows: [590, 760]}));
    },
  },
  boards: {
    look: 'plum',
    headline: 'Make it <em>yours</em>',
    says: '180 boards and 140 sets of pieces',
    draw(scene) {
      const size = 540;
      const gap = 36;
      const all = make('div', {position: 'absolute', left: -330, top: 300, width: 1700, height: 2300, transform: 'rotateX(20deg) rotateZ(-13deg)', transformStyle: 'preserve-3d'});
      for (let index = 0; index < 12; index++) {
        all.append(board(`look-${index + 1}`, {width: size, left: (index % 3) * (size + gap), top: Math.floor(index / 3) * (size + gap)}));
      }
      scene.append(all);
    },
  },
  // At the top of the page, and the only one that Google asks for. It must not say that the app is free.
  feature: {
    look: 'blue',
    headline: 'Get better\nat chess,\n<em>even offline</em>',
    size: 76,
    draw(scene) {
      const width = 470;
      const at = (x, y) => ({x: width * (0.0393 + 0.1152 * x), y: width * (0.0393 + 0.1152 * y)});
      const group = make('div', {position: 'absolute', left: 522, top: 12, width, height: width, transform: 'rotateX(14deg) rotateY(-16deg) rotateZ(4deg)'});
      const sign = (kind, text, {x, y}) => make('div.label.small', {right: width - x - 20, top: y - 20, background: red}, make('img', {src: `${shots}/sign-${kind}.png`}), make('span', {}, text));
      group.append(board('board', {left: 0, top: 0, width}), sign('mateThreat', 'Mate threat', at(4.14, 7.14)), sign('undefended', 'Hanging', at(4.14, 1.14)));
      scene.append(group);
    },
  },
};

// Nothing may be added to the pictures for tablets.
for (const name of ['threats', 'puzzle', 'bots', 'report', 'analysis', 'coach']) {
  cards[`tablet-${name}`] = {look: 'blue', draw: (scene) => scene.append(make('img', {src: `${shots}/tablet-${name}.png`, width: 1280, position: 'absolute'}))};
}

const asked = new URLSearchParams(location.search).get('card') ?? 'threats';
const {look, headline, says, size = 122, draw} = cards[asked];
const root = document.documentElement.style;
for (const [key, value] of Object.entries(colours[look])) root.setProperty(`--${key}`, value);
root.setProperty('--index', Object.keys(cards).indexOf(asked));
const scene = make('div.scene');
draw(scene);
document.body.classList.add(asked);
document.body.append(make('div.back'), scene);
if (headline) document.body.append(make('h1', {innerHTML: headline, fontSize: size}));
if (says) document.body.append(make('p.says', {top: 98 + headline.split('\n').length * size * 0.98}, says));
