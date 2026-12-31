# Sightfall versions

The commit after a version is the one it was built from. `git checkout 9f0318d`
brings back the source of 3.8, `git checkout main` the newest. The number is
also in the file details of Sightfall.exe (right click, Properties, Details).

## 3.18 (2026-12-31, commit PENDING)
- Next door to the bedroom stands a pale house with one window lit under the gable, below a sky with a little green in it. It shows through the window, also while you play.

## 3.17.2 (2026-12-31, commit 0dbde2c)
- On the page, a key that belongs to the other hand or that the level leaves out is answered too. It is still no mistake.

## 3.17.1 (2026-12-31, commit 749d631)
- Fingers keep the hand still where an octave and the third inside it take turns, instead of moving the thumb each time.
- The panel of a song fits into a window of 1280 by 720, also for songs of your own that have a lot to say.

## 3.17 (2026-12-31, commit fed76ad)
- Play from the sheet music: the page fills the screen, and every key is answered on it. Right notes turn green, a wrong key is drawn where it would stand and said in words, and every bar shows how it went. It waits for you, or counts you in and keeps the beat.
- Begin at any bar, or draw over a few to play only those. After the last note a button offers the bars that went worst.
- **Hide bars I know** covers a bar after two times in a row without a mistake, to play it by heart. It comes back after a mistake.
- The buttons for a song of your own are smaller, to make room.

## 3.16 (2026-12-31, commit 5137397)
- Finger numbers on the keys, in every song and in both modes: 1 is the thumb, 5 the little finger. The keys show where the whole hand lies, the finger that comes next stands out, and a number moves to another key when the hand has to move.
- The game works the fingers out for each hand from the notes of the whole song. A MusicXML file that brings its own finger numbers keeps them in Virtuoso Hard. In Arcade the numbers are for the right hand.
- Scales have the numbers on the keys too, also in the patterns and in the scales that had none.
- **Show fingers on the keys** in Settings turns them off.

## 3.15.1 (2026-12-31, commit 865e93d)
- The menu shows your best again for songs that begin later because of their recording. It said "No score yet" there, although the score table had one.
- A best made on other notes, from before a sheet was read again or a level changed, is shown as "Best with other notes". It is kept when a new run counts as the first one, and playing with and without the recording has a best each.
- The number of notes in the menu is that of the part that will be played.

## 3.15 (2026-12-31, commit d873ca9)
- Arcade has four levels. Easy is as it was. Medium has almost every note of the song, but only one key at a time. Hard adds a second key on the beats. Expert has every note, which is what Hard was.
- Your best results on Arcade Hard are under Expert now, because the notes are the same. Rank, money and places stay as they are. Medium has other notes than before, so a first run there counts as a new one.
- A performance on Expert pays what Hard paid.

## 3.14.1 (2026-12-31, commit b8ffca1)
- Movement is even. The game drew 60 frames a second, but some came 45 ms apart instead of 17. It now keeps to the rate of the screen it is on.
- The hairline, the brows and the lashes fade softly into the skin.
- Long hair no longer has a torn dent at the neck, which came with 3.13, and the ponytail is smooth.
- The woman's t-shirts and shirts reach down over her waist. A dark gap showed between them and shorts or jeans.
- Files saved into the `Songs` folder are also picked up while the game asks who plays.

## 3.14 (2026-12-31, commit da9f7c4)
- Adding a song takes one step. **Add songs** takes sheets and recordings together, and so does dropping files or a folder on the window. The game finds out which recording belongs to which sheet, by the name of the file or, if that says nothing, by listening. Then it lines the two up beside the menu, and says when the song is ready.
- Sheets and recordings saved into the `Songs` folder are picked up within seconds, also while the game is open, in any order. Until now it took only sheets, and only at the start. A folder of your own in there, with a sheet and a recording under any names, becomes a song too.
- A recording is never put in place of another one by itself. It used to go to the song that happened to be selected.
- The same sheet is not added twice.
- **Add a recording** no longer leads to another screen. **Line up recording** is there if you want to listen closely or tap along.

## 3.13.1 (2026-12-31, commit e37d176)
- The man's arms have a normal size. They were thick, and the sleeves of the suit stood off them like balloons. All sleeves of both performers lie closer now.

## 3.13 (2026-12-31, commit 513eb16)
- The performers look smoother. Skin, hair, clothes and shoes are made of finer shapes, with softer light on them. Seams no longer wobble, and collars and cuffs lie flat.
- Hats fit. The cap and the beanie are shaped to the head, every hat presses the hair under it flat, no hair comes through, and each throws its own shadow on the face. A ponytail comes out below the rim of any hat.
- Long hair falls down the back instead of standing off it, and the dark patch on the forehead is gone.
- The hands glide from key to key, and the fingers give a little when they press.
- The lamps and the fire draw a thin bright line along the performer. The fire keeps its color where it used to burn out to white. In High, what is far behind the performer in the shop is out of focus.

## 3.12 (2026-12-30, commit bd0967a)
- The chords have names now. Under the staff stands every chord from the beat where it begins to where it ends, with its notes, and a small keyboard lights up the keys of the one that is on. The names come down beside the lane as well, so you see each change before it is due. The game finds the chords in the notes of the sheet, in all modes and in bars you practice. Name the chords in Settings turns it off, and with Hide the letters on only the names are left.
- The number of viewers follows the notes you play and nothing else. It used to run on toward a new number for seconds after the last note, so that it swung up or down while there was nothing to play, most of all in slow songs. One missed note also counts for less.

## 3.11.1 (2026-12-26, commit 52d6c14)
- The game is sure of a recording in more of the right cases and in none of the wrong ones we tried. It also checks now whether the very notes of the sheet are struck. A song that repeats two chords all the time used to be turned down although every bar was in its place, and a recording of another song was sometimes taken. Songs that it could not find are tried again beside the menu; those it did find stay as they are.
- A recording that has next to nothing of the sheet in it no longer fills the log with errors.

## 3.11 (2026-12-26, commit 37f01c2)
- Lining a recording up by listening keeps a tempo now. With a band, or where the harmony stays the same for bars, the game used to let the beat jump around, so that the sheet raced or stood still at times. It also listens for the bass notes of the left hand, which tell a beat from what comes between two beats. Taps you made by hand show it the way, and are kept.
- Every song that has a recording is lined up beside the menu, without opening it. Those that 3.10 lined up are done again, at the first start.
- When the recording leaves out the beginning of the sheet, the song starts at the bar where the recording comes in. The bars before it can still be practiced.
- It names the bars it is not sure of, also when only the sound is too thick to tell.
- A recording whose first note comes right away plays in the menu as well.
- A file that lies straight in the Songs folder is added once. If its name was too long for a folder, it was added again at every start. When you remove a song, the file it was made from goes to the recycle bin with it.
- The PDF reader no longer takes a beam next to a bar number for a rest of several bars, which put empty bars into a sheet. Songs you added before are read again beside the menu.
- Leaving the menu while a PDF was being read made the game stand still and write the same line into its log a hundred thousand times. It goes on reading now, whatever screen is open.
- The cap has no blue patches on its bill any more, and a ponytail comes out at the back of it. It used to float behind.

## 3.10 (2026-12-26, commit 479022e)
- Practice bars: choose some bars on the sheet and play them over and over, slower or with "Wait for me", with a count before each time and a list of how it went. The report offers the bars that went worst.
- Middle C is a green key, in both modes and always on the screen.
- The game lines a recording up by itself: it listens to it and finds the bars of the sheet in it. It says when the recording is in another key, ends early, or does not seem to agree with the sheet somewhere.
- Tapping along is still there. It counts to 3 before the recording starts, shows the sheet, and understands taps on every beat as well as on every bar. Either way you hear the piano and the recording together, move the piano, and tap again only where they drift apart.
- PDFs whose notes are drawn with lines and curves can be added, not only those made of pictures.
- The PDF reader no longer loses a barline that ties cross, which took a bar away and shifted everything after it. It also reads thin half notes, repeats and endings better, and takes a third of the time. Songs you added before are read again beside the menu, one after the other, at the first start.
- When a file can't be added, the reason stays on the screen. It used to vanish at once.
- Sheet music put straight into the Songs folder is added at the next start.

## 3.9.1 (2026-12-26, commit 08318e8)
- The menu music stays quiet when the game opens behind another window, until you click it or it is uncovered. Windows had told the game it was in front.

## 3.9 (2026-12-26, commit 5c974a9)
- The fireworks of the bowl grow with the crowd as well as with the playing. The big finish needs a full hillside.
- Developer mode calls the crowds First night, Half full and Sold out, and they are exactly that many.
- At the end of a stream every emoji has its own sound: bells for hearts, wood for thumbs, hands for clapping hands, a fist on the table for mad faces. The friendly ones are in the key of the song.
- Everybody who talks, claps, cheers, boos or coughs is a real recording now. The concert hall has its own voices and applause, and its silence has two coughs and one chair.
- Boos and cheers in the bar and the club can no longer be mixed up.
- The piano has five strengths of touch in place of one, in stereo, with longer notes. Strings ring on for a moment after a key goes up, and every place answers with its own room.
- When the game plays, the melody sings over the left hand, broken chords ring together as with a pedal, and notes start on time instead of with the next picture.
- The fireworks are recordings of real ones: rockets, bangs, crackle, golden rain, and the echo of the hillside.

## 3.8 (2026-12-24, commit 9f0318d)
- The selected song plays in the menus, and the pianist on the stage plays along. Settings has a volume for it.

## 3.7 (2026-12-24, commit ee5b490)
- Outside the bedroom every performance is live: full speed, no "Wait for me".
- Several players on one computer, each with their own performer, money, progress and an optional PIN.
- Developer mode to look at every place and every reaction without changing the save.

## 3.6 (2026-12-24, commit d1f23f6)
- Hearts, thumbs and crying faces from the stream, as many as there are viewers.
- Crowds listen, cheer, boo, cough or leave it to the crickets. Fireworks after a good show in the bowl.
- White keys are always called C D E F G A B, also in scales with many sharps.

## 3.5 (2026-12-23, commit 3e0a649)
- Five places to play in, from the bedroom to The Halfmoon Bowl, with an audience that grows.
- Pay goes by the place and by how well it went. Prices climb toward the luxury items.
- Clothes no longer let the skin through.

## 3.4.1 (2026-12-23, commit ca9a7d1)
- A shop with clothes, and instruments from a small keyboard to a grand piano with a candelabra.
- 3.4.0 crashed on closing and is not kept as a version.

## 3.3 (2026-12-23, commit 8202950)
- Best scores for every song and mode, and a rank from all points together.

## 3.2 (2026-12-23, commit 232bb19)
- A new stage made in Blender, and a plain practice view.

## 3.1 (2026-12-23, commit c0cfc9e)
- Two modes: Arcade in one octave with a color per letter, Virtuoso with the real piece.

## 3.0 (2026-12-23, commit f9bc3a4)
- The whole game in 3D, with fire and a performer.

## 2.2 (2026-12-22, commit d368c0b)
- The first version in this repository: falling notes from sheet music, starter songs, scale training.
