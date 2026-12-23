// Draws the staff as SVG. One staff space is 10 units, one white-key step is 5.

function drawStaff({ clef, notes, key = null, grand = false, states = [], labels = [] }) {
  const left = grand ? 14 : 4;
  const sigCount = key ? alteredLetters(key).length : 0;
  const first = left + 40 + (sigCount ? sigCount * 10 + 6 : 0) + 22;
  const gap = 34, right = first + (notes.length - 1) * gap + 34;
  // y of the top line of each staff. The bottom lines are E4 (treble) and G2 (bass).
  const trebleTop = 34, bassTop = grand ? 124 : 34;
  const height = grand ? 202 : 112;
  const y = (step, c) => (c === 't' ? trebleTop + 40 - (step - 30) * 5 : bassTop + 40 - (step - 18) * 5);
  const parts = [];

  const staff = (top, c) => {
    for (let i = 0; i < 5; i++) parts.push(`<path class="line" d="M${left} ${top + i * 10}H${right}"/>`);
    // Each clef glyph hangs on the line it names: G4 for treble, F3 for bass.
    parts.push(`<path class="ink" transform="translate(${left + 5} ${y(c === 't' ? 32 : 24, c)})" d="${GLYPHS[c === 't' ? 'treble' : 'bass']}"/>`);
    if (key) {
      const sharp = !!KEYS[key].sharps;
      const spots = sharp ? ['F5', 'C5', 'G5'] : ['B4', 'E5', 'A4'];
      spots.slice(0, sigCount).forEach((name, i) => {
        const step = note(name).step - (c === 't' ? 0 : 14);
        parts.push(`<path class="ink" transform="translate(${left + 38 + i * 10} ${y(step, c)})" d="${GLYPHS[sharp ? 'sharp' : 'flat']}"/>`);
      });
    }
  };
  if (grand || clef === 't') staff(trebleTop, 't');
  if (grand || clef === 'b') staff(bassTop, 'b');
  const top = grand || clef === 't' ? trebleTop : bassTop;
  const bottom = (grand || clef === 'b' ? bassTop : trebleTop) + 40;
  parts.push(`<path class="bar" d="M${left} ${top}V${bottom}M${right} ${top}V${bottom}"/>`);
  // The brace glyph is one staff (40 units) tall, so stretch it over both.
  if (grand) parts.push(`<path class="ink" transform="translate(2 ${bottom}) scale(2.2 ${(bottom - top) / 40})" d="${GLYPHS.brace}"/>`);

  notes.forEach((n, i) => {
    const x = first + i * gap, cy = y(n.step, clef);
    const lineTop = clef === 't' ? trebleTop : bassTop;
    for (let ly = lineTop + 50; ly <= cy + 0.1; ly += 10) parts.push(`<path class="ledger" d="M${x - 5} ${ly}h22"/>`);
    for (let ly = lineTop - 10; ly >= cy - 0.1; ly -= 10) parts.push(`<path class="ledger" d="M${x - 5} ${ly}h22"/>`);
    const down = cy <= lineTop + 20;
    const stem = down ? `M${x + 0.6} ${cy + 1.7}V${cy + 35}` : `M${x + 11.2} ${cy - 1.7}V${cy - 35}`;
    const mark = !key && n.acc ? `<path transform="translate(${x - 14} ${cy})" d="${GLYPHS[n.acc > 0 ? 'sharp' : 'flat']}"/>` : '';
    parts.push(`<g class="note ${states[i] || ''}"><path transform="translate(${x} ${cy})" d="${GLYPHS.head}"/><path class="stem" d="${stem}"/>${mark}</g>`);
    if (labels[i]) {
      const ly = down ? cy - 9 : cy + 17;
      parts.push(`<text class="name" x="${x + 6}" y="${ly}">${labels[i]}</text>`);
    }
  });
  return `<svg class="staff" viewBox="-8 0 ${right + 14} ${height}" role="img" aria-label="Notes on a staff">${parts.join('')}</svg>`;
}
