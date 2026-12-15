-----------------------------------------------------------------------------------------------
-- launchkeyMk4.lua
--
-- Novation Launchkey MK4 in DAW mode, first step: transport with its LEDs, metronome,
-- quantise, undo, and the faders on the track volumes (fader mode "Volume").
-- Channels are zero-based.
-----------------------------------------------------------------------------------------------

local deviceName = "launchkeyMk4";
local dawPort = 0;                      -- first output line of the .ini

-- Buttons, channel 0: 127 on press, 0 on release.
local buttonChannel = 0;
local playCC = 115;
local stopCC = 116;
local recordCC = 117;
local loopCC = 118;
local quantiseCC = 75;
local metronomeCC = 76;
local undoCC = 77;

-- Faders 1-9 in fader mode "Volume", absolute, channel 15.
local faderChannel = 15;
local firstFaderCC = 5;
local numFaders = 9;

-- Feature controls and reports, channel 6.
local featureChannel = 6;
local shiftCC = 63;
local faderModeCC = 31;
local faderPickupCC = 70;
local faderModeVolume = 1;

local dawModeChannel = 15;
local dawModeNote = 12;

-- Novation palette indexes.
local off = 0;
local white = 3;
local red = 5;
local green = 21;

------------------------------------- SHARED VARIABLES ----------------------------------------

local shift = false;

----------------------------------------- FUNCTIONS -------------------------------------------

local function setLed(cc, colour)
    launchkeyMk4.midiOut.SendMIDICC(buttonChannel, cc, colour, dawPort);
end

local function updatePlayLed()
    setLed(playCC, mpc.sequencer.Playing.value and green or off);
end

-- Record on the Launchkey is overdub, Shift + Record is record: the LED shows either.
local function isRecording()
    return mpc.sequencer.RecordState.value ~= 0 or mpc.sequencer.OverdubState.value ~= 0;
end

local function updateRecordLed()
    setLed(recordCC, isRecording() and red or off);
end

local function updateLoopLed()
    setLed(loopCC, mpc.sequencer.Loop.value and green or off);
end

local function updateMetronomeLed()
    setLed(metronomeCC, mpc.sequencer.MetronomeEnabled.value and white or off);
end

local function updateQuantiseLed()
    setLed(quantiseCC, mpc.sequencer.quantiser.Enabled.value and white or off);
end

local function updateAllLeds()
    updatePlayLed();
    updateRecordLed();
    updateLoopLed();
    updateMetronomeLed();
    updateQuantiseLed();
end

local function masterOut()
    local tracks = mpc.tracks.masterTracks;
    for i = 0, tracks.Count.value - 1 do
        if tracks[i].Name.value == "Master Out" then
            return tracks[i];
        end
    end
    return nil;
end

local function handleFader(index, value)
    local track;
    if index < numFaders - 1 then
        if index < mpc.tracks.normalTracks.Count.value then
            track = mpc.tracks.normalTracks[index];
        end
    else
        track = masterOut();
    end
    if track ~= nil then
        track.Volume.value = value / 127;
    end
end

local function handleButton(cc)
    local sequencer = mpc.sequencer;
    if cc == playCC then
        sequencer.TogglePlay();
    elseif cc == stopCC then
        -- Stop while stopped would move the playhead back to the start.
        if sequencer.Playing.value then
            sequencer.Stop();
        end
    elseif cc == recordCC then
        if isRecording() then
            sequencer.RecordOff();
        elseif shift then
            sequencer.Record();
        else
            sequencer.Overdub();
        end
    elseif cc == loopCC then
        sequencer.Loop.value = not sequencer.Loop.value;
    elseif cc == metronomeCC then
        sequencer.MetronomeEnabled.value = not sequencer.MetronomeEnabled.value;
    elseif cc == quantiseCC then
        sequencer.quantiser.Enabled.value = not sequencer.quantiser.Enabled.value;
    end
end

local buttonCCs = { playCC, stopCC, recordCC, loopCC, metronomeCC, quantiseCC };

local listened = {
    function() return mpc.sequencer.Playing end, updatePlayLed,
    function() return mpc.sequencer.RecordState end, updateRecordLed,
    function() return mpc.sequencer.OverdubState end, updateRecordLed,
    function() return mpc.sequencer.Loop end, updateLoopLed,
    function() return mpc.sequencer.MetronomeEnabled end, updateMetronomeLed,
    function() return mpc.sequencer.quantiser.Enabled end, updateQuantiseLed,
};

--------------------------- REQUIRED FUNCTIONS -------------------------
---------------------------- Called from MPC ---------------------------

function launchkeyMk4.HandleMIDINoteOn(channel, note, velocity)
end

function launchkeyMk4.HandleMIDINoteOff(channel, note, velocity)
end

function launchkeyMk4.HandleMIDICC(channel, cc, value)
    if channel == faderChannel then
        handleFader(cc - firstFaderCC, value);
    elseif channel == featureChannel and cc == shiftCC then
        shift = value > 0;
    elseif channel == buttonChannel and value > 0 then
        handleButton(cc);
    end
end

function launchkeyMk4.HandleMIDISysex(sysexChars)
end

function launchkeyMk4.HandleTimer()
end

function launchkeyMk4.OnLoad()
    shift = false;

    local midiOut = launchkeyMk4.midiOut;
    midiOut.SendMIDINoteOn(dawModeChannel, dawModeNote, 127, dawPort);
    -- Without this the faders wait for positions the script never sends.
    midiOut.SendMIDICC(featureChannel, faderPickupCC, 0, dawPort);
    midiOut.SendMIDICC(featureChannel, faderModeCC, faderModeVolume, dawPort);

    local script = launchkeyMk4.mappings.script;
    for _, cc in ipairs(buttonCCs) do
        script.AddCCToScript(buttonChannel, cc);
    end
    script.AddCCToScript(featureChannel, shiftCC);
    for i = 0, numFaders - 1 do
        script.AddCCToScript(faderChannel, firstFaderCC + i);
    end
    launchkeyMk4.mappings.controlSurface.AddCCToControl(buttonChannel, undoCC, "Undo");

    -- Listeners are not called on registration: the LEDs are set by hand below.
    for i = 1, #listened, 2 do
        listened[i]():listen(listened[i + 1], deviceName);
    end
    updateAllLeds();

    mpc.ui.ShowTUIFeedback("Launchkey MK4", "Script loaded");
end

function launchkeyMk4.OnUnload()
    for i = 1, #listened, 2 do
        listened[i]():stopListening(deviceName);
    end

    local script = launchkeyMk4.mappings.script;
    for _, cc in ipairs(buttonCCs) do
        script.RemoveCCToScript(buttonChannel, cc);
    end
    script.RemoveCCToScript(featureChannel, shiftCC);
    for i = 0, numFaders - 1 do
        script.RemoveCCToScript(faderChannel, firstFaderCC + i);
    end
    launchkeyMk4.mappings.controlSurface.RemoveCCToControl(buttonChannel, undoCC);

    for _, cc in ipairs(buttonCCs) do
        setLed(cc, off);
    end
    launchkeyMk4.midiOut.SendMIDINoteOn(dawModeChannel, dawModeNote, 0, dawPort);
end
