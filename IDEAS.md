# Ideas

What the MPC 3.11 scripting API still allows, and where it could go on the
Launchkey. Not done yet; the API names are those of `api-reference.md` in
[inmusic-software/mpc-sdk](https://github.com/inmusic-software/mpc-sdk).

## Free places on the Launchkey

- Encoders in "Transport" mode (relative).
- The Function button right of the pads, outside Clip launch.
- Shift with the transport, track and pad arrow buttons.
- Encoders 5-8 in "Sends" mode (the MPC has 4 sends).
- Fader buttons with Shift (solo, rec arm, select).

## Transport and timeline (`mpc.sequencer`)

| Idea | API | Where |
| --- | --- | --- |
| Playhead by bar, beat, step or event | `JumpByBar`, `JumpByBeat`, `StepBack/Forward`, `EventBack/Forward` | Transport encoders 1-4 |
| Tempo | `SetBPM`, `GetBPM` | Transport encoder 5, shown on the screen |
| Play from start, go to start / end | `TogglePlayStart`, `JumpToBeginning`, `JumpToEnd` | Shift + Play, Shift + Stop |
| Count-in on / off | `SetCountInEnable` | Shift + Record or Shift + Metronome |
| Tap tempo | control `Tap Tempo` via `mappings.controlSurface` | Function button |
| Redo | `mpc.commandManager.Redo` | Shift + Undo |
| Loop start / end shown | `GetLoopStart`, `GetEndOrLoop` | Screen |

## Quantise and swing (`mpc.sequencer.quantiser`)

| Idea | API | Where |
| --- | --- | --- |
| Time division 1/4 ... 1/64T | `SetTimeDivision` | Shift + Quantise, or a Transport encoder |
| Swing, strength, shift | `SetSwing`, `SetStrength`, `SetShift` | Transport encoders 6-8 |

## Arpeggiator and note repeat (`mpc.sequencer.arpeggiator`)

| Idea | API | Where |
| --- | --- | --- |
| Arp on / off, latch | `SetEnabled`, `SetLatch` | Buttons, or a pad mode |
| Arp / note repeat / rhythm / pattern | `SetAction` | Encoder |
| Octaves, note length, swing, variation | `SetOctaves`, `SetNoteLength`, `SetSwing`, `SetVariation` | An encoder page |

The Launchkey has its own arpeggiator: the MPC one would play the MPC
instruments from the pads and keys of the MPC, the Launchkey one from its keys.

## Mixer (`mpc.tracks`)

| Idea | API | Where |
| --- | --- | --- |
| Inserts on / off per track or per slot | `SetGlobalInsertEnabled`, `SetInsertEnabled` | A DAW pad mode: 8 tracks x insert on / off, or 16 slots of the selected track |
| Solo by the fader buttons | `normalTracks[i].Solo` | Shift + fader button |
| Monitor state | `SetTrackMonitorState` | Pad mode |
| Automation read / write / off | `mpc.project.GlobalAutomationFilterType`, `AdvanceGlobalAutomationFilterType` | Shift + a button, LED colour by state |
| Volume of the current instrument (keygroup, drum pad) | `currentTrack.currentInstrument.Volume/Pan` | Encoders |
| Transpose of the selected track | `SetTrackTransposition` | Encoder or pad arrows |
| Track colour on the pads in Drum | `SetTrackPadsFollowTrackColour` | Setting |

## Clips, scenes and sequences

| Idea | API | Where |
| --- | --- | --- |
| Stop the clips of a track / all clips | `clipMatrixAperture.StopClipsOnTrack`, `mpc.clipMatrix.StopAllClips` | Clip launch: Shift + pad, Function button |
| Move the clip window, or follow the MPC's | `clipMatrixAperture.BankLeft/Right/Up/Down`, `SetFollowsTUI` | Pad arrows with Shift |
| Create, delete or duplicate a clip | `CreateClip`, `DeleteClip`, `CopyClip` | Shift + pad |
| Insert a row capturing the playing clips | `InsertRowAndCapture` | Function button |
| Scenes beyond 16 | `clipMatrixAperture.BankDown/Up` | Pad arrows with Shift |
| Clips of the returns and submixes | `clipMatrixAperture.ActiveMatrix = "Master"` | With the blue banks |
| Choose the sequence (without clips) | `mpc.currentSequence.SetCurrentSequence` | Pad mode: 16 sequences |
| Song steps | `mpc.song` | Unlikely on a keyboard |

## MPC screens and navigation

| Idea | API | Where |
| --- | --- | --- |
| Open a mode: Main, Track Mixer, Clip, Q-Link Edit, Fx... | `mpc.engineMode.RequestModeChange` | Pad mode, or Shift + pad |
| Follow the MPC screen | `mpc.engineMode.CurrentMode` | Change the encoders or pads to match |
| Data dial and its press | `mpc.controlSurface.dataDial.Twist/Press` | An encoder, or Shift + Track arrows |
| Answer a popup (OK / Cancel) | `mpc.ui.popups.PushButton` | Buttons |
| Messages on the MPC screen | `mpc.ui.ShowTUIFeedback` | Bank and mode changes |

## MPC pads

| Idea | API | Where |
| --- | --- | --- |
| 16 levels, note repeat, full level | MPC buttons through `mappings.controlSurface` | Buttons |
| Pad colours with brightness | `pads.LightRGBColor`, `LightBrightness` | Already possible in DAW; the Drum mode takes only the palette |

## Smaller Launchkey models

The `.ini` lists the 25, 37 and 49, untested. Novation's programmer's guide
(v2) covers all four with the same protocol, but the faders and their mode
are "Launchkey 49/61 only": on the 25 and 37 the tracks have no volume
control.

- Encoders in "Mixer" mode: volume of the 8 tracks of the bank on the 25 and
  37, pan on the encoder arrows, like the Q-Link rows in "Plugin". The guide
  gives "Mixer" a single set of CCs, without volume or pan pages: the script
  chooses.
- The script does not know which port name matched: ask the keyboard with a
  MIDI identity request (`F0 7E 7F 06 01 F7`) on load and read the model in
  `HandleMIDISysex`. The guide does not document this request: check the
  reply on a device. SysEx into a script breaks on bytes 0x0A, 0x0D, 0x27 and
  0x5C (open-mpc/mpc-controllers, `docs/limitations.md`), which the firmware
  version in the reply may contain: read only the model bytes.

## Q-Link layout detection

The arrows choose the Q-Link layout by hand. Following the MPC instead would
need what the script API does not give:

- `mpc.engineMode.CurrentMode` names the current screen ("Track Edit"…) and
  can be listened to: enough for fixed screens such as sample edit.
- Plugins declare their layout per tab, in
  `Synths/<plugin>/Plugin Skins/Q-Links.json` on the MPC's disk
  (`"Bank Direction"`: `Row`, `RowTopDown` or `Column`; a `Q-Links - 8by1.json`
  for other hardware). The API shows neither the plugin tab nor these files:
  no `io`, and `mpc.filesystem` is empty.

## Settings

- A settings block at the top of the script: number of outputs (external
  sound card), pad gamma, Q-Link rows.

## Not possible from the API

- Insert plug-in parameters other than through the Q-Links.
- Reading the MPC screen or the names of the plug-in parameters.
- Knowing which port a MIDI message came from (all are mixed in the handlers).
