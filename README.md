# mpc-launchkey-script

An MPC controller script for the Novation **Launchkey MK4**, using the custom
controller scripts of MPC 3.11. It replaces
[mpc-launchkey-bridge](../mpc-launchkey-bridge), which had to run on the MPC
and pose as an Akai MPK.

Work in progress, first step: transport, metronome, quantise, undo, and the
faders on the track volumes.

## Controls

| Launchkey | MPC |
| --- | --- |
| Play | Play / stop |
| Stop | Stop (only while playing) |
| Record | Overdub; Shift + Record: record; while recording: record off |
| Loop, Metronome, Quantise | Toggle, LEDs follow the MPC |
| Undo | Undo |
| Faders 1-8 (fader mode "Volume") | Volumes of tracks 1-8 |
| Fader 9 | Master Out volume |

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
