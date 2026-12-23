# Sightfall

Learn piano pieces from sheet music. Notes fall onto the keyboard with their letter on them, and a MIDI piano plays them.
Built with Godot 4.8 (GDScript, no plugins).

![Greensleeves with the staff on top, falling notes and the keyboard](docs/greensleeves.png)

## Play it on Windows

This folder holds the source. Export it from Godot with the "Windows" preset to get `Sightfall.exe`, or use the ready-made zip if you were given one.

1. Unzip the whole folder and run `Sightfall.exe`. Nothing else needs installing.
2. Plug the piano into the laptop by USB and switch it on. The menu says when it is found.
3. Close other music programs first. Windows usually lets only one program use a MIDI device.

Without a piano, the letter keys A to L play the white keys, for a quick look.

Songs you add go in the `Songs` folder beside `Sightfall.exe`. Copy the whole Sightfall folder to move your songs to another computer. Settings and learned scales stay with the Windows user.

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

The staff across the top shows what you are playing, in step with the falling notes: the orange line is now. Notes turn blue or orange when you hit them. The game writes this staff itself from the notes, so on Easy and Medium it shows the easier version, and small details such as slurs and fingering from the original sheet are not on it. It can be switched off in Settings.

## Train scales

Choose **Train scales**, a root, a kind of scale and a hand. Three runs in a row without a mistake, at the same speed, and the scale counts as learned. That opens the patterns: thirds, groups of four and broken chords. Major and minor scales show a common fingering on the notes.

## The background

Good playing builds a fire above the keys. A rough patch breaks it into mismatched shapes at the sides. It follows the last several notes, so one slip barely shows. It can be switched off in Settings.

## Test yourself

Turn on **Hide the letters** in Settings to play without the note names.

## Difficulty

- **Easy**: the root notes in the left hand, plain chords in the right.
- **Medium**: roots in the left hand, a simplified melody in the right. If the sheet has no melody written, this is the top line of the right hand part.
- **Hard**: everything on the sheet.

## Play with the real recording

Pick a song, choose the recording (MP3, OGG or WAV), then tap Space or a piano key on the first beat of each bar. The notes then follow the recording, also when it is slowed down.

## Code map

| File | Job |
| --- | --- |
| `scripts/app.gd` | Settings, MIDI input, song library, theme |
| `scripts/menu.gd`, `settings.gd`, `line_up.gd` | Screens |
| `scripts/game.gd` | Falling notes, keyboard, clock |
| `scripts/judge.gd` | Which key press counts for which note |
| `scripts/arranger.gd` | Chords, hands and difficulties |
| `scripts/pdf_text.gd` | Text and pictures out of a PDF |
| `scripts/sheet_reader.gd` | Notes out of pictures of sheet music |
| `scripts/music_xml.gd`, `midi_file.gd`, `chord_sheet.gd` | The other formats |
| `scripts/engraver.gd`, `score_strip.gd` | The staff: what to write, and drawing it |
| `scripts/recording.gd` | Lines the recording up with the bars |
| `scripts/synth.gd` | Piano sound |
| `scripts/scales.gd`, `training.gd` | Scale exercises and what counts as learned |
| `scripts/mood.gd`, `backdrop.gd`, `backdrop.gdshader` | The background |
| `tests/` | `godot --headless --path . res://tests/tests.tscn` |

Open the folder in Godot 4.8 to change the game. Export with the "Windows" preset.

## Credits

- Piano sound: Salamander Grand Piano by Alexander Holm, CC BY 3.0 (https://creativecommons.org/licenses/by/3.0/). Reduced to one velocity layer, every third note, shortened and resampled.
- Fonts: Besley and Libre Franklin (SIL Open Font License), accidentals from DejaVu Sans. See `fonts/LICENSES.txt`.
- Music symbols: Bravura by Steinberg (SIL Open Font License).
- The starter songs are traditional or in the public domain, in simple arrangements made for this game.
