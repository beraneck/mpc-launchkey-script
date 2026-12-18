# mpc-launchkey-script

An MPC controller script for the Novation **Launchkey MK4** (tested on the
61), using the custom controller scripts of MPC 3.11.

It drives the MPC transport, mixer, Q-Links, pads and clips from the
Launchkey, and follows the modes chosen on the keyboard.

## Transport and buttons

| Launchkey | MPC |
| --- | --- |
| Play | Play / stop |
| Stop | Stop (only while playing) |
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

Arm/Select steps through the banks of 8 tracks, then the returns, submixes and
outputs, then back to tracks 1-8. Its colour shows where the faders are:
white on tracks 1-8, green on the other track banks, blue on returns,
submixes and outputs. Only the first 4 outputs are listed, Master Out being on
fader 9.

The screen shows the track and its volume in dB while a fader moves.

## Encoders

The encoders follow the mode chosen on the keyboard (Shift + pads 1-8). The
script renames the modes on the keyboard's screen.

| Keyboard mode | Shown as | MPC |
| --- | --- | --- |
| Plugin | Q-Links | The 16 Q-Links, by rows of the MPC grid from the top; arrows beside the encoders: rows 1-2 / 3-4 |
| Mixer | Pan | Pan of the 8 tracks of the fader bank |
| Sends | Sends | Encoders 1-4: sends 1-4 of the selected track |
| Transport, custom modes | | Not used by the script |

- Touching an encoder shows its target and value on the screen; Shift + turn
  shows the Q-Link without changing it.
- The MPC accelerates fast turns of the Q-Links by itself and stays precise
  on slow ones.
- In Mixer and Sends the keyboard takes the current value of the MPC: no jump
  on the first turn.

## Pads

The pads follow the mode chosen on the keyboard (Shift + pads 9-16).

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

- **Tracks** follows the fader bank and stays dark on returns, submixes and
  outputs, which cannot be armed.
- **Mute/Solo** follows the fader bank, returns, submixes and outputs included.
- **Clip launch** shows its 8 x 2 window on the MPC clip matrix, labelled
  "Launchkey". Clips pulse when playing and flash when about to start or stop;
  recording is red. The buttons right of the pads launch the top / bottom
  row.
- **Scenes** launches the first 16 rows of the clip matrix view, in the row
  colours, pulsing when playing.

The colours of the DAW modes are sent in RGB, with a gamma of 3 for the
keyboard's LEDs.

## Keyboard and MIDI port

The script listens to the DAW port only. The MIDI port (keys, custom fader
modes) stays a plain MIDI device, for playing tracks and for MIDI Learn.

## Launchkey Mini MK4

`Novation/launchkeyMiniMk4.ini` and `launchkeyMiniMk4.lua` are a variant for the
Launchkey Mini MK4 (tested on the 25, on an MPC Live III). Install them like the
61 script, in the same folder; use one of the two files, not both. Differences
from the 61 script:

- The Mini's DAW port names in the `.ini` (the 37 is untested).
- The keyboard's screen is addressed with product ID 0x13 instead of 0x14;
  with 0x14 the Mini ignores the screen messages.
- The Mini ignores the request for relative encoders and keeps sending
  absolute positions (CC 21-28). In the Plugin mode the script turns them into
  relative steps and puts the encoder back to the middle; the first turn after
  loading only centres the encoder.
- The Q-Links are taken a page at a time, as on the MPC screen: encoders 1-4 are
  the Q-Links of page 1 (indexes 12, 8, 4, 0), encoders 5-8 those of page 2; the
  arrows beside the encoders move to pages 3-4. The 61 script reads the Q-Link
  grid by rows instead, which on an MPC Live III gives a different order from
  the MPC screen.
- The keyboard's screen lists the 8 Q-Link names while the encoders are in the
  Plugin mode (about 3 letters each; a first word shared with another name is
  dropped, so "VCF Freq" shows as "Frq"), and shows one Q-Link, with its value,
  for a second after a turn. `overviewStyle` in the script switches to a variant
  that alternates two labels per line between encoders 1-4 and 5-8.
- The pads start in the DAW mode (`startPadMode` in the script; `padModeDrum` for the Drum mode).
- It has no faders: the fader, bank and mute features do nothing.

Tested on the Mini: Play, and the Q-Links (name and value on the screen,
driving the MPC). Not tested: the other transport buttons, the pad modes and the
Mixer and Sends encoder modes.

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
