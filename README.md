# mpc-launchkey-script

An MPC controller script for the Novation **Launchkey MK4**, using the custom
controller scripts of MPC 3.11. It replaces
[mpc-launchkey-bridge](../mpc-launchkey-bridge), which had to run on the MPC
and pose as an Akai MPK.

Work in progress: transport, faders and mutes by banks of 8 tracks, Q-Links
on the encoders, track selection and the Launchkey screen. Pads to come.

## Controls

| Launchkey | MPC |
| --- | --- |
| Play | Play / stop |
| Stop | Stop (only while playing) |
| Record | Overdub; Shift + Record: record; while recording: record off |
| Loop, Metronome, Quantise | Toggle, LEDs follow the MPC |
| Undo | Undo |
| Faders 1-8 (fader mode "Volume") | Track volumes, by banks of 8 |
| Fader 9 | Master Out volume |
| Buttons under faders 1-8 | Mute, in the track colour, flashing when muted |
| Arm/Select (button 9) | Next bank of 8 tracks, then returns, submixes and outputs, then back to tracks 1-8 |
| Encoders | Q-Links by rows of the MPC grid, from the top (the MPC accelerates fast turns) |
| Arrows beside the encoders | Rows 1-2 / rows 3-4 |
| Shift + encoder | Shows the Q-Link and its value without changing it |
| Encoders 1-4, keyboard encoder mode "Sends" | Sends 1-4 of the selected track |
| Track left / right | Previous / next track |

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
