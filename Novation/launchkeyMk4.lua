-----------------------------------------------------------------------------------------------
-- launchkeyMk4.lua
--
-- Novation Launchkey MK4 in DAW mode: transport, faders and mutes by banks of 8 tracks,
-- Q-Links on the encoders, track selection, and the Launchkey screen.
-- Channels are zero-based.
-----------------------------------------------------------------------------------------------

local deviceName = "launchkeyMk4";
local bankListenerId = deviceName .. "Bank";
local dawPort = 0;                      -- first output line of the .ini

-- Buttons, channel 0: 127 on press, 0 on release.
local buttonChannel = 0;
local flashChannel = 1;                 -- LED colour on this channel flashes
local playCC = 115;
local stopCC = 116;
local recordCC = 117;
local loopCC = 118;
local quantiseCC = 75;
local metronomeCC = 76;
local undoCC = 77;
local trackPreviousCC = 103;
local trackNextCC = 102;
local encoderUpCC = 51;
local encoderDownCC = 52;
local firstFaderButtonCC = 37;          -- 8 buttons under the faders
local armSelectCC = 45;                 -- 9th button

-- Faders and encoders, channel 15. Encoders are relative, pivot 64.
local controlChannel = 15;
local firstFaderCC = 5;
local numFaders = 9;
local firstEncoderCC = 85;
local numEncoders = 8;

-- "Touch" of an encoder, channel 14: 127 at the start of a turn or on Shift + turn.
local touchChannel = 14;

-- Feature controls and reports, channel 6.
local featureChannel = 6;
local shiftCC = 63;
local faderModeCC = 31;
local encoderRelativeCC = 69;
local faderPickupCC = 70;
local touchEventsCC = 71;
local faderModeVolume = 1;

local dawModeChannel = 15;
local dawModeNote = 12;

local sysexHeader = string.char(0x00, 0x20, 0x29, 0x02, 0x14);
local screenStationary = 0x20;
local screenTemporary = 0x21;

-- Novation palette indexes.
local off = 0;
local white = 3;
local red = 5;
local green = 21;

-- MPC track colours to Novation palette indexes, taken from Akai's MPK script.
local mpcPalette = {
    { 0xFFFFFF, 2 }, { 0x00FF00, 87 }, { 0xFF0000, 5 }, { 0xFF6D17, 96 }, { 0xFF4400, 60 },
    { 0xFF8800, 84 }, { 0xECEC24, 12 }, { 0xFFD500, 13 }, { 0xE6FF00, 109 }, { 0xA2FF00, 73 },
    { 0x55FF00, 75 }, { 0x11FF00, 88 }, { 0x00FF33, 29 }, { 0x00FF80, 33 }, { 0x00FFC4, 32 },
    { 0x00F7FF, 90 }, { 0x00AAFF, 78 }, { 0x0066FF, 91 }, { 0xA2A9AD, 3 }, { 0x0022FF, 41 },
    { 0x5200FF, 45 }, { 0x6F00FF, 49 }, { 0xB200FF, 48 }, { 0xFF00FF, 53 }, { 0xFF00BB, 56 },
    { 0xFF0077, 57 }, { 0x29B574, 77 },
};

-- The MPC numbers its Q-Link grid from the bottom row up. The encoders follow it from the
-- top: encoders 1-4 on the top row, 5-8 on the next; the down arrow moves to rows 3 and 4.
local qlinksPerRow = 4;
local numRows = 4;

local timerIntervalMs = 30;
-- Q-Link values and volumes are read back after the MPC has applied the change.
local screenDelayMs = 30;

------------------------------------- SHARED VARIABLES ----------------------------------------

local shift = false;
local trackBank = 0;
local qlinkBank = 0;
local boundTracks = {};                 -- properties listened to for the current track bank
local pendingScreen = nil;              -- function showing the screen, and when
local pendingScreenAt = 0;

----------------------------------------- FUNCTIONS -------------------------------------------

local function sendCC(channel, cc, value)
    launchkeyMk4.midiOut.SendMIDICC(channel, cc, value, dawPort);
end

local function setLed(cc, colour)
    sendCC(buttonChannel, cc, colour);
end

local function setLedFlash(cc, colour)
    sendCC(buttonChannel, cc, off);
    sendCC(flashChannel, cc, colour);
end

local function sendSysex(...)
    launchkeyMk4.midiOut.SendMIDISysex(sysexHeader .. string.char(...), dawPort);
end

----------------------------------------- Screen ----------------------------------------------

local function screenText(target, line, text)
    local clean = string.gsub(string.sub(text or "", 1, 53), "[^\32-\126]", "?");
    launchkeyMk4.midiOut.SendMIDISysex(
        sysexHeader .. string.char(0x06, target, line) .. clean, dawPort);
end

-- Three lines on the temporary display, which fades after the keyboard's timeout; the same
-- text on the stationary display, which stays.
local function show(title, name, value)
    -- A temporary display already up does not refresh: cancel it first.
    sendSysex(0x04, screenTemporary, 0x00);
    for _, target in ipairs({ screenStationary, screenTemporary }) do
        sendSysex(0x04, target, 0x02);
        screenText(target, 0, title);
        screenText(target, 1, name);
        screenText(target, 2, value);
    end
    sendSysex(0x04, screenTemporary, 0x7F);
end

local function showLater(fn)
    pendingScreen = fn;
    pendingScreenAt = launchkeyMk4.timer.Now() + screenDelayMs;
end

-- The keyboard's own displays for faders and encoders: "show on change" off, the script
-- writes the screen. The keyboard restores them on mode changes.
local function muteKeyboardDisplays()
    for target = 0x05, 0x0D do
        sendSysex(0x04, target, 0x04);
    end
    for target = 0x15, 0x1C do
        sendSysex(0x04, target, 0x04);
    end
end

local function decibels(db)
    if db <= -100 then
        return "-inf dB";
    end
    return string.format("%+.1f dB", db);
end

----------------------------------------- Transport -------------------------------------------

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

local function handleTransport(cc)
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

----------------------------------------- Tracks ----------------------------------------------

local function paletteIndex(argb)
    local r, g, b = (argb >> 16) & 0xFF, (argb >> 8) & 0xFF, argb & 0xFF;
    local best, bestDistance = white, math.huge;
    for _, entry in ipairs(mpcPalette) do
        local c = entry[1];
        local dr, dg, db = ((c >> 16) & 0xFF) - r, ((c >> 8) & 0xFF) - g, (c & 0xFF) - b;
        local distance = dr * dr + dg * dg + db * db;
        if distance < bestDistance then
            best, bestDistance = entry[2], distance;
        end
    end
    return best;
end

local function bankTrack(i)
    local index = trackBank * 8 + i;
    if index < mpc.tracks.normalTracks.Count.value then
        return mpc.tracks.normalTracks[index];
    end
    return nil;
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

local function numTrackBanks()
    return math.max(1, (mpc.tracks.normalTracks.Count.value + 7) // 8);
end

-- The buttons under the faders light in the track colour; a muted track flashes.
local function updateMuteLed(i)
    local track = bankTrack(i);
    local cc = firstFaderButtonCC + i;
    if track == nil then
        setLed(cc, off);
    elseif track.Mute.value then
        setLedFlash(cc, paletteIndex(track.Colour.value));
    else
        setLed(cc, paletteIndex(track.Colour.value));
    end
end

local function updateTrackLeds()
    for i = 0, 7 do
        updateMuteLed(i);
    end
    setLed(armSelectCC, trackBank == 0 and white or green);
end

local function unbindTracks()
    for _, property in ipairs(boundTracks) do
        property:stopListening(bankListenerId);
    end
    boundTracks = {};
end

-- Listeners follow the tracks of the current bank: rebound when the bank or the number of
-- tracks changes.
local function bindTracks()
    unbindTracks();
    for i = 0, 7 do
        local track = bankTrack(i);
        if track ~= nil then
            for _, property in ipairs({ track.Mute, track.Colour }) do
                property:listen(function() updateMuteLed(i) end, bankListenerId);
                table.insert(boundTracks, property);
            end
        end
    end
    updateTrackLeds();
end

local function showTrackBank()
    local first = trackBank * 8 + 1;
    show("Faders", string.format("Tracks %d-%d", first, first + 7), "");
end

local function nextTrackBank()
    trackBank = (trackBank + 1) % numTrackBanks();
    bindTracks();
    showTrackBank();
end

local function onTrackCount()
    if trackBank >= numTrackBanks() then
        trackBank = 0;
    end
    bindTracks();
end

local function toggleMute(i)
    local track = bankTrack(i);
    if track ~= nil then
        track.Mute.value = not track.Mute.value;
    end
end

local function showVolume(track, title)
    show(title, track.Name.value, decibels(track.VolumeDB.value));
end

local function handleFader(index, value)
    local track, title;
    if index < numFaders - 1 then
        track = bankTrack(index);
        title = string.format("Track %d", trackBank * 8 + index + 1);
    else
        track = masterOut();
        title = "Master";
    end
    if track ~= nil then
        track.Volume.value = value / 127;
        showLater(function() showVolume(track, title) end);
    end
end

local function showCurrentTrack()
    local track = mpc.tracks.currentTrack;
    show("Track", track.Name.value, track.PluginPresetName.value);
end

----------------------------------------- Q-Links ---------------------------------------------

local function qlinkIndex(encoder)
    local rowFromTop = qlinkBank * 2 + encoder // qlinksPerRow;
    return (numRows - 1 - rowFromTop) * qlinksPerRow + encoder % qlinksPerRow;
end

local function showQLink(index)
    local qlink = mpc.controlSurface.qlinks[index];
    show(string.format("Q-Link %d", index + 1), qlink.TargetName.value, qlink.ValueString.value);
end

-- Relative value (pivot 64) to a signed step. Twist works on the 0-127 knob position: the
-- bridge's acceleration, made for the MPK's smaller steps, made the Q-Links jump.
local function step(value)
    return value - 64;
end

local function turnEncoder(encoder, value)
    local index = qlinkIndex(encoder);
    if index >= mpc.controlSurface.qlinks.GetNumQLinks() then
        return;
    end
    mpc.controlSurface.qlinks[index].Twist(step(value), false);
    showLater(function() showQLink(index) end);
end

local function updateQLinkBankLeds()
    setLed(encoderUpCC, qlinkBank == 1 and white or off);
    setLed(encoderDownCC, qlinkBank == 0 and white or off);
end

local function setQLinkBank(bank)
    qlinkBank = bank;
    updateQLinkBankLeds();
    local row = bank * 2 + 1;
    show("Q-Links", string.format("Enc 1-4: row %d", row), string.format("Enc 5-8: row %d", row + 1));
end

----------------------------------------- Routing ---------------------------------------------

local transportCCs = { playCC, stopCC, recordCC, loopCC, metronomeCC, quantiseCC };

local function handleButton(cc)
    if cc >= firstFaderButtonCC and cc < firstFaderButtonCC + 8 then
        toggleMute(cc - firstFaderButtonCC);
    elseif cc == armSelectCC then
        nextTrackBank();
    elseif cc == trackPreviousCC then
        mpc.tracks.currentTrack.Previous();
    elseif cc == trackNextCC then
        mpc.tracks.currentTrack.Next();
    elseif cc == encoderUpCC then
        setQLinkBank(0);
    elseif cc == encoderDownCC then
        setQLinkBank(1);
    else
        handleTransport(cc);
    end
end

local function handleFeature(cc, value)
    if cc == shiftCC then
        shift = value > 0;
        if shift then
            muteKeyboardDisplays();
        end
    elseif cc == faderModeCC and value == faderModeVolume then
        muteKeyboardDisplays();
        updateTrackLeds();
    end
end

local function scriptCCs()
    local ccs = {};
    local function add(channel, cc) table.insert(ccs, { channel, cc }) end
    for _, cc in ipairs(transportCCs) do
        add(buttonChannel, cc);
    end
    for _, cc in ipairs({ trackPreviousCC, trackNextCC, encoderUpCC, encoderDownCC, armSelectCC }) do
        add(buttonChannel, cc);
    end
    for i = 0, 7 do
        add(buttonChannel, firstFaderButtonCC + i);
    end
    for i = 0, numFaders - 1 do
        add(controlChannel, firstFaderCC + i);
    end
    for i = 0, numEncoders - 1 do
        add(controlChannel, firstEncoderCC + i);
        add(touchChannel, firstEncoderCC + i);
    end
    add(featureChannel, shiftCC);
    add(featureChannel, faderModeCC);
    return ccs;
end

local listened = {
    function() return mpc.sequencer.Playing end, updatePlayLed,
    function() return mpc.sequencer.RecordState end, updateRecordLed,
    function() return mpc.sequencer.OverdubState end, updateRecordLed,
    function() return mpc.sequencer.Loop end, updateLoopLed,
    function() return mpc.sequencer.MetronomeEnabled end, updateMetronomeLed,
    function() return mpc.sequencer.quantiser.Enabled end, updateQuantiseLed,
    function() return mpc.tracks.normalTracks.Count end, onTrackCount,
    function() return mpc.tracks.currentTrack.Index end, function() showLater(showCurrentTrack) end,
};

--------------------------- REQUIRED FUNCTIONS -------------------------
---------------------------- Called from MPC ---------------------------

function launchkeyMk4.HandleMIDINoteOn(channel, note, velocity)
end

function launchkeyMk4.HandleMIDINoteOff(channel, note, velocity)
end

function launchkeyMk4.HandleMIDICC(channel, cc, value)
    if channel == controlChannel then
        if cc >= firstEncoderCC and cc < firstEncoderCC + numEncoders then
            if value ~= 64 then
                turnEncoder(cc - firstEncoderCC, value);
            end
        else
            handleFader(cc - firstFaderCC, value);
        end
    elseif channel == touchChannel then
        if value == 127 then
            local index = qlinkIndex(cc - firstEncoderCC);
            showLater(function() showQLink(index) end);
        end
    elseif channel == featureChannel then
        handleFeature(cc, value);
    elseif channel == buttonChannel and value > 0 then
        handleButton(cc);
    end
end

function launchkeyMk4.HandleMIDISysex(sysexChars)
end

function launchkeyMk4.HandleTimer()
    if pendingScreen ~= nil and launchkeyMk4.timer.Now() - pendingScreenAt >= 0 then
        local fn = pendingScreen;
        pendingScreen = nil;
        fn();
    end
end

function launchkeyMk4.OnLoad()
    shift = false;
    trackBank = 0;
    qlinkBank = 0;
    boundTracks = {};
    pendingScreen = nil;

    launchkeyMk4.midiOut.SendMIDINoteOn(dawModeChannel, dawModeNote, 127, dawPort);
    sendCC(featureChannel, encoderRelativeCC, 127);
    -- Without this the faders wait for positions the script never sends.
    sendCC(featureChannel, faderPickupCC, 0);
    sendCC(featureChannel, touchEventsCC, 127);
    sendCC(featureChannel, faderModeCC, faderModeVolume);
    muteKeyboardDisplays();

    local script = launchkeyMk4.mappings.script;
    for _, m in ipairs(scriptCCs()) do
        script.AddCCToScript(m[1], m[2]);
    end
    launchkeyMk4.mappings.controlSurface.AddCCToControl(buttonChannel, undoCC, "Undo");

    -- Listeners are not called on registration: the LEDs are set by hand below.
    for i = 1, #listened, 2 do
        listened[i]():listen(listened[i + 1], deviceName);
    end
    updatePlayLed();
    updateRecordLed();
    updateLoopLed();
    updateMetronomeLed();
    updateQuantiseLed();
    updateQLinkBankLeds();
    bindTracks();

    launchkeyMk4.timer.Start(timerIntervalMs);
    show("MPC", "Launchkey MK4", "Script loaded");
end

function launchkeyMk4.OnUnload()
    launchkeyMk4.timer.Stop();
    unbindTracks();
    for i = 1, #listened, 2 do
        listened[i]():stopListening(deviceName);
    end

    local script = launchkeyMk4.mappings.script;
    for _, m in ipairs(scriptCCs()) do
        script.RemoveCCToScript(m[1], m[2]);
    end
    launchkeyMk4.mappings.controlSurface.RemoveCCToControl(buttonChannel, undoCC);

    for _, m in ipairs(scriptCCs()) do
        if m[1] == buttonChannel then
            setLed(m[2], off);
        end
    end
    launchkeyMk4.midiOut.SendMIDINoteOn(dawModeChannel, dawModeNote, 0, dawPort);
end
