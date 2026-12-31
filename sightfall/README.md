# Sightfall

Learn piano pieces from sheet music. Notes slide down the lane as glass pills with their letter on them, and a MIDI piano plays them.
Built with Godot 4.8 (GDScript, no plugins).

**[Play the demo in your browser](https://hepmatt.github.io/sightfall/play/)**, or [watch the trailer](https://hepmatt.github.io/sightfall/).

![Canon in D in Arcade, with the lane, the fire, the running score and a player in a Hawaiian shirt at a white baby grand in front of a full hillside](docs/arcade.jpg)

## Play it on Windows

Download `sightfall-windows.zip` from the [latest release](https://github.com/hepmatt/hepmatt.github.io/releases/latest). This folder holds the source: open it in Godot 4.8 and export with the "Windows" preset to build it yourself.

1. Unzip the whole folder and run `Sightfall.exe`. Nothing else needs installing.
2. Plug the piano into the laptop by USB and switch it on. The menu says when it is found.
3. Close other music programs first. Windows usually lets only one program use a MIDI device.

**Updating:** replace only `Sightfall.exe` in the folder you already have, and keep the `Songs` folder. Nothing else changes.

Without a piano, the letter keys A to L play the white keys, for a quick look.

Songs you add go in the `Songs` folder beside `Sightfall.exe`. Copy the whole Sightfall folder to move your songs to another computer. Settings and all players with their scores, money, places and clothes stay with the Windows user, so a new version finds them again. To take the players to another computer, copy the folder `players` from `%APPDATA%\Sightfall`.

## Who's playing?

Several people can play on one computer, each with their own performer, clothes, instruments, money, scores, rank, places and learned scales. The game also remembers for each of them how they like to play: mode, level, hand, speed, and whether the letters are hidden. The songs, the size of the keyboard, the volumes and the graphics are the same for everybody.

The first start asks for your name. **Playing as**, at the top right of the first screen, leads to the players: choose one, add one, rename or remove one. With more than one player the game asks at every start who is playing, and the last one is already selected.

- **From before there were players:** everything you had belongs to the first player. The old files stay where they were, as `scores.json` and `settings_before_players.json`.
- **A PIN** of four digits keeps others from playing on your money. It is a lock on a diary, not on a bank: somebody who opens the files on the computer can get around it. That is also the way out when you forget yours. Close the game, open your file in `%APPDATA%\Sightfall\players` with Notepad, and change `"pin":{...}` to `"pin":{}`.
- **Remove** puts the player into the recycle bin. Put the file back into the same folder and the player is there again.

There are no accounts on the internet, and nothing leaves the computer.

## Two ways to play

**Arcade** fits any song into one octave, so anyone can start right away. Every note keeps its letter and moves to the octave from middle C, and a key counts in any octave: any C on your piano plays C. Every letter has its own color, on the notes, the lane and the keys. A sharp or flat is black glass with the color of its letter around it.

- **Easy**: the tune, one note at a time.
- **Medium**: almost every note of the song, still one key at a time. Notes that come faster than five a second are thinned out.
- **Hard**: the same notes, with a second key on the beats. If the sheet has next to nothing but single notes, the second key is the root of the chord, where a chord begins.
- **Expert**: every note of the song. Where two notes land on one key, you play one and the game plays the other.

**Virtuoso** is for learning the real piece, on the keys it is written for. The right hand is blue and the left hand is orange, and you can practice each on its own.

- **Easy**: the root notes in the left hand, plain chords in the right.
- **Medium**: the root notes, with an easy version of the melody.
- **Hard**: everything on the sheet.

**Middle C** is the green key at the bottom of the screen, in both modes. Find it on your own piano, near the middle under the maker's name, and you know where you are.

**Show all my keys in Virtuoso** in Settings lays out your whole keyboard instead of the octaves the song uses.

## Music in the menus

The highlighted song plays in the menus, and the performer plays it along. It starts half a second after you stop on a song, and again after a short pause when it is over. A song of yours with a lined-up recording is heard as that. Play on your piano and the music holds its breath for you. **Volume of the music in the menus** is in Settings, and all the way down turns it off.

## Your piano's own sound

In Arcade your own keys are muted, so you only hear the song. When you hit a note, it sounds as it does in the song. The game reminds you to turn the piano's own volume down. **Mute my own playing** in Settings changes this to always or never.

## Add your own song

1. Get the sheet as a file. MusicXML or MIDI is read exactly. A PDF works if it is clean, printed notation. If you have a recording of the song as an MP3, take that along.
2. Save both into the `Songs` folder (the button **Songs folder** opens it), or choose **Add songs** and pick them, or drop them on the window. The order doesn't matter, and several songs or a whole folder at once are fine. While the list of songs is open, or the question who plays, the game sees new files within seconds.
3. The song appears under **My songs**. A PDF takes a few seconds per page. What the game is doing, and why a file can't be used, stands above the buttons. If the game names bars whose rhythm may be wrong, compare those with the sheet.
4. If the hands are the wrong way round, choose **Swap hands**.

**What a PDF needs.** The PDF reader was made with piano notation printed from Ultimate Guitar. It also reads sheets that are drawn with lines and curves, as most notation programs and websites make them. In our own tests, with 14 songs in two styles of print, it got at least 9 in 10 notes of every song. Other styles may do worse. It can't read photos or scans of paper, pictures taken with a phone, handwriting or guitar tab. It adds up the rhythm of every bar and lists the bars that do not fit, but it can't notice a wrong pitch in a bar that adds up. So if you can get the same song as MusicXML or MIDI, use that.

| File | What happens |
| --- | --- |
| MusicXML (.musicxml, .xml, .mxl) | Read exactly. The best choice when you can get it. |
| MIDI (.mid) | Read exactly, hands split by track or by pitch. |
| PDF with clean, printed piano notation | The notes are read from the page, with the limits above. |
| Chords over lyrics (.txt, or a PDF with real text) | Chords only, with no written rhythm. |

Files in the `Songs` folder stay where they are, and the game works with copies. It also takes a folder of your own in there that holds a sheet, and perhaps a recording, under any names.

## Practice a few bars

**Practice bars**, beside **Play**, shows the whole sheet. Click the first bar and then the last one, choose a hand and a speed, and turn on **Wait for me** if you like. The bars then come around again and again, with a count in clicks before each time, and a list at the side says how every time went. **Esc** leads back to choose other bars.

After a song, the report offers the bars that went worst. Practice earns no money and no points, and it keeps its own speed wherever you play. A lined-up recording plays along while **Wait for me** is off.

## Play from the sheet music

**Play from the sheet music**, under **Play**, is for learning a song until you can play it without the game. There are no falling notes. The page fills the screen, and every key you press gets its answer on it:

- **Green** is right. **Orange** is right after a wrong key.
- **A red note with its letter** is what you pressed, written where it would stand. The line under the page says it in words: "You played F. The sheet says F♯." or "C is the right letter. Play it an octave higher."
- A key that belongs to the other hand, or that an easier level leaves out, is no mistake. The line under the page says so.
- **At the end of each bar** stands a check mark, or the number of mistakes in it.
- After two wrong keys at one place, the keyboard at the bottom shows what to press. **Show me the keys** shows it all the time.

Beside the notes that come next stand the numbers of the fingers that take them, unless **Show fingers on the keys** in Settings is off. They are on the page and not on the keyboard, because there they would give the keys away.

**At my own pace** waits for you at every note. **In time** counts you in, clicks on every beat and goes on without you. It also says when you are early or late, and what you missed.

Click a bar to begin there, or draw over some bars to play only those. After the last note, a press of any key goes back to the start, so your hands stay on the piano, and a button offers the bars that went worst. **Space** starts again at any time. When you play one hand, or an easier level, the computer plays the rest of the song along with you. How loud that and the clicks are is **Volume of the song** in Settings.

**Hide bars I know** is for playing by heart. A bar that you played twice in a row without a mistake is covered the next time, and only the name of its chord is left. It shows itself again after a mistake. The game remembers this for every player and song, and for each level and hand by itself. Bars don't count while the keys are shown.

This is practice, so it earns no money and no points.

## The sheet music

The staff across the top shows what you are playing, in step with the falling notes: the orange line is now. Notes take their color when you hit them. The game writes this staff itself from the notes, so it shows the version you picked, and small details such as slurs and fingering from the original sheet are not on it. It can be switched off in Settings.

## The chords

Under the staff stands the name of every chord, from the beat where it begins to the beat where it ends, with its notes. The small keyboard on the left lights up the keys of the chord that is on now. The same names come down beside the lane, with the notes they begin with, so you see a change coming.

The game finds the chords in the notes of the sheet, or takes the symbols that are printed there. In Arcade and in Virtuoso Hard they are those of the whole song, with sevenths and with the bass where it is another note: D♭/A♭ is a D♭ chord over an A♭. In Virtuoso Easy and Medium they are the plain chords you play, so Easy is the place to learn them. A name in brackets is a guess, because the sheet has only one bass note there. (Gm) is the chord that the key of the song has on G.

**Name the chords** in Settings turns them off. With **Hide the letters** on, only the names are left, and you find the keys yourself.

## Which finger

The numbers on the keys are fingers: 1 is the thumb, 5 the little finger. They show where your whole hand lies now. The finger that comes next stands out, in gold in Arcade and in the color of the hand in Virtuoso. When a number moves to another key, that finger moves, for example the thumb on its way under the hand.

The game works them out from the notes of the whole song, for each hand, so that the hand moves little, the thumb stays off the black keys where it can, and no finger has to jump. Scales, chords and simple tunes come out as in the books. For other places it is a good way, not the only one: hands differ, and a teacher's advice counts more. A MusicXML file with finger numbers of its own keeps them in Virtuoso Hard. In Arcade the numbers are for the right hand.

The piano can't tell which finger you use, so nothing is graded. **Show fingers on the keys** in Settings turns the numbers off.

## Train scales

Choose **Train scales**, a root, a kind of scale and a hand. Three runs in a row without a mistake, at the same speed, and the scale counts as learned. That opens the patterns: thirds, groups of four and broken chords. Major and minor scales show the common fingering, on the keys and on the notes.

The white keys always read C D E F G A B. Some scales call a white key by another name, because every letter has to come up once: in G♯ harmonic minor the G key is written F×, an F raised twice. Then the falling note says both, G (F×), and the staff shows it as a printed sheet would.

## The fire

Good playing builds the fire along the lane. A rough patch smothers it, and glass shards tumble off the beat at the sides. It follows the last several notes, so one slip barely shows. It can be switched off in Settings.

## The meter and the report

The meter at the side shows how many of the notes so far you hit, in percent, your streak, and how far it is to the next multiplier.

After the last note comes a report: accuracy, best streak, how each part of the song went, whether you play early or late, which notes you missed most and what you pressed instead, and what to practice next.

Accuracy covers more than hitting the notes: a perfect hit counts in full, a good one 85% and an OK one 60%, and every extra key counts like one more missed note. Below the hits the report says where the missing percent went. Keys pressed before the first note or after the last one are not counted.

A TV often shows the picture a little late, which makes every hit seem late. When your hits are late, or early, by a steady amount, the report offers to correct it. **Timing correction** in Settings holds the same number.

A missed note sounds soft and slightly out of tune. Several misses in a row get quieter each time.

## Best scores and your rank

The game keeps your best points and best accuracy for every song, mode, level and speed, and for each choice of hand in Virtuoso. A slowed-down run never replaces a full-speed best. If the notes of a level change, because a sheet is read again or a recording begins later, the old best stays and is shown as "Best with other notes". The song panel shows the best for what you have chosen, the report says when you beat it, and **Scores** lists them all. Choose a cell there to go to that song, set up the same way.

Every finished song also adds to a total that never goes down, and the total decides your rank: Beginner, Student, Performer, Soloist and Maestro, each in three steps.

- A first try or a new best adds all its points. Any other run adds a quarter.
- Virtuoso counts double.
- A lower speed counts for less: 70% speed adds 70% of the points.

"Watch it first", "Wait for me" and scales are not counted.

## Test yourself

Turn on **Hide the letters** in Settings to play without the note names.

## Two views

**Concert view** is the full stage: the place you play in, its listeners, the performer and the fire. **Practice view** strips all of that away and leaves the lane, the notes, the keys and the sheet music, seen from higher up so that they fill the screen. It is the calmest to learn with and the lightest on the computer.

![The Minuet in G in the practice view: only the lane, the notes, the keys and the sheet music](docs/practice.jpg)

Press **V** to switch at any time, also in the middle of a song. The same buttons are on the first screen, in Settings and in the pause menu.

## Where you play

![The Halfmoon Bowl at night: a hillside full of people and small lights, the moon above, and the performer on a stage under glowing arches](docs/places.jpg)

You start in your bedroom, in front of a webcam. Five places lie ahead, each with a crowd and a pay of its own:

| Place | Pays | The way out |
| --- | --- | --- |
| **Your bedroom** | $10 to $100 | 1,000 viewers at once |
| **The Sticky Key**, a bar | $50 to $300 | 40 people who listen |
| **The Low Ceiling**, a small venue | $200 to $1,500 | 200 tickets, sold out |
| **Marigold Hall**, a concert hall | $1,000 to $8,000 | 650 seats, sold out |
| **The Halfmoon Bowl**, under the open sky | $8,000 to $60,000 | nowhere further up |

- **How many are there** stands under the meter, and beside a red LIVE sign while you stream. A stream starts with three viewers, and more come in while you play well. They judge by the notes you play, so nobody comes or goes while the song has nothing for you to play. Playing well also makes you known, so the next stream finds more people. The room fills up with them, row by row.
- **Pay** goes by how well you play. A poor show still pays the least of the range. A very short piece, a low speed and a song you played there just before pay less. Virtuoso pays a little more than Arcade.
- **Moving on:** the report tells you when the next place wants you. **Playing at**, on the first screen, is where you choose among the places that are open. You can always go back.
- **Live is live.** Everywhere but in your bedroom a song plays at full speed, and nobody waits for you. In the bedroom you can slow it down or turn on **Wait for me** as before. **Practice at home**, on the song panel, takes you there, and your speed is still set the way you left it. Scales and **Practice bars** are practice, so they keep their own speed wherever you are.
- **The listeners** work the other way around from most games: when you play well they go quiet and sit still, and when it goes wrong they start to talk. **Volume of the audience** is in Settings.

After the last note nobody moves for a moment. Then they say what they think, going by the accuracy in the report:

| | 80% or more | 50% to 79% | Less than 50% |
| --- | --- | --- | --- |
| **Your bedroom** | claps, smiles, hearts and thumbs up | claps | mad faces and thumbs down |
| **The Sticky Key**, **The Low Ceiling** | cheers and applause | a short applause | boos |
| **Marigold Hall** | long applause | a short applause | silence, a cough, a chair |
| **The Halfmoon Bowl** | cheers, applause and fireworks | a short applause | crickets |

The viewers of your stream also react while you play: hearts and thumbs up rise from the laptop, or tears and thumbs down after two misses in a row. How many depends on who is watching. Six viewers send one now and then, and six last words at the end, one each. Thousands never stop.

![Ode to Joy in the bedroom: hearts and thumbs up rise from the laptop at the side, under a sign that says LIVE, 2,676 watching](docs/stream.jpg)

The tickets pay for the fireworks. A great first night in front of 4,000 people gets a few small shells, half a hillside a real show. The big finish takes a sold-out bowl and a performance close to perfect. **Enter** skips them.

![Fireworks over the packed hillside of the Halfmoon Bowl, with the performer in white and gold at the grand piano](docs/fireworks.jpg)

"Watch it first", "Wait for me" and scales have no audience and pay nothing. In the practice view you see and hear nothing of them until the last note, and it pays the same. The stream still reacts, and the bowl still has its fireworks.

## Developer mode

For seeing every place and every reaction without earning it first. **Ctrl+Shift+D** switches it on and off, and it is always off when the game starts. **F1** opens and closes its menu.

- Every place is open, as on the first night, half full or sold out. The fireworks of the bowl go by that as well.
- **Watch a clip** plays a piece of a song by itself, with sound, in the place you chose. Two clips are from the middle of a song: they listen in, or they lose interest. Four are endings: perfect, good, average and poor. **Esc** ends a clip.
- You can also close the menu and play there yourself.

It works on a copy. Money, scores, rank, fame, clothes and learned scales are as they were when you turn it off, and nothing of what happened is written down.

## Your performer and the shop

![The shop, with the white and gold Virtuoso outfit tried on at the grand piano with the candelabra](docs/shop.jpg)

**Performer and shop**, under the view buttons on the first screen, is where you choose who plays on the stage, what they wear and what they play on. Choose a woman or a man, then skin and hair. That is free, and so are a plain t-shirt, an A-shirt, jeans, shorts and sneakers. Everything else costs **performance money**, which you earn by playing.

- **Earning:** you are paid for every performance, by the place you play in, see above. The first one buys a plain striped t-shirt. Money and purchases from before there were places stay as they are.
- **Prices** climb steeply, from $15 for that t-shirt to $950 for a suit jacket, $180,000 for the best piano and $120,000 for the tailcoat of the last outfit.
- **Clothes:** hats, tops, bottoms and shoes that you can mix, from striped t-shirts and flip flops to Hawaiian shirts, dress shirts and suits. Most of them come in twelve colors, and buying one gives you all of its colors.
- **Instruments:** everybody starts on the Plastio, a small keyboard with 61 keys. After it come the Yomomma, the Chickenwing, the Fusilli, the Steinerbach and the Balding, a concert grand with a candelabra whose flames grow with the fire. Each one adds a hair of warmth and room to the sound. The tone and the tuning are the same on all of them, and your own keyboard plays the same.
- **Finishes:** black, white, walnut, mahogany, red or midnight blue, for the three grand pianos.
- **The Virtuoso outfit:** white and gold, with tails and a top hat, covered in sequins and stones that light up as the fire grows. It takes a lot of money and the rank of Maestro.

Anything can be tried on before you buy. The performer plays the selected song meanwhile. Drag the picture to turn it, and press **Full fire** to see how it looks when you play your best.

Spending never lowers your rank. The money has nothing to do with real money. None of this changes how the game plays, and it costs a small laptop next to nothing. The practice view shows no performer.

## Detail

These levels in Settings are for the concert view:

- **Low** is made for the built-in graphics of a small laptop. It lowers the sharpness of the 3D picture by itself if the chip can't keep up.
- **Medium** adds glow, smoother edges, more flames and flying embers.
- **High** adds live reflections on the lane, haze in the stage light, and the most flames and embers, and restarts the game to switch to a different renderer. It needs a real graphics card.

The game picks Low or Medium the first time. Notes are timed the same way at every level. If even Low runs slowly, the game points to the practice view.

The light and shadows in every place were worked out in Blender beforehand and are stored in pictures, the floor once for the camera at the keys and once for the first screen. So a place looks nearly the same at every level, and costs a weak chip very little. How the fire lights each spot is stored too, so it glows as the fire grows. The listeners are pictures as well, of eight people in a few poses each, and only the place you play in is in memory.

## Play with the real recording

The game can play your own audio file along with the notes. It works for songs you added yourself.

1. Get the song as an MP3, OGG or WAV file that you own. **M4A files, which is what Apple sells, do not work.** Turn one into an MP3 first, for example in iTunes for Windows with File, Convert, Create MP3 Version. Songs from a streaming subscription, such as Apple Music or Spotify, are locked and can't be used.
2. Add it like a sheet, see [Add your own song](#add-your-own-song): together with the sheet, before it or later. The game goes by the name of the file, so `Artist - Title (Official Video).mp3` finds the song called Title. If the name says nothing, it listens which song it is. You can also select a song and choose **Add a recording**.
3. The game then looks for the bars of the sheet in the recording, beside the menu. That takes a few seconds, or up to a minute on a slow computer, and it says when the song is ready.
4. To hear how well it fits, choose **Line up recording**. The piano and the recording play together, so you can hear whether they agree.
   If they don't, move the piano by a little or by a beat. If only one part is off, drag the line there and tap Space or any piano key along with the recording: the bars around it move to your taps. The game also tells you when the recording is in another key than the sheet, when it ends early, and where the two may not agree. When the recording leaves out the beginning of the sheet, the song starts at the bar where it comes in, and you can still practice the bars before it.
   When it can't find the song, or if you like it better, choose **Tap along**. After a count of 3 the recording starts, and you tap along with it, once a bar or on every beat. Your first tap is the first note of bar 1, so wait through an intro that the sheet doesn't have. After eight taps or more, choose **Listen how it fits**.
   Then choose **Save**.
5. On the first screen, make sure that **Play my recording along with the notes** is on and that **Wait for me** is off. A recording can't stop and wait, so it stays silent while **Wait for me** is on.

The notes then follow the recording, also when it is slowed down. If it feels off, choose **Line up recording** again. It keeps what you have, so you only correct what is wrong.

**How well the game hears it.** We tried it on six recordings of piano concerts whose timing is known, on made-up band versions with guitar, bass, drums and a voice, from clean to very thick, and on five real songs with their sheets. Half of the beats were off by 10 to 35 thousandths of a second or less, and the tempo stays even also where the harmony doesn't change for bars. With free playing, single beats can be off by much more, for example at a long held note. A version that leaves out or repeats a part in the middle of the sheet goes wrong there, and a recording of another arrangement may not be found at all.

## Code map
What changed in which version, and how to go back to one: [CHANGELOG.md](CHANGELOG.md).

| File | Job |
| --- | --- |
| `scripts/app.gd` | Settings, MIDI input, song library, theme |
| `scripts/intake.gd`, `name_match.gd` | New songs: files that come in, reading them, and finding out which recording belongs to which sheet |
| `scripts/menu.gd`, `settings.gd`, `line_up.gd` | Screens |
| `scripts/bars.gd`, `sheet_page.gd`, `section.gd`, `turn_list.gd` | Practicing some bars: the screen to choose them, the sheet on it, the bars cut out and repeated, and how every time went |
| `scripts/read.gd`, `reading.gd`, `read_page.gd`, `key_strip.gd` | Playing from the sheet music: the screen, the rules and what is known by heart, the page with its marks, and the keys under it |
| `scripts/start.gd`, `roster.gd`, `players.gd` | Who plays: the first moment, everybody's file, and the screen to choose |
| `scripts/dev_mode.gd` | Developer mode: the menu, the clips, and the copy it works on |
| `scripts/game.gd` | The playing screen: clock, sound, what is written on top |
| `scripts/stage.gd` | The place you play in: lights, camera, views and levels of detail. Stays loaded between screens |
| `scripts/career.gd`, `venues.gd`, `venue_bar.gd` | The places: what they pay, who comes and when the next one opens; the screen to choose; the lines on the report |
| `scripts/audience.gd`, `crowd.gd`, `beams.gd` | How many listen, how closely and what they think in the end; the listeners you see and hear; the light in the haze |
| `scripts/reactions.gd`, `fireworks.gd` | What the viewers of the stream send, and the end of a great show at the bowl |
| `scripts/lane.gd`, `shapes.gd` | Lane, keys, pills, letters, sparks, and the meshes for them |
| `scripts/fire.gd` | Flames along the lane, shards |
| `scripts/pianist.gd` | Puts the hands of the performer on the notes |
| `scripts/goods.gd`, `purse.gd` | What the shop has and costs, and the money |
| `scripts/performer.gd` | The screen to choose, try on and buy |
| `scripts/wardrobe.gd`, `instrument.gd`, `glints.gd` | Dress the performer, build the instrument, and the stars on the stones |
| `scripts/meter.gd`, `report.gd`, `report_view.gd` | Running score, and the report at the end |
| `scripts/scores.gd`, `rank_bar.gd`, `score_board.gd` | Best scores and the rank: the rules, the bar, the table |
| `scripts/judge.gd` | Which key press counts for which note |
| `scripts/arranger.gd` | Chords, hands, and what each mode and level asks for |
| `scripts/harmony.gd` | Finds the chords in the notes and names them |
| `scripts/chord_band.gd`, `chord_tags.gd` | The chords under the staff and beside the lane |
| `scripts/pdf_text.gd` | Text and pictures out of a PDF |
| `scripts/sheet_reader.gd` | Notes out of pictures of sheet music |
| `scripts/music_xml.gd`, `midi_file.gd`, `chord_sheet.gd` | The other formats |
| `scripts/engraver.gd`, `score_strip.gd` | The staff: what to write, and drawing it |
| `scripts/recording.gd` | Lines the recording up with the bars |
| `scripts/matcher.gd` | Finds the bars in a recording by listening: harmony first, then where the notes and the bass begin, at a tempo that keeps |
| `scripts/synth.gd`, `music.gd` | Piano sound, and the selected song in the menus |
| `scripts/theory.gd` | Names of notes and keys |
| `scripts/fingering.gd` | Which finger plays which key, after the model of Parncutt, Sloboda, Clarke, Raekallio and Desain (1997) |
| `scripts/scales.gd`, `training.gd` | Scale exercises and what counts as learned |
| `scripts/mood.gd` | How well it is going, for the fire |
| `scripts/view_tabs.gd` | The buttons that choose the view |
| `shaders/`, `art/` | Glass, lacquer, coals and flame; the fire loops, and the places, players and listeners from Blender with their light |
| `tests/` | `godot --headless --path . res://tests/tests.tscn` |

Open the folder in Godot 4.8 to change the game. Export with the "Windows" preset.

## The demo on the website

`play/` holds a small version of this game that runs in a browser: the bedroom, one performer and the starter songs. It is made from the same files, so to bring it up to date, build it again and commit `play/`:

`bash browser/build.sh GODOT`

GODOT is the Godot 4.8 program, with its web export templates installed. The script leaves out what the demo doesn't show and makes the pictures smaller. In the scripts, everything that is different there hangs on `App.in_browser`: a piano connects at a click, because browsers ask for permission, the keys on the screen can be touched, and the browser plays the sounds itself, without the echo of the room. On a phone (`App.on_phone`) the keys fill the width of the screen, the sheet and the chord names start hidden, and a tap just beside the note that is due still counts. Every new build adds about 20 MB to the repository for good, so build it for versions worth showing, not for every change.

## Credits

- Piano: Salamander Grand Piano V3 by Alexander Holm, a Yamaha C5, CC BY 3.0 (https://creativecommons.org/licenses/by/3.0/), from github.com/sfzinstruments/SalamanderGrandPiano, tuned with the table of its retuned version by Markus Fiedler. Five of its sixteen strengths, every third key, shortened, resampled, and evened out in loudness and from left to right.
- Fonts: Besley and Libre Franklin (SIL Open Font License), accidentals from DejaVu Sans. See `fonts/LICENSES.txt`.
- Music symbols: Bravura by Steinberg (SIL Open Font License).
- The player at the piano is built from MakeHuman's base mesh, rig, skin, hair, clothes and shoes (CC0, http://www.makehumancommunity.org). The hats, the flip flops, the shorts, the tails and all prints were made for this game, and so were the places, the instruments, the fire and the faces and hearts of the viewers, most of it in Blender. The listeners are MakeHuman people in its clothes, with plain shirts. The names on the instruments are jokes and belong to no maker.
- The people you hear are real recordings, cut, mixed and given the room of each place for this game. All of them are in the public domain (CC0 1.0, https://creativecommons.org/publicdomain/zero/1.0/) and come from freesound.org, where the number after each name finds them: Pub ambience by domasmo, 376456; Crowd murmur in a comedy club by kyles, 455732; Indoor adult murmur by SpliceSound, 260122; Clapping by Clagnut, 149465; Polite clapping by dianadesim, 130330; Audience in Barcelona by Freesound, 25292, 25293 and 25295; Applause in De Doelen by Sandermotions, 277021; Clapping, slow to fast by issalcake, 115920; 25 people cheer by jessepash, 139972; Crowd cheer by FoolBoyMedia, 397434; Football crowd by D.jones, 528799; Whoops by jayfrosting, 333421; Whoops by soloan, 84525; Whoops by Legnalegna55, 539216; Crowd booing by HowardV, 264378; Booing crowd by NeoSpica, 504621; Small crowd, boo by Nox_Sound, 752707; Cough by qubodup, 169726; Woman, cough by bowlingballout, 87412; Chair creaking by unkleceeg, 276473; Slapping a table by carroll27, 151897; Table bang by GeorgiaReitano1970, 507939.
- The fireworks are real recordings from freesound.org too, cut, mixed with each other and given an echo. In the public domain (CC0 1.0): Firework Explosion by LukaCafuka, 750683; Sharp Explosion 4 by Rudmer_Rotteveel, 336011; Firework Single Rocket #2 by Kinoton, 455547; S18-15a Fireworks rocket launching by craigsmith, 675773; Firework Cluster by j1987, 140717; whistlingrocket_3 by j1987, 140725. Under CC BY (3.0, https://creativecommons.org/licenses/by/3.0/, or 4.0, https://creativecommons.org/licenses/by/4.0/, as their pages say): fireworks_2009_close by matucha, 115545; Fireworks#1 by bmlake, 251617; Single_Shot_Morter by hantorio, 341043; 20070915.2explosions by dobroide, 40968; firework_explosion_fizz by soundscalpel.com, 110391; closePopsizzle july408 by atomwrath, 56578; Firework Scream by TimoSchmied, 530972.
- Crickets, and the hearts, thumbs and smiles of the stream were calculated, nothing in them is recorded.
- The starter songs are traditional or in the public domain, in simple arrangements made for this game.
