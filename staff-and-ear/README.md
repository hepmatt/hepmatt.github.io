# Staff and Ear

A phone game for sight reading and ear training. Plain HTML, CSS and JavaScript with no build step: open `index.html` through any web server.

| File | What it holds |
| --- | --- |
| `music.js` | Notes, the 16 sections, question making, scoring rules. Change sections here. |
| `staff.js`, `glyphs.js` | Drawing the staff |
| `sound.js` | The piano sound, made in the browser |
| `app.js` | Screens, rounds, saved progress |
| `sw.js` | Offline use. Raise the number in `CACHE` when the list of files changes. |

Rules: 80% lights an ember, 90% a flame. A blaze also needs quick answers (reading) or at most two replays (listening). Missed items come up more often. Progress is saved in the browser under the key `staff-and-ear`.

Fonts in `fonts/` and the glyph outlines are under the SIL Open Font License.
