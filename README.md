# mpc-launchkey-script

An MPC controller script for the Novation **Launchkey MK4**, using the custom
controller scripts of MPC 3.11. It replaces
[mpc-launchkey-bridge](../mpc-launchkey-bridge), which had to run on the MPC
and pose as an Akai MPK.

Work in progress: transport, faders and mutes by banks of 8 tracks, Q-Links
on the encoders, sends, pads in three modes, track selection and the Launchkey
screen.

## Controls

| Launchkey | MPC |
| --- | --- |
| Play | Play / stop |
| Stop | Stop (only while playing) |
| Record | Overdub; Shift + Record: record; while recording: record off |
| Loop, Metronome, Quantise | Toggle, LEDs follow the MPC |
| Undo | Undo |
| Track left / right | Previous / next track |
| Faders 1-8 (fader mode "Volume") | Volumes, by banks of 8 |
| Fader 9 | Master Out volume |
| Buttons under faders 1-8 | Mute, in the track colour, flashing when muted |
| Arm/Select (button 9) | Next bank of 8 tracks, then returns, submixes and outputs, then back to tracks 1-8 |

The encoders and pads follow the modes chosen on the keyboard (Shift + pads 1-8 for the
encoders, Shift + pads 9-16 for the pads). The script renames some of them on the keyboard's
screen.

| Keyboard mode | Shown as | MPC |
| --- | --- | --- |
| Encoders "Plugin" | Q-Links | Q-Links by rows of the MPC grid, from the top (the MPC accelerates fast turns); arrows beside the encoders: rows 1-2 / 3-4; Shift + encoder shows the Q-Link without changing it |
| Encoders "Mixer" | Pan | Pan of the 8 tracks of the fader bank |
| Encoders "Sends" | Sends | Encoders 1-4: sends 1-4 of the selected track |
| Encoders "Transport", custom modes | | Not used by the script |
| Pads "Drum" | MPC Pads | The 16 MPC pads in two 4x2 blocks, in the MPC colours (set at load); arrows left of the pads: pad bank A-H |
| Pads "DAW" | Tracks, Mute/Solo, Clip launch, Scenes | Arrows left of the pads switch between them |
| | Tracks | Top row: select the tracks of the fader bank; bottom row: rec arm |
| | Mute/Solo | Top row: mute, bottom row: solo, on the tracks of the fader bank (returns and submixes included) |
| | Clip launch | 8 x 2 clips, shown on the MPC clip matrix, pulsing when playing; buttons right of the pads launch the top / bottom row |
| | Scenes | 16 rows of clips from the top of the MPC's clip matrix view, 1-8 on the top row |
| Pads "User Chords", "Arp Pattern", "Chord Map", custom modes | | The keyboard's own modes, played as plain MIDI |

The Launchkey screen shows the Q-Link, the volume or the track being changed.

The script listens to the DAW port only. The MIDI port (keys, custom fader
modes) stays a plain MIDI device, for playing tracks and for MIDI Learn.

## Install

On the MPC (3.11 or later): Menu > Preferences > Enhancements, turn on
**Enable Enhancements**, then **Unverified Controller Scripts**.

Copy `Novation/launchkeyMk4.ini` and `Novation/launchkeyMk4.lua` into
`MPC Documents/Devices/Novation/` on the internal storage. With developer mode
(root SSH):

```sh
scripts/install.sh <mpc-address>
```

To reload after a change, turn Unverified Controller Scripts off and on.
Stop the bridge first if it is installed: both drive the DAW port.

Only the Linux port name of the 61-key model is listed in the `.ini`.

## Reference

Akai's scripting guide and API:
[inmusic-software/mpc-sdk](https://github.com/inmusic-software/mpc-sdk),
folder `features/code/midi-controller-scripts`. Its validator:

```sh
python3 check_controller_script.py Novation/launchkeyMk4.ini
```

## License

MIT, see [LICENSE](LICENSE).
