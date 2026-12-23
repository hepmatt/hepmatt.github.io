// A small piano made in the browser, so there are no sound files to download.

const Sound = (() => {
  let ctx, out;
  const cache = new Map();

  // Must first be called from a tap: phones keep a page silent until then.
  function wake() {
    if (!ctx) {
      const Ctx = window.AudioContext || window.webkitAudioContext;
      if (!Ctx) return false;
      // Lets iPhones play this page with the ring switch on silent, like a music app.
      try { if (navigator.audioSession) navigator.audioSession.type = 'playback'; } catch (e) { /* older browser */ }
      ctx = new Ctx();
      const soft = ctx.createDynamicsCompressor();
      out = ctx.createGain();
      out.gain.value = 0.75;
      out.connect(soft).connect(ctx.destination);
    }
    if (ctx.state !== 'running') ctx.resume().catch(() => {});
    return true;
  }

  // A struck string: partials a little sharp of exact multiples, the high ones dying away first.
  function tone(midi) {
    if (cache.has(midi)) return cache.get(midi);
    const rate = ctx.sampleRate, f0 = 440 * 2 ** ((midi - 69) / 12), length = Math.floor(rate * 2.6);
    const buffer = ctx.createBuffer(1, length, rate), data = buffer.getChannelData(0);
    for (let k = 1; k <= 12; k++) {
      const f = k * f0 * Math.sqrt(1 + 0.0004 * k * k);
      if (f > rate * 0.4) break;
      const level = (k === 1 ? 1 : 0.75 / k ** 1.25) * Math.abs(Math.sin(Math.PI * k / 8.3)) ** 0.5;
      const decay = (1.1 + 0.55 * k) * 2 ** ((midi - 60) / 24);
      const turn = 2 * Math.PI * f / rate, fade = Math.exp(-decay / rate);
      let amp = level;
      for (let i = 0; i < length; i++) { data[i] += amp * Math.sin(turn * i); amp *= fade; }
    }
    let peak = 0;
    for (let i = 0; i < length; i++) peak = Math.max(peak, Math.abs(data[i]));
    const attack = rate * 0.004, release = rate * 0.25;
    for (let i = 0; i < length; i++) data[i] *= Math.min(1, i / attack, (length - i) / release) / peak;
    cache.set(midi, buffer);
    return buffer;
  }

  let voices = [];
  function stop() {
    voices.forEach(v => {
      v.gain.gain.cancelScheduledValues(ctx.currentTime);
      v.gain.gain.setTargetAtTime(0, ctx.currentTime, 0.03);
      v.source.stop(ctx.currentTime + 0.2);
    });
    voices = [];
  }

  // chords is a list of { midi: [...], at } with at in seconds from now.
  function play(chords, { keep = false } = {}) {
    if (!wake()) return;
    if (!keep) stop();
    const start = ctx.currentTime + 0.03;
    for (const chord of chords) for (const midi of chord.midi) {
      const source = ctx.createBufferSource(), gain = ctx.createGain();
      source.buffer = tone(midi);
      gain.gain.value = 0.55 / Math.sqrt(chord.midi.length);
      source.connect(gain).connect(out);
      source.start(start + chord.at);
      const voice = { source, gain };
      source.onended = () => { voices = voices.filter(v => v !== voice); };
      voices.push(voice);
    }
  }
  return { wake, play, stop: () => ctx && stop(), note: midi => play([{ midi: [midi], at: 0 }], { keep: true }) };
})();
