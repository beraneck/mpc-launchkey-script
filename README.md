# mpc-launchkey-script

An MPC controller script for the Novation **Launchkey MK4** (tested on the
61), using the custom controller scripts of MPC 3.11.

It drives the MPC transport, mixer, Q-Links, pads and clips from the
Launchkey, and follows the modes chosen on the keyboard.

The same script drives the **Launchkey Mini MK4** (tried on the 25), which has
no faders: the fader and mute features do nothing there. The Mini support
comes from [sd88me](https://github.com/sd88me)'s work: its port names, SysEx
header and encoder handling, as does the idea of the abbreviated list of the
encoders' targets on the screen.

## Transport and buttons

| Launchkey | MPC |
| --- | --- |
| Play | Play / stop; Shift + Play: play from the start |
| Stop | Stop (only while playing); twice quickly: stop all sound, as on the MPC |
| Record | Overdub; Shift + Record: record; while recording: record off |
| Loop, Metronome, Quantise | Toggle; the LEDs follow the MPC |
| Undo | Undo |
| Track left / right | Previous / next track |

## Faders and track banks

| Launchkey | MPC |
| --- | --- |
| Faders 1-8 (fader mode "Volume") | Volumes of the 8 tracks of the bank |
| Fader 9 | Master Out volume |
| Buttons under faders 1-8 | Mute, in the track colour, flashing when muted; white for a track without colour |
| Arm/Select (button 9) | Next bank |
| Shift + Track < / > | Previous / next bank |

The bank is shared by the faders and the encoders in Mixer, as in Novation's
DAW integrations. Arm/Select and Shift + Track step through the banks of 8
tracks, then the returns, submixes and outputs, then back to tracks 1-8. The
bank also follows the selected track when it leaves the bank: this is how the
Mini, whose Shift + pad arrows select tracks, changes banks. Arm/Select's
colour shows where the faders are: white on tracks 1-8, green on the other
track banks, blue on returns, submixes and outputs. Only the first 4 outputs
are listed. Master Out is among them, for the encoders: on that bank it is on
two faders, its own and fader 9.

The screen shows the track and its volume in dB while a fader moves.

## Encoders

The encoders follow the mode chosen on the keyboard (Shift + pads 1-8). The
script renames the modes on the keyboard's screen.

| Keyboard mode | Shown as | MPC |
| --- | --- | --- |
| Plugin | Q-Links | The 16 Q-Links, 8 at a time, in one of six banks (see below) |
| Mixer | Mixer | Volume (arrows beside the encoders: up) or pan (down) of the 8 tracks of the bank |
| Sends | Sends | Encoders 1-4: sends 1-4 of the selected track |
| Transport | Transport | Playhead, quantise and tempo (see below) |
| Custom modes | | Not used by the script |

- In the four modes the screen lists what the 8 encoders drive, abbreviated:
  the Q-Links of the bank, the tracks of the bank, the returns or the
  transport controls ("Q-Links 3/6", "Volume 9-16", "Sends: Piano"). It follows the MPC when its
  screen, plugin tab, track bank or selected track changes.
- Touching an encoder shows its target and value on the screen; Shift + turn
  shows the Q-Link without changing it. The list comes back 0.6 s after the
  last turn.
- The MPC accelerates fast turns of the Q-Links by itself and stays precise
  on slow ones.
- In Mixer and Sends the keyboard takes the current value of the MPC: no jump
  on the first turn.

### Transport

Close to Novation's DAW integrations, with what the MPC offers: it has no
zoom or markers, and its loop points cannot be set from a script.

| Encoder | MPC |
| --- | --- |
| 1 | Playhead, by beats |
| 2 | Playhead, by bars |
| 3 | Playhead, to the previous / next event |
| 4 | Quantise grid (1/4 to 1/64T) |
| 5 | Swing |
| 6 | Count-in: on (right) / off (left) |
| 8 | Tempo, 1 BPM per step |

Encoders 1-3 move the playhead only while the sequencer is stopped: while
playing, the MPC sent the playhead back near the start, and stepping through
events froze it. To move it while playing, use the Q-Link the MPC gives the
sequence position on some screens, from the Plugin mode. The position is shown
in bars, beats and ticks, counted in 4/4: the script cannot read the time
signature.

### Q-Link banks

The MPC lays its 16 Q-Links out in rows or in columns depending on the screen,
and on plugin screens depending on the tab. The script cannot tell which, so
the arrows beside the encoders step through six banks, two for each layout.

**To see the layout of the current screen, hold the Q-Link button of the
MPC**: its Q-Link window shows the 16 Q-Links in their grid. Then pick the
matching bank with the arrows.

| Bank | Keyboard screen | Encoders 1-4 / 5-8 | For example |
| --- | --- | --- | --- |
| 1, 2 | Rows bottom-up | Rows 1-2, rows 3-4 | Main screen; AIR Multiband Filterbank |
| 3, 4 | Rows top-down | Rows 4-3, rows 2-1 | Fabric, Fabric Piano, Studio Strings, Mellotron, Jura |
| 5, 6 | Columns | Columns 1-2, columns 3-4 | Sample edit; Stage Piano, OPx-4, Hype, AIR Reverb Pro and most effects |

Rows and columns are numbered as on the MPC: row 1 is the bottom row
(Q-Links 1-4), column 1 the left one, each column read from the top. On
plugin screens, the layout applies to the Q-Links in Screen mode. Organ and
Jura change layout from one tab to another.

## Pads

The pads follow the mode chosen on the keyboard (Shift + pads 9-16). They
start in DAW, Tracks.

| Keyboard mode | Shown as | MPC |
| --- | --- | --- |
| Drum | MPC Pads | The 16 MPC pads, in two 4x2 blocks, in the MPC pad colours |
| DAW | Tracks, Mute/Solo, Clip launch, Scenes | Four modes, chosen with the arrows left of the pads |
| User Chords, Arp Pattern, Chord Map, custom modes | | The keyboard's own modes, played as plain MIDI |

### Drum

- The pads play the bank selected on the MPC. The arrows left of the pads
  choose the bank A-H, shown on the screen; an arrow is lit only while it
  leads to another bank.
- The colours follow the MPC pads. In this mode the keyboard only takes its
  own palette: the script picks the nearest colour, so hits do not brighten
  the pads.

### DAW

| Mode | Top row | Bottom row |
| --- | --- | --- |
| Tracks | Select the tracks of the fader bank, white when selected | Rec arm, flashing red when armed |
| Mute/Solo | Mute, flashing when muted | Solo, dim when off, pulsing yellow when on |
| Clip launch | Clips of row 1 | Clips of row 2 |
| Scenes | Scenes 1-8 | Scenes 9-16 |

- **Tracks** follows the fader bank. On returns, submixes and outputs the top
  row selects them and the bottom row stays dark: they cannot be armed.
- **Mute/Solo** follows the fader bank, returns, submixes and outputs included.
- **Clip launch** plays the first two rows of the clip matrix view. The window
  is not drawn on the MPC screen: drawing it crashed the MPC. Clips pulse when
  playing and flash when about to start or stop;
  recording is red. The buttons right of the pads launch the top / bottom
  row.
- **Scenes** launches the first 16 rows of the clip matrix view, in the row
  colours, pulsing when playing.

The colours of the DAW modes are sent in RGB, with a gamma of 3 for the
keyboard's LEDs.

## Keyboard and MIDI port

The script listens to the DAW port only. The MIDI port (keys, custom fader
modes) stays a plain MIDI device, for playing tracks and for MIDI Learn.

## Known issues

- The MPC application crashed twice (segmentation fault, same place both
  times) during the tests of the pad modes. The script now waits while an
  MPC popup is open, a known cause of crashes, but the cause of these two
  is not confirmed.
- The Unverified Controller Scripts option is experimental in MPC 3.11. After
  a crash, MPC switches the experimental enhancements off: turn the option on
  again.

## Install

On the MPC (3.11 or later): Menu > Preferences > Enhancements, turn on
**Enable Enhancements**, then **Unverified Controller Scripts**.

Copy `Novation/launchkeyMk4.ini` and `Novation/launchkeyMk4.lua` into
`MPC Documents/Devices/Novation/` on the internal storage. The easiest way is
the **Network file sharing** enhancement of MPC 3.11 (beta). The MPC is not
listed in the computer's network browser: connect to `smb://<mpc-address>`
(`\\<mpc-address>` on Windows), user `mpc` and the password set in
Preferences. The internal storage is the `SDCard` share on a Live II.

With developer mode (root SSH):

```sh
scripts/install.sh <mpc-address>
```

To reload after a change, turn Unverified Controller Scripts off and on.

Only the 61-key model was tested. The `.ini` also lists the port names of the
25, 37 and 49, guessed from the 61's: the 49 has the same controls, the 25
and 37 have no faders, so the fader and mute features do nothing there.

## Reference

Akai's scripting guide and API:
[inmusic-software/mpc-sdk](https://github.com/inmusic-software/mpc-sdk),
folder `features/code/midi-controller-scripts`. Its validator:

```sh
python3 check_controller_script.py Novation/launchkeyMk4.ini
```

## License

MIT, see [LICENSE](LICENSE).
