{
const app = document.getElementById('app');
const say = text => { document.getElementById('say').textContent = text; };
const HEAT = ['Cold', 'Ember', 'Flame', 'Blaze'];
const TRACKS = { read: 'Sight reading', hear: 'Ear training' };

// ---- Saved progress, in this browser only ----
const STORE = 'staff-and-ear';
const fresh = () => ({ heat: {}, stats: {}, letters: true, at: 'read-1' });
let save = fresh();
try { save = { ...save, ...JSON.parse(localStorage.getItem(STORE) || '{}') }; } catch (e) { /* private browsing */ }
const keep = () => { try { localStorage.setItem(STORE, JSON.stringify(save)); } catch (e) { /* still playable */ } };

const parseId = id => {
  const m = /^(read|hear)-([1-8])$/.exec(id || '');
  return m && { id, track: m[1], n: Number(m[2]), section: SECTIONS[m[1]][m[2] - 1] };
};
const heat = id => save.heat[id] || 0;

// ---- The piano ----
const BLACK_AFTER = { 0: 1, 1: 3, 3: 6, 4: 8, 5: 10 }; // white key index -> pitch class of the black key on its right
const pianoKeys = () => {
  const white = LETTERS.map((l, i) => `<button class="white" data-pc="${SEMITONES[i]}" aria-label="${l}"><span>${save.letters ? l : ''}</span></button>`);
  const black = Object.entries(BLACK_AFTER).map(([i, pc]) =>
    `<button class="black" data-pc="${pc}" style="left:${(Number(i) + 1) * 100 / 7}%" aria-label="${LETTERS[i]} sharp"></button>`);
  return `<div class="piano">${white.join('')}${black.join('')}</div>`;
};

// ---- Fire ----
const flame = (cls = '') => `<svg class="flame ${cls}" viewBox="0 0 60 100" preserveAspectRatio="none" aria-hidden="true">
  <path class="outer" d="M30 0C34 22 58 38 58 68C58 88 46 100 30 100S2 88 2 68C2 50 14 44 17 26C22 32 25 36 26 42C31 30 32 14 30 0Z"/>
  <path class="inner" d="M31 40C34 54 46 60 46 78C46 92 39 100 30 100S14 92 14 79C14 68 21 64 23 55C27 59 28 62 29 65C31 57 32 48 31 40Z"/></svg>`;
const fireRow = `<div class="fire" aria-hidden="true">${[1, .72, .5, .38, .38, .5, .72, 1].map((h, i) =>
  `<i style="--h:${h};--d:${(i * 0.37) % 1.3}s">${flame()}</i>`).join('')}</div>`;

// ---- Home ----
let pickedId = parseId(location.hash.slice(1))?.id || (parseId(save.at) ? save.at : 'read-1');

function nextUp(track) {
  const i = SECTIONS[track].findIndex((_, k) => heat(`${track}-${k + 1}`) < 2);
  return `${track}-${i < 0 ? 8 : i + 1}`;
}

function keyboardOf(track) {
  const whites = SECTIONS[track].map((s, i) => {
    const id = `${track}-${i + 1}`, h = heat(id);
    return `<button class="white heat-${h}${id === pickedId ? ' picked' : ''}" data-id="${id}" aria-pressed="${id === pickedId}" aria-label="${i + 1}. ${s.name}, ${HEAT[h]}">${h ? flame() : ''}<span>${i + 1}</span></button>`;
  });
  const blacks = [1, 2, 4, 5, 6].map(i => `<i class="black" style="left:${i * 12.5}%"></i>`);
  const lit = SECTIONS[track].filter((_, i) => heat(`${track}-${i + 1}`) >= 2).length;
  return `<section class="track"><h2>${TRACKS[track]}<small>${lit} of 8 burning</small></h2><div class="piano eight">${whites.join('')}${blacks.join('')}</div></section>`;
}

let round = null;
function home() {
  round = null;
  document.onkeydown = null;
  const p = parseId(pickedId), h = heat(p.id);
  app.className = 'home';
  app.innerHTML = `
    <header>
      <a class="quiet back" href="https://hepmatt.github.io/">&lsaquo; Website</a>
      <h1>Staff and Ear</h1>
      <button id="settings" class="quiet gear" aria-label="Settings"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 7h9M19 7h1M4 17h1M11 17h9"/><circle cx="16" cy="7" r="3"/><circle cx="8" cy="17" r="3"/></svg></button>
    </header>
    <div class="tracks">${keyboardOf('read')}${keyboardOf('hear')}</div>
    <section class="picked-card">
      <h3>${p.n}. ${p.section.name}</h3>
      <p>${p.section.about}</p>
      <p class="goal">${goalText(p.section, h)}</p>
      <button id="start" class="main">${h ? 'Play again' : 'Start'}</button>
    </section>`;
  app.querySelectorAll('[data-id]').forEach(b => b.addEventListener('click', () => {
    pickedId = b.dataset.id;
    const { track, n } = parseId(pickedId);
    Sound.note((track === 'read' ? 60 : 48) + [0, 2, 4, 5, 7, 9, 11, 12][n - 1]);
    home();
    app.querySelector(`[data-id="${pickedId}"]`).focus({ preventScroll: true });
  }));
  document.getElementById('start').addEventListener('click', () => start(pickedId));
  document.getElementById('settings').addEventListener('click', settings);
}

function goalText(section, h) {
  const total = roundLength(section);
  if (h === 3) return 'Blaze. This one is yours.';
  if (h === 2) return section.goal
    ? `Flame. For a blaze, stay at 90% with a typical answer under ${section.goal} seconds.`
    : 'Flame. For a blaze, stay at 90% with no more than two replays.';
  if (h === 1) return `Ember. Get ${Math.ceil(total * .9)} of ${total} to turn it into a flame.`;
  return `Get ${Math.ceil(total * .8)} of ${total} to light this key.`;
}

// ---- Settings ----
function settings() {
  const box = document.createElement('dialog');
  box.innerHTML = `<h2>Settings</h2>
    <label class="switch"><input type="checkbox" id="letters" ${save.letters ? 'checked' : ''}><span>Show letters on the piano keys</span></label>
    <p>Turn the letters off once you know the keys. Your real piano has none.</p>
    <div id="wipe"><button class="quiet" id="ask-wipe">Erase my progress</button></div>
    <button class="main" id="done">Done</button>`;
  document.body.append(box);
  box.querySelector('#letters').addEventListener('change', e => { save.letters = e.target.checked; keep(); });
  box.querySelector('#ask-wipe').addEventListener('click', () => {
    box.querySelector('#wipe').innerHTML = '<p>This puts out every key and cannot be undone.</p><button class="quiet" id="wipe-now">Yes, erase it</button>';
    box.querySelector('#wipe-now').addEventListener('click', () => { save = { ...fresh(), letters: save.letters }; pickedId = 'read-1'; keep(); box.close(); });
  });
  box.querySelector('#done').addEventListener('click', () => box.close());
  box.addEventListener('close', () => { box.remove(); home(); });
  box.showModal();
}

// ---- A round ----
function start(id) {
  const p = parseId(id);
  save.at = id; keep();
  round = { ...p, total: roundLength(p.section), done: 0, right: 0, streak: 0, best: 0, times: [], recent: [], replays: 0, missed: [], last: null };
  if (location.hash !== '#' + id) location.hash = id;
  Sound.wake();
  app.className = `play ${p.track}`;
  app.innerHTML = `
    <header><button id="quit" class="quiet">Stop</button><h1>${p.section.name}</h1><span id="count"></span></header>
    <div class="progress"><i></i></div>
    <div class="stage">${fireRow}<div id="show"></div></div>
    <p id="hint"></p>
    <div id="answers"></div>`;
  document.getElementById('quit').addEventListener('click', leave);
  const usesPiano = p.track === 'read' || ['note', 'echo'].includes(p.section.kind);
  if (usesPiano) {
    document.getElementById('answers').innerHTML = pianoKeys();
    app.querySelectorAll('.piano button').forEach(b => {
      b.addEventListener('pointerdown', e => { e.preventDefault(); press(Number(b.dataset.pc)); });
      // Enter or Space on a focused key arrives as a click with no pointer behind it.
      b.addEventListener('click', e => { if (e.detail === 0) press(Number(b.dataset.pc)); });
    });
  }
  document.onkeydown = e => {
    if (e.ctrlKey || e.metaKey || e.altKey || e.repeat) return;
    const i = LETTERS.indexOf(e.key.toUpperCase());
    if (usesPiano && i >= 0) press(SEMITONES[i]);
    if (e.key === ' ' && round?.track === 'hear' && !e.target.closest('button')) { e.preventDefault(); replay(); }
  };
  ask();
}

function leave() {
  Sound.stop();
  pickedId = round.id;
  if (location.hash) history.replaceState(null, '', location.pathname + location.search);
  home();
}

function hint(text, tone = '') {
  const el = document.getElementById('hint');
  el.textContent = text;
  el.className = tone;
}

function meters() {
  document.getElementById('count').textContent = `${Math.min(round.done + 1, round.total)} of ${round.total}`;
  app.querySelector('.progress i').style.width = `${round.done / round.total * 100}%`;
  // Heat follows the last eight answers, so one slip dims the fire without putting it out.
  const warm = round.recent.reduce((a, b) => a + b, 0) / 8;
  app.querySelector('.fire').style.setProperty('--heat', warm.toFixed(2));
}

const later = (fn, ms) => { const mine = round; setTimeout(() => { if (round === mine) fn(); }, ms); };

function ask() {
  const r = round;
  if (r.done >= r.total) return finish();
  const stats = save.stats[r.id] || (save.stats[r.id] = {});
  r.q = r.track === 'read' ? readQuestion(r.section, stats, r.last) : hearQuestion(r.section, stats, r.last, r.done);
  r.at = 0;
  clearKeys();
  meters();
  if (r.track === 'read') {
    drawRead();
    hint(r.section.phrase ? 'Play the four notes from left to right' : 'Which key is this?');
    r.clock = performance.now();
    r.open = true;
  } else askHear();
}

function clearKeys() {
  app.querySelectorAll('.piano button').forEach(b => {
    b.classList.remove('good', 'bad');
    b.querySelector('span')?.replaceChildren(save.letters ? b.getAttribute('aria-label') : '');
  });
}
const keyFor = pc => app.querySelector(`.piano [data-pc="${pc}"]`);

// Reading
function drawRead(wrong = false) {
  const { q, at, section } = round;
  const states = q.notes.map((_, i) => (i < at ? 'past' : i === at ? (wrong ? 'wrong' : 'now') : ''));
  const labels = q.notes.map((n, i) => (i < at || (wrong && i === at) ? letterOf(n) : ''));
  document.getElementById('show').innerHTML = drawStaff({ clef: q.clef, notes: q.notes, key: q.key, grand: section.grand, states: section.phrase || wrong || at ? states : [], labels });
}

function score(item, right) {
  const r = round;
  recordAnswer(save.stats[r.id], item, right);
  keep();
  r.last = item;
  r.done++;
  r.recent = [...r.recent, right ? 1 : 0].slice(-8);
  if (right) { r.right++; r.streak++; r.best = Math.max(r.best, r.streak); } else { r.streak = 0; }
}

function press(pc) {
  const r = round;
  if (!r || !r.open) return;
  if (r.track === 'hear') return pressHear(pc);
  const n = r.q.notes[r.at], midi = midiOf(n), right = midi % 12 === pc;
  // Sound the key that was pressed, in the octave nearest the written note.
  let heard = midi - midi % 12 + pc;
  if (heard - midi > 6) heard -= 12;
  if (midi - heard > 6) heard += 12;
  Sound.note(heard);
  if (r.clock !== null) r.times.push((performance.now() - r.clock) / 1000);
  score(r.q.items[r.at], right);
  clearKeys();
  if (right) {
    keyFor(pc).classList.add('good');
    r.at++;
    drawRead();
    meters();
    hint(cheer(), 'good');
    r.clock = performance.now();
    if (r.at >= r.q.notes.length) { r.open = false; later(ask, r.section.phrase ? 600 : 420); }
  } else {
    r.open = false;
    r.missed.push({ clef: r.q.clef, key: r.q.key, note: n });
    keyFor(pc).classList.add('bad');
    keyFor(midi % 12).classList.add('good');
    drawRead(true);
    meters();
    const plain = LETTERS[n.step % 7], bend = n.acc > 0 ? 'sharp' : 'flat';
    const sign = !n.acc ? '' : r.q.key ? ` That is ${plain}, and the key signature makes every ${plain} ${bend}.`
      : ` That is ${plain}, and the ${bend} moves it one key ${n.acc > 0 ? 'right' : 'left'}.`;
    explain(`This is ${letterOf(n)}. ${whereIs(n, r.q.clef)}${sign}`, () => {
      clearKeys();
      r.at++;
      if (r.at >= r.q.notes.length) return ask();
      drawRead();
      hint('Carry on from the next note');
      r.clock = performance.now();
      r.open = true;
    });
  }
}

const cheer = () => (round.streak >= 5 && round.streak % 5 === 0 ? `${round.streak} in a row` : 'Yes');

// A miss waits for the player, since reading why is where the learning happens.
function explain(text, next) {
  hint(text, 'bad');
  say(text);
  const go = document.createElement('button');
  go.className = 'main next';
  go.textContent = 'Next';
  go.addEventListener('click', () => { go.remove(); next(); });
  app.querySelector('.stage').append(go);
  go.focus({ preventScroll: true });
}

// Listening
const ASK = {
  direction: 'Was the second note higher or lower?',
  note: 'The home chord, then one note. Which key?',
  interval: 'How far apart are the two notes?',
  chord: 'What kind of chord is it?',
  echo: 'After the home chord, play the tune back',
};
function askHear() {
  const r = round, kind = r.section.kind;
  const dots = r.q.sounds.map(s => `<i class="${s.home ? 'home-dot' : ''}"></i>`).join('');
  document.getElementById('show').innerHTML = `
    <button id="replay" aria-label="Hear it again"><svg viewBox="0 0 120 120" aria-hidden="true"><circle cx="60" cy="60" r="56"/><path d="M34 49h13l18-15v52L47 71H34z"/><path class="wave" d="M76 47q9 13 0 26M87 38q16 22 0 44"/></svg></button>
    <div class="dots" aria-hidden="true">${dots}</div><p class="again">Tap to hear it again</p>`;
  document.getElementById('replay').addEventListener('click', replay);
  if (r.q.choices) {
    const box = document.getElementById('answers');
    box.innerHTML = `<div class="choices n${r.q.choices.length}">${r.q.choices.map(c => `<button data-c="${c}">${c}</button>`).join('')}</div>`;
    box.querySelectorAll('button').forEach(b => b.addEventListener('click', () => choose(b.dataset.c)));
  }
  hint(ASK[kind]);
  r.open = true;
  playSounds(r.q.sounds);
}

function playSounds(sounds) {
  Sound.play(sounds);
  const q = round.q, dots = [...app.querySelectorAll('.dots i')];
  dots.forEach(d => d.classList.remove('on'));
  sounds.forEach((s, i) => later(() => { if (round.q === q) dots[i]?.classList.add('on'); }, s.at * 1000 + 30));
}

function replay() {
  const r = round;
  if (!r.open) return playSounds(r.q.sounds);
  r.replays++;
  if (r.section.kind === 'echo') { r.at = 0; clearKeys(); }
  playSounds(r.q.sounds);
}

function choose(choice) {
  const r = round;
  if (!r.open) return;
  r.open = false;
  const right = choice === r.q.answer;
  score(r.q.item, right);
  app.querySelectorAll('.choices button').forEach(b => {
    if (b.dataset.c === r.q.answer) b.classList.add('good');
    else if (b.dataset.c === choice) b.classList.add('bad');
  });
  meters();
  if (right) { hint(cheer(), 'good'); return later(ask, 750); }
  r.missed.push({ text: missName(r) });
  let text, compare = [];
  if (r.section.kind === 'direction') {
    text = `It went ${r.q.answer === 'Higher' ? 'up' : 'down'}. Tap the speaker and hum along to feel it move.`;
  } else if (r.section.kind === 'interval') {
    const size = INTERVALS.indexOf(choice);
    text = `It was a ${r.q.answer.toLowerCase()}, ${halfSteps(r.q.item)}. You will hear your answer first, then the right one.`;
    compare = intervalSounds(r.q.root, size);
  } else {
    text = `It was ${r.q.answer.toLowerCase()}. You will hear your answer first, then the right one.`;
    compare = chordSounds(r.q.root, choice);
  }
  if (compare.length) {
    const wait = compare.length > 1 ? 2 : 1.5;
    Sound.play([...compare, ...r.q.sounds.map(s => ({ ...s, at: s.at + wait }))]);
  }
  explain(text.replace('a octave', 'an octave'), ask);
}

function pressHear(pc) {
  const r = round, want = r.q.answer[r.at], right = want % 12 === pc;
  if (r.at === 0) Sound.stop();
  Sound.note(60 + pc);
  clearKeys();
  if (right) {
    keyFor(pc).classList.add('good');
    r.at++;
    if (r.at < r.q.answer.length) return hint(`${r.at} of ${r.q.answer.length}`, 'good');
    r.open = false;
    score(r.q.item, true);
    meters();
    hint(cheer(), 'good');
    return later(ask, 900);
  }
  r.open = false;
  score(r.q.item, false);
  r.missed.push({ text: missName(r) });
  keyFor(pc).classList.add('bad');
  keyFor(want % 12).classList.add('good');
  meters();
  const names = r.q.answer.map(midiName);
  const gap = Math.abs(want - (60 + pc)), way = want > 60 + pc ? 'higher' : 'lower';
  const text = r.section.kind === 'echo'
    ? `The tune was ${names.join(', ')}. ${r.at ? `You had ${r.at} right before the slip.` : 'Tap the speaker to hear where it starts.'}`
    : `It was ${names[0]}, ${halfSteps(gap)} ${way} than your ${midiName(60 + pc)}. Tap the speaker to compare.`;
  explain(text, ask);
}

const halfSteps = n => `${n} half ${Number(n) === 1 ? 'step' : 'steps'}`;

function missName(r) {
  const k = r.section.kind;
  if (k === 'interval') return r.q.answer;
  if (k === 'chord') return r.q.answer;
  if (k === 'note') return midiName(Number(r.q.item));
  if (k === 'echo') return `${r.q.item} note tunes`;
  const [way, size] = r.q.item.split(':');
  return `${way === 'up' ? 'Up' : 'Down'} ${halfSteps(size)}`;
}

// ---- Results ----
function finish() {
  const r = round, typical = median(r.times), before = heat(r.id);
  const got = heatOf(r.section, { right: r.right, total: r.total, typical, replays: r.replays });
  const now = Math.max(before, got);
  save.heat[r.id] = now;
  const allLit = SECTIONS[r.track].every((_, i) => heat(`${r.track}-${i + 1}`) >= 2);
  const next = nextUp(r.track), moveOn = now >= 2 && next !== r.id && !allLit;
  if (moveOn) save.at = next;
  keep();
  document.onkeydown = null;

  const title = got > before ? ['', 'An ember is lit', 'The key is burning', 'A full blaze'][got]
    : got === 0 ? 'Not lit yet' : got === before ? `${HEAT[got]} held` : `${HEAT[before]} kept from before`;
  const facts = [[`${r.right} of ${r.total}`, 'right'], [r.best, 'best run']];
  if (r.track === 'read') facts.push([typical === null ? 'n/a' : `${typical.toFixed(1)} s`, 'typical answer']);
  else facts.push([r.replays, r.replays === 1 ? 'replay' : 'replays']);

  let work = '';
  if (r.missed.length && r.track === 'read') {
    const seen = new Map(r.missed.map(m => [`${m.clef}${m.key || ''}${noteId(m.note)}`, m]));
    work = `<h3>Worth another look</h3><div class="missed">${[...seen.values()].slice(0, 6).map(m =>
      `<figure>${drawStaff({ clef: m.clef, key: m.key, notes: [m.note] })}<figcaption>${letterOf(m.note)}</figcaption></figure>`).join('')}</div>`;
  } else if (r.missed.length) {
    work = `<h3>Worth another listen</h3><p>${[...new Set(r.missed.map(m => m.text))].join(', ')}</p>`;
  }
  if (work) work += '<p class="small">These will come up more often until you get them.</p>';

  app.className = 'done';
  app.innerHTML = `
    <div class="hearth heat-${got}"><div class="big">${flame('one')}${flame('two')}${flame('three')}</div><h1>${title}</h1><p>${r.section.name}</p></div>
    <div class="result">
      <dl>${facts.map(([v, k]) => `<div><dd>${v}</dd><dt>${k}</dt></div>`).join('')}</dl>
      <p class="goal">${goalText(r.section, now)}</p>
      ${work}
      <div class="buttons">
        ${moveOn ? `<button class="main" id="go-next">Next: ${parseId(next).section.name}</button>` : ''}
        <button class="${moveOn ? 'quiet' : 'main'}" id="go-again">Play again</button>
        <button class="quiet" id="go-home">All sections</button>
      </div>
    </div>`;
  say(`${title}. ${r.right} of ${r.total} right.`);
  if (got) Sound.play([48, 55, 60, 64, 67, 72].slice(0, got * 2).map((m, i) => ({ midi: [m], at: i * 0.11 })));
  document.getElementById('go-next')?.addEventListener('click', () => start(next));
  document.getElementById('go-again').addEventListener('click', () => start(r.id));
  document.getElementById('go-home').addEventListener('click', () => { const id = moveOn ? next : r.id; leave(); pickedId = id; home(); });
  round = { id: r.id }; // Late timers from the finished round no longer match, and nothing is open.
}

// The phone's back button leaves a round instead of the page.
addEventListener('hashchange', () => {
  const id = location.hash.slice(1);
  if (round && id === round.id) return;
  Sound.stop();
  if (parseId(id)) pickedId = id; else if (round) pickedId = round.id;
  home();
});
// Time spent away from the page says nothing about reading speed.
document.addEventListener('visibilitychange', () => { if (document.hidden && round) round.clock = null; });

home();

// Offline use, on the real site only.
if ('serviceWorker' in navigator && /(^localhost$|\.github\.io$)/.test(location.hostname)) navigator.serviceWorker.register('sw.js').catch(() => {});
}
