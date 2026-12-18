# vimdaw controls

vimdaw is a keyboard-first piano-roll DAW: the whole editor is driven with
Vim-style commands. Everything below works with a hardware keyboard; the
on-screen extra-keys row mirrors the same commands for touch devices.

## Song view and tracks

The main view is a traditional track-first editor: a **track rail** sits to the
left of the piano roll. Each track tile shows its name, instrument, mute (`M`)
and solo (`S`) state, plus a miniature roll of its notes. Tap a tile to make
that track active and edit it in the large piano roll on the right. Tap
**+ TRACK** to add a voice; each track gets its own MIDI channel and instrument
so dense, polyphonic arrangements can play back together. Mute and solo affect
playback immediately.

## Modes

| Mode | Enter | Notes |
| --- | --- | --- |
| Normal | `Esc` | navigation and editing commands |
| Draw | `i` | `h j k l` paints a line of notes |
| Erase | `d` on an empty cell | `h j k l` erases along a line |
| Replace | `r` | move up/down to drag the pitch of the note under the cursor |
| Command | `:` | type a `:`-command, then `Enter` |

`Esc` always returns to Normal and clears the current selection.

## Moving the pointer

| Keys | Action |
| --- | --- |
| `h` / `l` | step left / right |
| `j` / `k` | step down / up (a semitone, or one scale step in scale-keys mode) |
| `v` / `m` | skip one bar left / right |
| `b` / `n` | skip one octave down / up |
| `Shift` + `h` / `l` | move by one beat |
| `Shift` + `j` / `k` | move by one octave |
| `w` / `B` | jump to next / previous note |
| `0` / `$` | bar start / bar end |
| `gg` / `G` | lowest / highest note |

A count prefix repeats the motion, e.g. `8l` moves eight steps right. The
partial command is shown in the status bar.

## The roll cursor

The cursor is drawn as a full **row and column crosshair**: two horizontal
lines bracket the current pitch row and two vertical lines bracket the current
column, with the intersection cell blinking. This makes the active beat and
pitch readable at a glance.

Every key on the piano gutter is labelled vertically with its note name
(`C4`, `C#4`, …); the tonic labels are emphasised.

## Key & scale

Tap the key chip in the toolbar (or run `:scale <root> [name]`) to change the
project key. The picker applies root and scale immediately. Turn on **SCALE
KEYS ONLY** there (or run `:scale keys on`) to replace the chromatic keyboard
with one row per scale step: out-of-key rows disappear, `j`/`k` move by scale
degree, and new notes land on the scale. `:scale keys off` restores every
semitone. `:scale on|off` controls the in-key row highlight instead. Tap the
**SCALE** button in the toolbar (or run `:scale keys on|off`) for Ableton-style
scale mode: chromatic rows are hidden, so one row is one scale step and
`j`/`k` move by degree.

Every melodic piano key shows three compact labels: the Western pitch name,
the Hindusthani **Sargam** syllable (`Sa Re Ga Ma Pa Dha Ni`, with `♭`/`♯`
for komal/tivra), and the scale degree (`1`…`7`, with `b`/`#` on chromatic
rows). Sargam and degree are relative to the project root, so changing the key
renames the same rows without moving them.

## CTRL grab / box select

`Ctrl` is a cycling toggle for picking up notes and moving them:

1. **On a note** (or with a selection active): tap `Ctrl` to grab it. Move with
   `h j k l` (`Shift` = beat / octave); the cursor rides along. Tap `Ctrl` again
   to release.

Tap `Ctrl` then `a` to select every note. The tap also starts a grab (or a box
on an empty cell), but `a` takes over and selects the whole track. Hold `Ctrl`
on the extra-keys row to arm a sticky CTRL for the next soft-key character:
`Ctrl` `a` selects every note, `Ctrl` `d` deletes the selection, `Ctrl` `z`
undoes, `Ctrl` `r` or `Ctrl` `y` redoes, `Ctrl` `0` opens the Lyrics tab,
`Ctrl` `E` opens the music21 Code tab, and `Ctrl` `1`–`9` switch the other
views. On a hardware keyboard the regular `Ctrl` chord works directly.
2. **On an empty cell**: tap `Ctrl` to start a rectangle **box select** anchored
   under the cursor — the status bar reads `box select`. Move with `h j k l` to
   grow the box; every note the box covers is highlighted live.
3. Tap `Ctrl` again to **grab** everything in the box, then move it with
   `h j k l`. Tap `Ctrl` once more to release.

You can also box-select by command with no cursor movement:
`:ctrl+1.1-E4,1.2-C4` (two `bar.beat-note` diagonals, comma-separated, no
spaces) selects and grabs that rectangle directly.

A grab is one undoable change. `Esc`, switching modes, and undo/redo all
release the grab.

## Editing

| Keys | Action |
| --- | --- |
| `i` | toggle Draw |
| `x` | cut selection (or the note under the cursor) |
| `r` | replace/drag pitch |
| `P` / `V` | paste after / before |
| `Ctrl+a` | select all notes on the active track |
| `Ctrl+d` | delete the selected notes |
| `Shift` + `0`…`9` | start a bar-length entry (e.g. `Shift+1`, `.5`, `Enter` = 1.5 bars) |
| `d` | delete selection/note · on an empty cell: toggle Erase |
| `y` | yank selection (or the note under the cursor) |
| `u` / `Ctrl+z` / `Ctrl+r` / `Ctrl+y` | undo / redo |
| `.` | repeat the last change |
| `q` | quantise to the beat |
| `+` / `-` | transpose selection up / down a semitone |
| `<` / `>` | transpose selection up / down an octave |
| `[` / `]` | shorten / lengthen note(s) (selection, grab, or cursor) |
| `i` on a selection | cycle note value: `1/32` `1/16` `1/8` `1/4` `1/2` `1` |

## Chords

With the cursor on a note (or a selection / CTRL box active) press `c` to arm
chord mode, then tap a quality key to stack the chord on every root:

| Key | Chord |
| --- | --- |
| `M` | Major |
| `m` | Minor |
| `a` | augmented |
| `d` | diminished |
| `s` | dominant 7 |
| `t` | maj7 |

`Esc` leaves chord mode; `Ctrl` `c` is left free for copy.

The added tones are selected, so `[` / `]` and `h j k l` (with CTRL) then act
on the whole chord. `:chord <type>` does the same from the command line for
any shape (including `maj7`, `m7`, `sus2`, `sus4`).

### Progressions with a strum pattern

Press `s` (or type `:strum`) to open a prefilled command, then enter a chord
progression and a strum pattern:

```
:strum i v iv d-uu-u
```

The progression accepts roman numerals (`i`, `V`, `IV7`, …) relative to the
project key set with `:scale`, lead-sheet chords (`Am7`, `F#dim`), named
progressions (`pop`, `canon`, `blues`, …), and `,` or `|` separators.
Lower-case numerals are minor, upper-case are major. Each chord lasts one bar.

Every pattern spans one full bar. Its characters are normalized across the
bar first (`barLen / pattern.length` per character), then attack positions are
snapped to the selected `grid`. The grid sets quantization only; it does not
change the pattern's duration or the number of attacks. Hyphens are silent
slices, so they do not create hits, but they still occupy part of the pattern.
For example, `d-d-d-d` attacks across the whole bar on `grid=4`, `8`, or `16`
(on a 16-step bar: `0, 4, 8, 12` for grid 4/8; grid 16 gives `0, 4, 9, 13`).

| Char | Hit |
| --- | --- |
| `d` / `D` | downstroke — full chord (uppercase = accent) |
| `u` / `U` | upstroke — top voices (2 by default) |
| `x` / `X` | muted hit — short and quiet |
| `-` `.` `_` | silent slot — no attack |

Hits are attacks, not fixed-length notes: each hit rings until the next hit, or
to the end of the bar for the last one, so `-` sustains the previous stroke. A
single `d` fills the bar as one block chord. `d-duu` is a five-character
pattern: down, silent slice, down, up, up; the final upstroke rings to the bar
end. Use `|` before a spaced pattern: `:strum i v iv | d - u u - u`. Patterns
are scaled to the bar, so a pattern can be longer than the grid's slot count.

Add flags anywhere in the command to tune the generated performance (put them
before `|` when the pattern itself is spaced):

| Flag | Meaning |
| --- | --- |
| `up=N` | number of top chord voices on an upstroke (default `2`) |
| `dvel=N` | downstroke velocity, `1`–`127` (default `100`) |
| `uvel=N` | upstroke velocity, `1`–`127` (default 65% of downstroke) |
| `mute=N` | muted-hit length in steps (default `1`) |
| `gate=X` | note-off factor; `1.0` rings to the next hit, lower is staccato |
| `grid=N` | quantization grid: `4` quarter, `8` eighth (default), `16` sixteenth, `triplet` eighth-note triplets; positions still span the whole bar |

For example:

```
:strum i v vi up=3 uvel=60 dvel=100 gate=.8 grid=8 | d - u - u d u
:strum i,v d-d-d-d grid=8
```

Positions are still stored on the project's step grid, so triplet patterns are
approximated to the nearest step.

## Code + music21

The **Code** tab (`Ctrl+E`, the `CODE` tab, or `:code`) renders the piano roll
as valid Python [music21](https://web.mit.edu/music21/) code. It exports the
active track by default; switch to `ALL` to include every project track.

Each track becomes a `stream.Part` with its General MIDI instrument, tempo,
time signature and project key. Notes are emitted as `add_note(part, offset,
pitch, quarterLength, velocity)` calls, where offsets and durations are in
quarter lengths derived from the project grid. `COPY` puts the generated
script on the clipboard:

```python
from music21 import instrument, key, meter, note, stream, tempo

score = stream.Score()

def add_note(part, offset, name, quarter_length, velocity=100):
    n = note.Note(name, quarterLength=quarter_length)
    n.volume.velocity = max(1, min(127, velocity))
    part.insert(offset, n)
    return n
```

The script is editable. Edits are parsed back onto the piano roll as you type:
`add_note(part, offset, pitch, quarterLength, velocity)` calls update the
matching track, and deleting every call for a track clears that track. Invalid
Python or note arguments are reported in the red error strip and leave the roll
unchanged. `SYNC` regenerates the text from the current roll, and `COPY` puts
the script on the clipboard. Run the copied script with Python and music21
installed to open the score or write MIDI
(`score.write('midi', fp='sridaw.mid')`).

## Lyrics + intonation

The **Lyrics** tab (`Ctrl+0`, the `LYRICS` tab, or `:lyrics`) turns text into a
prosody-aware melody. One line is one intonational phrase. The analyser
classifies each line by:

- pitch contour: falling, rising, fall-rise, rise-fall, level, high/low level,
  step-down/up, circumflex, wave, suspended
- sentence function: declarative, yes/no question, wh-question, tag question,
  imperative, exclamation, vocative, fragment
- conversational intention, emotion, information structure, discourse role,
  politeness, delivery and phonological features
- approximate ToBI tones and boundary markers

`NATURAL` keeps a narrow speech-like range; `MUSICAL` widens the contour and
follows lexical/nuclear stress more strongly. Both modes use the project key
and scale. `PREVIEW` auditions the line; `INSERT` places the generated notes at
the roll cursor. Text analysis is accent-neutral, so regional labels are shown
as not inferred unless audio evidence is added later.

The built-in English stress lexicon and syllable rules need no network or NLP
service. The lyric text stays in the app while you switch tabs.

## Transport

| Keys | Action |
| --- | --- |
| `Enter` / `Space` | play / pause |
| `.` or `Esc` on the transport | stop |

Play pushes every track's notes into the audio engine as one loop at the
project tempo and starts it at the playhead, so playback is actually audible —
drum hits included (they go to GM channel 10). The status line reports
what went in: `PLAYING · 12 note(s)`, or `PLAYING · no notes yet` when nothing
has been written. Pause and stop release anything still ringing.

## Instrument

Each track plays one General MIDI program. The list starts with drum kits
(`808 / 909`, Electronic, Dance, Standard …), then the 128 melodic programs:

| Where | Action |
| --- | --- |
| toolbar chip, next to the track name | tap it to open the instrument list, filter by name or number, tap a row to load it |
| `:inst <name-or-number>` | e.g. `:inst piano`, `:inst 118`, `:inst 808`; `:inst` alone reports the current sound |
| Sample view (`Ctrl+5`) | `j`/`k` pick a program, `i` loads it onto the active track; the `Drums` category is last |

Selecting a drum kit turns the active track into a drum track (GM channel 10)
and the roll immediately switches to horizontal `KICK`, `SNARE`, `CLAP` …
names. Selecting a melodic program on a drum track switches it back to a
normal melodic track and loads that sound. Loading an instrument previews it
on the cursor pitch, so the choice is audible immediately. The project starts
empty on `Track 1` (Acoustic Grand Piano) — there is no demo song to delete
first.

## Views

`Ctrl` + `0`, `1`…`9` switches views: `0` Lyrics, `1` Roll, `3` Arrangement,
`4` Mixer, `5` Instrument browser, `6` Automation, `7` Help,
`8` Debug, `9` Beat+Bassline. `Ctrl+E` opens the music21 Code tab. The tab bar
at the top does the same; the palette button cycles the accent theme. Drum
tracks are edited in the roll via `:drum on`.

The Debug tab is an in-app console. It collects `debugPrint` output, Flutter
errors, uncaught async errors, and raw keyboard/IME events, newest first. Use
`COPY` to copy the log or `CLEAR` to reset it.

## Drums

Drums use the same roll grid. Turn the active track into a GM drum track with
`:drum on` (or place the first hit); rows then read `KICK`, `SNARE`, `CLAP` …
horizontally instead of piano keys, and playback goes to GM channel 10.
`:drum off` returns the track to melodic names. To change kits without
leaving the roll, open the instrument chip and pick `808 / 909`, Electronic,
Dance, and so on.

| Touch | Action |
| --- | --- |
| tap a cell | move the cursor (a single tap never draws) |
| double-tap a cell | place a hit (double-tapping again removes it) |
| drag across the grid | paint a run of hits (adds only) |
| long-press a hit | erase it |
| drag the gutter / ruler | scroll the sounds / time |

Keyboard: `j`/`k` walk between drum rows, `i` toggles a hit under the cursor,
`d` removes it, `h`/`l` move in time.

## Hindusthani theory

The Paluskar/Kudalkar notation and the Riti/Alankara tables in *The Melodic
Types of Hindusthani Music* (Nagendra Bose) drive a set of command-line
generators. They use the project's current key and scale (see
[Key & scale](#key--scale)); the twenty `Primary`, `Secondary` and `Chromatic`
scales in the picker are the book's Sa-Pa-tonic scales, mapped to their nearest
12-tone degrees.

### Talas (cycles)

| Command | Action |
| --- | --- |
| `:tala` | report the active cycle and its Pada layout |
| `:tala <name>` | set the active cycle, e.g. `:tala teebra`, `:tala soola doubled` |
| `:tala none` | clear it (generators fall back to Tritala / Dadra) |
| `:theka [tala] [cycles]` | place the Theka: one stroke per Pada, from the cursor, on a drum track |
| `:accent [tala]` | re-velocity the selection (or whole track) from the cycle: Sam loudest, Tali strong, Khali soft |

A cycle is a list of Padas (bars) of 2–4 Matras. The Theka maps the three
accent strengths to GM voices: **Sam = KICK** (36), **Tali = SNARE** (38),
**Khali = closed hat** (42). Cycles and their aliases:

| Group | Talas |
| --- | --- |
| A (2 Padas) | Kaharba, Dadra, Thumri |
| B (3 Padas) | Teebra, Rupakda, Soola |
| C (4 Padas) | Addha, Jhamptala, Ektala, Deepchandi, Tritala |
| D (6 Padas) | Chautala, Dhamar, Soola Doubled, Purna Chautala |

### Styles and ornaments

| Command | Action |
| --- | --- |
| `:alapa [bars]` | slow, unmeasured Sarala Riti |
| `:dhrupad [tala] [cycles]` | grave six-Pada Udatta Riti |
| `:kheyal [tala] [cycles]` | free, moving four-Pada Mukta Riti |
| `:tarana [tala] [cycles]` | fast repeated-figure Tarana phrasing |
| `:tappa [bars]` | florid two-octave Lalita Riti runs |
| `:thumri [tala] [cycles]` | light two-Pada melody with Svaravarta turns |
| `:meed` / `:gamak` / `:ash` / `:gitkari` / `:bhushika` | decorate the selection or cursor note (Meed = glide, Gamak = leap + accent, Ash = scale run, Gitkari = stressed-pair run, Bhushika = grace note) |
| `:turn` / `:svaravarta` | the Svaravarta turn (S, G, M, N); add `inv` to invert, `up` to approach from above |

Each ornament replaces the decorated note with its expansion and selects the
new notes, so `:meed` then `:gamak` stacks naturally. The `Alankara` names are
the book's own; the parentheticals are the nearest European equivalents.

### Ragas

Tap **KEY & SCALE** in the toolbar (or run `:scale`) to pick a key and one of
the seven modes. Each mode doubles as its Western scale — `I / Ionian` =
Major, `II / Dorian`, `III / Phrygian`, `IV / Lydian`, `V / Mixolydian`,
`VI / Aeolian` = Natural Minor, `VII / Locrian`. Selecting a mode sets the
project scale and lists the ragas assigned to that mode; selecting a raga shows
its Amsas, Varjita, Nyasa, Apanyasa, Vadi, Apa-Vadi, time, Lakshana and phrases,
and tints its rows in the roll. Run `:raga` for the full Raga Guide, organised
**mode → Sa → raga**:

- seven primary mode chips (I–VII), plus **SEC/CHROM** for the secondary and
  chromatic scales;
- the **Sa** selector transposes phrase previews and inserts without changing
  the project key;
- every entry shows Amsas, Varjita, Nyasa, Apanyasa, Vadi, Apavadi, time and
  Cadence-Norm, the Lakshana notes and the notation tables;
- **PREVIEW** auditions the phrase; **INSERT** writes it at the roll cursor as
  notes (Undo restores the previous take).

Selecting a raga tints its Amsa rows (accent), Nyasa rows, and marks Varjita
(excluded) degrees in the roll. The scale picker groups all 66 ragas by mode;
`:raga <name|number>` selects directly and `:raga off` clears the tint. The
guide loads all 66 transcribed ragas; the
source omits 16–19, and entries garbled by OCR carry a warning. Phrase notation:
`( )` optional alternatives, `[ ]` customary/touch notes, `¹`/`₁` octave up/down,
`♯`/`♭` semitones, `+`/`−` quarter-tone colour. Bracket notes are omitted by
default; the guide has a toggle to include them.

The guide also mixes in the Western interval names from Sa (`P1 m2 M2 m3 M3
P4 TT P5 m6 M6 m7 M7`) and breaks the Amsas, Nyasa and phrase pitch classes into
`Sargam + number + interval` rows (`Sa 1 P1`, `Ga 3 M3`, `Pa 5 P5`), so Sa–Ga
reads as a third and Sa–Pa as a fifth. The book's Mode I–VII are its own
melodic-type labels, **not** the eight church modes (where I is Dorian); the
interval names are a reference, not an equivalence.

## Projects

Projects are stored inside the app's private internal storage under
`sridaw/projects` (`getApplicationDocumentsDirectory()`), so they survive
app restarts and remain editable. The current project is also autosaved there
when the app is paused or detached. Tap the project name in the toolbar to open
the picker: type a name and press **SAVE**, or tap a saved project to open it
in the roll. The command-line equivalents are `:w [name]`, `:e [name]`,
`:ls`, and `:storage`.

## Command line

Press `:` and type a command, then `Enter`:

| Command | Action |
| --- | --- |
| `:w [name]` | save the project in the app's internal storage (defaults to its current name) |
| `:e [name]` / `:open [name]` | open a saved project; with no name, show the project picker |
| `:ls` / `:projects` | list saved projects |
| `:storage` | show the projects folder path |
| `:q` | quit (close the window) |
| `:pal <name>` / `:theme <name>` | set the accent theme (`mono`, `slate`, `sand`, `moss`, `rose`) |
| `:bpm <n>` | set tempo (20–300) |
| `:len <n>` | default note length when drawing (1–64) |
| `:bar <n>` / `:bars <n>` | resize the song to `n` bars; fractions allowed (`:bar 2`, `:bar 1.5`) |
| `:inst <name\|#>` | load a GM instrument or drum kit onto the active track (see [Instrument](#instrument)) |
| `:ghost on|off` | show/hide ghost notes |
| `:crt on|off` | toggle the CRT overlay |
| `:scale <root> <name>` | set the project key, e.g. `:scale D Minor` (notes then label as scale degrees `1`…`7`); `:scale minor` keeps the root |
| `:scale keys on\|off` | show only scale rows (degrees) instead of the chromatic keyboard |
| `:scale on\|off` | show/hide the in-key row highlight |
| `:chord <type>` | harmonise the selection / cursor note |
| `:strum <progression> [flags] <pattern>` | create strummed chords, e.g. `:strum i v iv up=3 grid=8 d-uu-u` |
| `:tala <name>` / `:theka` / `:accent` | pick a cycle, place its Theka, or accent notes (see [Hindusthani theory](#hindusthani-theory)) |
| `:alapa`/`:dhrupad`/`:kheyal`/`:tarana`/`:tappa`/`:thumri` | style generators built on the current key and scale |
| `:turn`/`:meed`/`:gamak`/`:ash`/`:gitkari`/`:bhushika` | ornament the selection or cursor note |
| `:raga [name\|number\|off]` | open the Raga Guide, or select/clear a raga for the roll highlights |
| `:view <name>` | switch view (`roll`, `arrangement`, `mixer`, `sample`, `automation`, `help`, `debug`) |
| `:help` | show this reference in-app |
| `:ctrl+1.1-E4,1.2-C4` | select the rectangle between two `bar.beat-note` corners and grab it (no spaces, comma between corners) |

## Touch / mobile

An always-on soft keyboard feeds characters through the same keymap, so
`h j k l` behave identically. The extra-keys row provides `Esc`, `Tab`,
`Ctrl`, `Alt`, `Shift`, `Space`, the arrows, `Home`, `End`, `:` and the theme
button. Sticky modifiers highlight when active.

Everything you can reach with the keyboard is also tappable: the tabs switch
views, the toolbar starts/stops playback, the instrument chip (next to the
track name) opens the tap-to-load sound list, mixer faders and toggles respond
to touch, and the piano roll lays hits down under a finger on a drum track
(tap to move the cursor, double-tap to toggle a hit, drag to paint a run).

In the piano roll, tap to move the cursor, double-tap an empty cell to add a
note (or a note to select it), drag a selected note to move it (drag the
selection to move every selected note), triple-tap a note to arm chord mode,
and long-press a note to delete it. Drag the keyboard gutter or the ruler to
scroll pitches or time (the mouse wheel and trackpad also scroll). In the
arrangement, tap a track header or clip to select it and double-tap a clip to
open its piano roll. Panels collapse or scroll on narrow screens so the editor
stays usable in portrait on a phone.
