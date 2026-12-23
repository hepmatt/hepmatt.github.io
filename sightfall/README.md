# Sightfall

Learn piano pieces from sheet music. Notes slide down the lane as glass pills with their letter on them, and a MIDI piano plays them.
Built with Godot 4.8 (GDScript, no plugins).

![Canon in D in Arcade, with the lane, the fire, the running score and the player at the piano](docs/arcade.jpg)

## Play it on Windows

Download `sightfall-windows.zip` from the [latest release](https://github.com/hepmatt/hepmatt.github.io/releases/latest). This folder holds the source: open it in Godot 4.8 and export with the "Windows" preset to build it yourself.

1. Unzip the whole folder and run `Sightfall.exe`. Nothing else needs installing.
2. Plug the piano into the laptop by USB and switch it on. The menu says when it is found.
3. Close other music programs first. Windows usually lets only one program use a MIDI device.

Without a piano, the letter keys A to L play the white keys, for a quick look.

Songs you add go in the `Songs` folder beside `Sightfall.exe`. Copy the whole Sightfall folder to move your songs to another computer. Settings, learned scales, scores and your rank stay with the Windows user, so a new version finds them again. To take scores to another computer, copy `scores.json` from `%APPDATA%\Sightfall`.

## Two ways to play

**Arcade** fits any song into one octave, so anyone can start right away. Every note keeps its letter and moves to the octave from middle C, and a key counts in any octave: any C on your piano plays C. Every letter has its own color, on the notes, the lane and the keys. A sharp or flat is black glass with the color of its letter around it.

- **Easy**: the tune, one note at a time.
- **Medium**: a fuller tune with the bass under it, up to two keys at once.
- **Hard**: every note of the song. Where two notes land on one key, you play one and the game plays the other.

**Virtuoso** is for learning the real piece, on the keys it is written for. The right hand is blue and the left hand is orange, and you can practice each on its own.

- **Easy**: the root notes in the left hand, plain chords in the right.
- **Medium**: the root notes, with an easy version of the melody.
- **Hard**: everything on the sheet.

**Show all my keys in Virtuoso** in Settings lays out your whole keyboard instead of the octaves the song uses.

## Your piano's own sound

In Arcade your own keys are muted, so you only hear the song. When you hit a note, it sounds as it does in the song. The game reminds you to turn the piano's own volume down. **Mute my own playing** in Settings changes this to always or never.

## Add a song

Choose **Add sheet music**, or drop a file on the window.

| File | What happens |
| --- | --- |
| PDF printed from Ultimate Guitar (piano notation) | The notes are read from the pictures. This takes a few seconds per page. |
| MusicXML (.musicxml, .xml, .mxl) | Read exactly. The best choice when you can get it. |
| MIDI (.mid) | Read exactly, hands split by track or by pitch. |
| Chords over lyrics (.txt, or a PDF with real text) | Chords only, with no written rhythm. |

The PDF reader was built on clean computer-made notation. It does not read photos, handwriting or guitar tab. After reading, it adds up the rhythm of every bar and lists the bars that do not fit. A wrong pitch in a bar that adds up is not caught, so compare with the sheet if something sounds off.

## The sheet music

The staff across the top shows what you are playing, in step with the falling notes: the orange line is now. Notes take their color when you hit them. The game writes this staff itself from the notes, so it shows the version you picked, and small details such as slurs and fingering from the original sheet are not on it. It can be switched off in Settings.

## Train scales

Choose **Train scales**, a root, a kind of scale and a hand. Three runs in a row without a mistake, at the same speed, and the scale counts as learned. That opens the patterns: thirds, groups of four and broken chords. Major and minor scales show a common fingering on the notes.

## The fire

Good playing builds the fire along the lane. A rough patch smothers it, and glass shards tumble off the beat at the sides. It follows the last several notes, so one slip barely shows. It can be switched off in Settings.

## The meter and the report

The meter at the side shows how many of the notes so far you hit, in percent, your streak, and how far it is to the next multiplier.

After the last note comes a report: accuracy, best streak, how each part of the song went, whether you play early or late, which notes you missed most and what you pressed instead, and what to practice next.

Accuracy covers more than hitting the notes: a perfect hit counts in full, a good one 85% and an OK one 60%, and every extra key counts like one more missed note. Below the hits the report says where the missing percent went. Keys pressed before the first note or after the last one are not counted.

A TV often shows the picture a little late, which makes every hit seem late. When your hits are late, or early, by a steady amount, the report offers to correct it. **Timing correction** in Settings holds the same number.

A missed note sounds soft and slightly out of tune. Several misses in a row get quieter each time.

## Best scores and your rank

The game keeps your best points and best accuracy for every song, mode, level and speed, and for each choice of hand in Virtuoso. A slowed-down run never replaces a full-speed best. The song panel shows the best for what you have chosen, the report says when you beat it, and **Scores** lists them all. Choose a cell there to go to that song, set up the same way.

Every finished song also adds to a total that never goes down, and the total decides your rank: Beginner, Student, Performer, Soloist and Maestro, each in three steps.

- A first try or a new best adds all its points. Any other run adds a quarter.
- Virtuoso counts double.
- A lower speed counts for less: 70% speed adds 70% of the points.

"Watch it first", "Wait for me" and scales are not counted.

## Test yourself

Turn on **Hide the letters** in Settings to play without the note names.

## Two views

**Concert view** is the full stage: the hall, the grand piano with its player, and the fire. **Practice view** strips all of that away and leaves the lane, the notes, the keys and the sheet music, seen from higher up so that they fill the screen. It is the calmest to learn with and the lightest on the computer.

Press **V** to switch at any time, also in the middle of a song. The same buttons are on the first screen, in Settings and in the pause menu.

![The Minuet in G in the practice view: only the lane, the notes, the keys and the sheet music](docs/practice.jpg)

## Detail

These levels in Settings are for the concert view:

- **Low** is made for the built-in graphics of a small laptop. It lowers the sharpness of the 3D picture by itself if the chip can't keep up.
- **Medium** adds glow, smoother edges, more flames and flying embers.
- **High** adds live reflections on the lane, haze in the stage light, and the most flames and embers, and restarts the game to switch to a different renderer. It needs a real graphics card.

The game picks Low or Medium the first time. Notes are timed the same way at every level. If even Low runs slowly, the game points to the practice view.

The light and shadows in the hall were worked out in Blender beforehand and are stored in pictures, once for the camera at the keys and once for the first screen. So the hall looks nearly the same at every level, and costs a weak chip very little. How the fire lights each spot is stored too, so the hall glows as the fire grows.

## Play with the real recording

Pick a song, choose the recording (MP3, OGG or WAV), then tap Space or a piano key on the first beat of each bar. The notes then follow the recording, also when it is slowed down.

## Code map

| File | Job |
| --- | --- |
| `scripts/app.gd` | Settings, MIDI input, song library, theme |
| `scripts/menu.gd`, `settings.gd`, `line_up.gd` | Screens |
| `scripts/game.gd` | The playing screen: clock, sound, what is written on top |
| `scripts/stage.gd` | The hall: lights, camera, views and levels of detail. Stays loaded between screens |
| `scripts/lane.gd`, `shapes.gd` | Lane, keys, pills, letters, sparks, and the meshes for them |
| `scripts/fire.gd` | Flames along the lane, shards |
| `scripts/pianist.gd` | Puts the hands of the player at the grand piano on the notes |
| `scripts/meter.gd`, `report.gd`, `report_view.gd` | Running score, and the report at the end |
| `scripts/scores.gd`, `rank_bar.gd`, `score_board.gd` | Best scores and the rank: the rules, the bar, the table |
| `scripts/judge.gd` | Which key press counts for which note |
| `scripts/arranger.gd` | Chords, hands, and what each mode and level asks for |
| `scripts/pdf_text.gd` | Text and pictures out of a PDF |
| `scripts/sheet_reader.gd` | Notes out of pictures of sheet music |
| `scripts/music_xml.gd`, `midi_file.gd`, `chord_sheet.gd` | The other formats |
| `scripts/engraver.gd`, `score_strip.gd` | The staff: what to write, and drawing it |
| `scripts/recording.gd` | Lines the recording up with the bars |
| `scripts/synth.gd` | Piano sound |
| `scripts/scales.gd`, `training.gd` | Scale exercises and what counts as learned |
| `scripts/mood.gd` | How well it is going, for the fire |
| `scripts/view_tabs.gd` | The buttons that choose the view |
| `shaders/`, `art/` | Glass, lacquer, coals and flame; the fire loops, and the hall and player from Blender with their light |
| `tests/` | `godot --headless --path . res://tests/tests.tscn` |

Open the folder in Godot 4.8 to change the game. Export with the "Windows" preset.

## Credits

- Piano sound: Salamander Grand Piano by Alexander Holm, CC BY 3.0 (https://creativecommons.org/licenses/by/3.0/). Reduced to one velocity layer, every third note, shortened and resampled.
- Fonts: Besley and Libre Franklin (SIL Open Font License), accidentals from DejaVu Sans. See `fonts/LICENSES.txt`.
- Music symbols: Bravura by Steinberg (SIL Open Font License).
- The player at the piano is built from MakeHuman's base mesh, rig, skin, hair, suit and shoes (CC0, http://www.makehumancommunity.org). The hall, the grand piano, the other instruments and the fire were made for this game, the hall and piano in Blender.
- The starter songs are traditional or in the public domain, in simple arrangements made for this game.
