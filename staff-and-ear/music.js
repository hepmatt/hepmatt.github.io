// Notes, sections and question making. No page code in here, so it can be tested on its own.

const LETTERS = ['C', 'D', 'E', 'F', 'G', 'A', 'B'];
const SEMITONES = [0, 2, 4, 5, 7, 9, 11];
const SHARP = '\u266f', FLAT = '\u266d';

// A note is { step, acc }. step counts white keys up from C0 (C4 is 28); acc is -1, 0 or 1.
function note(name) {
  const [, letter, mark, octave] = /^([A-G])([#b]?)(\d)$/.exec(name);
  return { step: LETTERS.indexOf(letter) + 7 * Number(octave), acc: { '#': 1, b: -1, '': 0 }[mark] };
}
const noteId = n => LETTERS[n.step % 7] + ({ 1: '#', '-1': 'b', 0: '' })[n.acc] + Math.floor(n.step / 7);
const midiOf = n => 12 * (Math.floor(n.step / 7) + 1) + SEMITONES[n.step % 7] + n.acc;
const letterOf = n => LETTERS[n.step % 7] + ({ 1: SHARP, '-1': FLAT, 0: '' })[n.acc];
const pretty = text => text.replace('#', SHARP).replace(/([A-G])b/, '$1' + FLAT);
const midiName = m => pretty(['C', 'C#', 'D', 'Eb', 'E', 'F', 'F#', 'G', 'Ab', 'A', 'Bb', 'B'][m % 12]);

const range = (from, to) => {
  const out = [];
  for (let s = note(from).step; s <= note(to).step; s++) out.push(noteId({ step: s, acc: 0 }));
  return out;
};

const KEYS = {
  G: { sharps: 1 }, D: { sharps: 2 }, A: { sharps: 3 },
  F: { flats: 1 }, Bb: { flats: 2 }, Eb: { flats: 3 },
};
const SHARP_ORDER = ['F', 'C', 'G'], FLAT_ORDER = ['B', 'E', 'A'];
const alteredLetters = key =>
  KEYS[key].sharps ? SHARP_ORDER.slice(0, KEYS[key].sharps) : FLAT_ORDER.slice(0, KEYS[key].flats);
const accidentalIn = (key, step) =>
  alteredLetters(key).includes(LETTERS[step % 7]) ? (KEYS[key].sharps ? 1 : -1) : 0;

const INTERVALS = [null, 'Minor 2nd', 'Major 2nd', 'Minor 3rd', 'Major 3rd', 'Perfect 4th', 'Tritone',
  'Perfect 5th', 'Minor 6th', 'Major 6th', 'Minor 7th', 'Major 7th', 'Octave'];
const CHORDS = { Major: [0, 4, 7], Minor: [0, 3, 7], Diminished: [0, 3, 6] };

const treble = names => names.map(n => 't:' + n);
const bass = names => names.map(n => 'b:' + n);
const withAccidentals = (names, side) => names.flatMap(n => {
  const letter = n[0], octave = n[1], out = [];
  if (!'EB'.includes(letter)) out.push(`${side}:${letter}#${octave}`);
  if (!'CF'.includes(letter)) out.push(`${side}:${letter}b${octave}`);
  return out;
});

const SECTIONS = {
  read: [
    { name: 'Treble landmarks', about: 'Three notes to steer by in the treble clef: middle C, G and the C above. Every other note is counted from the nearest one.',
      items: treble(['C4', 'G4', 'C5']), goal: 1.5 },
    { name: 'Treble staff', about: 'Every natural note from middle C to the G above the staff. This is mostly right hand territory.',
      items: treble(range('C4', 'G5')), goal: 2 },
    { name: 'Bass landmarks', about: 'Middle C, F and the C below, in the bass clef. The same idea as the treble landmarks, for the left hand.',
      items: bass(['C3', 'F3', 'C4']), goal: 1.5 },
    { name: 'Bass staff', about: 'Every natural note from low F to middle C. This is mostly left hand territory.',
      items: bass(range('F2', 'C4')), goal: 2 },
    { name: 'Both staves', about: 'The full piano staff, with notes above and below the lines. Check the clef first, then the note.',
      items: [...treble(range('C4', 'C6')), ...bass(range('C2', 'C4'))], grand: true, goal: 2 },
    { name: 'Sharps and flats', about: 'A sharp moves one key right and a flat moves one key left. These use the black keys.',
      items: [...withAccidentals(range('C4', 'G5'), 't'), ...withAccidentals(range('F2', 'B3'), 'b')], grand: true, goal: 2.5 },
    { name: 'Phrases', about: 'Four notes in a row, played left to right. Let your eyes move to the next note while your finger is still on this one.',
      items: [...treble(range('C4', 'G5')), ...bass(range('F2', 'C4'))], grand: true, phrase: 4, goal: 1.5 },
    { name: 'Key signatures', about: 'The sharps or flats at the start of the line count for the whole line, so an F in the key of G is played as F' + SHARP + '.',
      items: Object.keys(KEYS).flatMap(k => LETTERS.map(l => `${k}:${l}`)), keyed: true, grand: true, goal: 2.5 },
  ],
  hear: [
    { name: 'Higher or lower', about: 'Two notes, one after the other. Did the second go up or down? The gap shrinks to neighboring keys.',
      kind: 'direction', items: [12, 7, 4, 2, 1].flatMap(n => [`up:${n}`, `down:${n}`]) },
    { name: 'C, D and E', about: 'You hear the C chord, so your ear knows where home is, then one more note. Play that note.',
      kind: 'note', items: ['60', '62', '64'] },
    { name: 'Five fingers', about: 'The same game with C, D, E, F and G, the five notes under one hand.',
      kind: 'note', items: ['60', '62', '64', '65', '67'] },
    { name: 'C major scale', about: 'All seven white keys. Listen for how far from home each note feels.',
      kind: 'note', items: ['60', '62', '64', '65', '67', '69', '71'] },
    { name: 'First intervals', about: 'Two notes, and you name the distance between them. Five distances that sound clearly different.',
      kind: 'interval', items: ['2', '4', '5', '7', '12'] },
    { name: 'All intervals', about: 'All twelve distances, from neighboring keys to a full octave.',
      kind: 'interval', items: ['1', '2', '3', '4', '5', '6', '7', '8', '9', '10', '11', '12'] },
    { name: 'Chord colors', about: 'Three notes at once. Is the chord major, minor or diminished?',
      kind: 'chord', items: Object.keys(CHORDS) },
    { name: 'Play it back', about: 'A short tune in C. Play it back by ear, note for note.',
      kind: 'echo', items: ['3', '4'], length: 10 },
  ],
};
const roundLength = section => section.length || 20;

const pick = (list, rnd = Math.random) => list[Math.floor(rnd() * list.length)];

// Items that were missed lately come up more often. stats[item] = { n, miss } with miss from 0 to 1.
function pickItem(section, stats, last, rnd = Math.random) {
  const pool = section.items.filter(i => i !== last);
  const weight = i => {
    const s = stats[i];
    const base = s ? 0.6 + 4 * s.miss : 1.5;
    const [key, letter] = i.split(':');
    // Altered letters are the point of the key signature section.
    return section.keyed && alteredLetters(key).includes(letter) ? base * 3 : base;
  };
  let left = rnd() * pool.reduce((sum, i) => sum + weight(i), 0);
  for (const i of pool) if ((left -= weight(i)) <= 0) return i;
  return pool[pool.length - 1];
}

function recordAnswer(stats, item, right) {
  const s = stats[item] || { n: 0, miss: 0.4 };
  stats[item] = { n: s.n + 1, miss: s.miss * 0.7 + (right ? 0 : 0.3) };
}

// Reading: { clef, notes, items, key? }. Each note is one answer.
function readQuestion(section, stats, last, rnd = Math.random) {
  const item = pickItem(section, stats, last, rnd);
  if (section.keyed) {
    const [key, letter] = item.split(':');
    const clef = rnd() < 0.5 ? 't' : 'b';
    const steps = [];
    const [low, high] = clef === 't' ? ['C4', 'G5'] : ['F2', 'C4'];
    for (let s = note(low).step; s <= note(high).step; s++) if (LETTERS[s % 7] === letter) steps.push(s);
    const step = pick(steps, rnd);
    return { clef, key, notes: [{ step, acc: accidentalIn(key, step) }], items: [item] };
  }
  const [clef, name] = item.split(':');
  const notes = [note(name)], items = [item];
  if (section.phrase) {
    const own = section.items.filter(i => i[0] === clef).map(i => note(i.slice(2)).step);
    while (notes.length < section.phrase) {
      const from = notes[notes.length - 1].step;
      const next = from + pick([-3, -2, -2, -1, -1, -1, 1, 1, 1, 2, 2, 3], rnd);
      if (next < own[0] || next > own[own.length - 1]) continue;
      const n = { step: next, acc: 0 };
      notes.push(n);
      items.push(`${clef}:${noteId(n)}`);
    }
  }
  return { clef, notes, items };
}

// Listening: { item, sounds, answer, choices? }. sounds is a list of { midi: [...], at, home? } in seconds.
function hearQuestion(section, stats, last, index = 0, rnd = Math.random) {
  const between = (a, b) => a + Math.floor(rnd() * (b - a + 1));
  if (section.kind === 'echo') {
    const count = index < roundLength(section) / 2 ? 3 : 4;
    const scale = [60, 62, 64, 65, 67, 69, 71];
    const tune = [between(0, 4)];
    while (tune.length < count) {
      const next = tune[tune.length - 1] + pick([-2, -1, -1, 1, 1, 2, 3], rnd);
      if (next >= 0 && next < scale.length) tune.push(next);
    }
    const midi = tune.map(i => scale[i]);
    return { item: String(count), answer: midi, sounds: [homeChord(), ...midi.map((m, i) => ({ midi: [m], at: 1.3 + i * 0.6 }))] };
  }
  const item = pickItem(section, stats, last, rnd);
  if (section.kind === 'direction') {
    const [way, size] = item.split(':');
    const root = between(57, 76), second = root + (way === 'up' ? 1 : -1) * Number(size);
    return { item, answer: way === 'up' ? 'Higher' : 'Lower', choices: ['Lower', 'Higher'], root,
      sounds: [{ midi: [root], at: 0 }, { midi: [second], at: 0.75 }] };
  }
  if (section.kind === 'note') {
    return { item, answer: [Number(item)], sounds: [homeChord(), { midi: [Number(item)], at: 1.3 }] };
  }
  if (section.kind === 'interval') {
    const root = between(52, 67);
    return { item, root, answer: INTERVALS[item], choices: section.items.map(i => INTERVALS[i]), sounds: intervalSounds(root, Number(item)) };
  }
  const root = between(53, 65);
  return { item, root, answer: item, choices: section.items, sounds: chordSounds(root, item) };
}
const homeChord = () => ({ midi: [48, 60, 64, 67], at: 0, home: true });
const intervalSounds = (root, size) => [{ midi: [root], at: 0 }, { midi: [root + size], at: 0.75 }];
const chordSounds = (root, kind) => [{ midi: CHORDS[kind].map(n => root + n), at: 0 }];

// Where a note sits, told from the nearest landmark.
const LANDMARKS = {
  t: [['C4', 'middle C, on its own short line below the staff'], ['G4', 'the line the treble clef curls around'], ['C5', 'the third space up']],
  b: [['C3', 'the second space up'], ['F3', 'the line between the two dots of the bass clef'], ['C4', 'middle C, on its own short line above the staff']],
};
function whereIs(n, clef) {
  const marks = LANDMARKS[clef].map(([name, where]) => ({ name, where, away: n.step - note(name).step }));
  const near = marks.reduce((a, b) => (Math.abs(b.away) < Math.abs(a.away) ? b : a));
  if (!near.away) return `It is ${near.where}.`;
  const count = Math.abs(near.away);
  return `Count ${count} ${count === 1 ? 'step' : 'steps'} ${near.away > 0 ? 'up' : 'down'} from ${near.name === 'C4' ? 'middle C' : near.name[0] + ', ' + near.where}.`;
}

// Heat earned by a round: 0 none, 1 ember, 2 flame, 3 blaze.
function heatOf(section, { right, total, typical, replays }) {
  const share = right / total;
  if (share < 0.8) return 0;
  if (share < 0.9) return 1;
  const quick = section.goal ? typical !== null && typical <= section.goal : replays <= 2;
  return quick ? 3 : 2;
}
function median(list) {
  if (!list.length) return null;
  const s = [...list].sort((a, b) => a - b), m = s.length >> 1;
  return s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2;
}

if (typeof module !== 'undefined') {
  module.exports = { SECTIONS, INTERVALS, CHORDS, note, noteId, midiOf, letterOf, midiName, whereIs, heatOf, median,
    pickItem, recordAnswer, readQuestion, hearQuestion, roundLength, accidentalIn };
}
