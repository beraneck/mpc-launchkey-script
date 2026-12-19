-----------------------------------------------------------------------------------------------
-- launchkeyMk4.lua
--
-- Novation Launchkey MK4 and Launchkey Mini MK4 in DAW mode: transport, faders and mutes by
-- banks of 8 tracks, the encoders and pads following the keyboard's own modes, and the
-- Launchkey screen. The Mini has no faders: the fader features do nothing there.
-- Channels are zero-based.
-----------------------------------------------------------------------------------------------

local deviceName = "launchkeyMk4";
local bankListenerId = deviceName .. "Bank";
local sendsListenerId = deviceName .. "Sends";
local dawPort = 0;                      -- first output line of the .ini

-- Channels.
local channels = {
    button = 0,                         -- buttons: 127 on press, 0 on release
    flash = 1,                          -- LED colour on this channel flashes
    pad = 0,                            -- pads in the keyboard's pad mode "DAW"
    drum = 9,                           -- pads in the pad mode "Drum", once taken over
    feature = 6,                        -- feature controls and reports
    touch = 14,                         -- "touch" of an encoder
    control = 15,                       -- faders and encoders
    dawMode = 15,
};

-- Buttons, on the button channel.
local buttonCCs = {
    play = 115,
    stop = 116,
    record = 117,
    loop = 118,
    quantise = 75,
    metronome = 76,
    undo = 77,
    trackPrevious = 103,
    trackNext = 102,
    -- Shift + Track < / >: the keyboard sends other CCs (seen on the 61; not in the guide).
    trackBankPrevious = 109,
    trackBankNext = 108,
    encoderUp = 51,
    encoderDown = 52,
    firstFaderButton = 37,              -- 8 buttons under the faders
    armSelect = 45,                     -- 9th button
    padsUp = 106,                       -- arrows left of the pads: pad bank or DAW pad mode
    padsDown = 107,
    sceneTop = 104,                     -- buttons right of the pads
    sceneBottom = 105,
};

-- Faders and encoders, on the control channel. In the encoder mode "Plugin" (with relative
-- output turned on) and "Transport" the encoders are relative, pivot 64; in "Mixer" and
-- "Sends" they are absolute on other CCs. Touch, on the touch channel: 127 at the start of a
-- turn or on Shift + turn.
local controlCCs = { firstFader = 5, firstEncoder = 85, firstAbsoluteEncoder = 21 };
local numFaders = 9;
local numEncoders = 8;
local numSends = 4;

-- Pads in the keyboard's pad mode "DAW": top row 96-103, bottom row 112-119. Colours: pad
-- channel static, + 1 flashing, + 2 pulsing. Pads in the pad mode "Drum", once the script
-- takes it over: notes 36-51, in the MPC pad order (two 4x2 blocks, bottom row first).
-- Colours on the drum channel and the two after it.
local noteNumbers = { firstTopPad = 96, firstBottomPad = 112, firstDrum = 36, dawMode = 12 };

-- Feature controls and reports, on the feature channel. The last three are set once at load:
-- relative encoders in Plugin, fader pickup, touch events.
local featureCCs = {
    shift = 63,
    faderMode = 31,
    padMode = 29,
    encoderMode = 30,
    drumTakeover = 84,
    encoderRelative = 69,
    faderPickup = 70,
    touchEvents = 71,
};
-- The guide gives 1 for the Drum layout, but in DAW mode the keyboard reports 15.
local padModes = { drum = 15, standaloneDrum = 1, daw = 2 };
local encoderModes = { mixer = 1, plugin = 2, sends = 4, transport = 5 };
local faderModeVolume = 1;

-- Product ID 0x14 for the full-size MK4, 0x13 for the Mini. The script does not know which
-- one is plugged in: it sends both, and each keyboard ignores the other's.
local sysexHeaders = {
    string.char(0x00, 0x20, 0x29, 0x02, 0x14),
    string.char(0x00, 0x20, 0x29, 0x02, 0x13),
};
local screens = { stationary = 0x20, temporary = 0x21 };
-- Names the keyboard shows for its modes (empty: its own name).
local modeNameTargets = { dawPads = 0x22, drumPads = 0x23, mixer = 0x24, plugin = 0x25 };

-- Novation palette indexes.
local colours = { off = 0, white = 3, red = 5, green = 21, blue = 41 };

-- MPC track colours to Novation palette indexes, taken from Akai's MPK script.
local mpcPalette = {
    { 0xFFFFFF, 2 }, { 0x00FF00, 87 }, { 0xFF0000, 5 }, { 0xFF6D17, 96 }, { 0xFF4400, 60 },
    { 0xFF8800, 84 }, { 0xECEC24, 12 }, { 0xFFD500, 13 }, { 0xE6FF00, 109 }, { 0xA2FF00, 73 },
    { 0x55FF00, 75 }, { 0x11FF00, 88 }, { 0x00FF33, 29 }, { 0x00FF80, 33 }, { 0x00FFC4, 32 },
    { 0x00F7FF, 90 }, { 0x00AAFF, 78 }, { 0x0066FF, 91 }, { 0xA2A9AD, 3 }, { 0x0022FF, 41 },
    { 0x5200FF, 45 }, { 0x6F00FF, 49 }, { 0xB200FF, 48 }, { 0xFF00FF, 53 }, { 0xFF00BB, 56 },
    { 0xFF0077, 57 }, { 0x29B574, 77 },
};

-- The MPC lays its 16 Q-Links out three ways, per screen or plugin tab ("Bank Direction" in
-- a plugin's Q-Links.json): by rows from the bottom (Q-Links 1-4 first), by rows from the top
-- (13-16 first) or by columns (13, 9, 5, 1 first, top to bottom). The script cannot tell which,
-- so the arrows beside the encoders step through six banks of 8, two for each layout.
local qlinksPerRow = 4;
local numRows = 4;
local numQLinkBanks = 6;

-- Stereo outputs of the MPC Live II, Master Out included.
local numHardwareOutputs = 4;

local numPadBanks = 8;                  -- A-H
local numScenes = 16;

local intervals = {
    timer = 30,
    -- Pad colours have no listener: they are read again at this interval.
    padPoll = 90,
    -- Q-Link values and volumes are read back after the MPC has applied the change.
    screenDelay = 30,
    -- A pop-up over the encoder overview gives way to it after this long without a new value
    -- or touch, instead of the keyboard's display timeout. The encoders send no release.
    popupHold = 600,
};

------------------------------------- SHARED VARIABLES ----------------------------------------

local shift = false;
local trackBank = 0;
local qlinkBank = 0;
local mixerPage = 0;                    -- encoders in Mixer: 0 volume, 1 pan
local encoderMode = encoderModes.plugin;
local keyboardPadMode = padModes.drum;
local dawPadMode = 1;
local padShown = {};                    -- pad note -> what it shows, to send changes only
local lastPadPoll = 0;
local boundSends = {};                  -- sends of the selected track, listened to
local syncEncoders;                     -- defined with the encoders, called on bank changes
local boundTracks = {};                 -- properties listened to for the current track bank
local pendingScreen = nil;              -- function showing the screen, and when
local pendingScreenSince = 0;
local shownText = nil;                  -- last text of show(), to bring it back without a blink
local popupShownSince = nil;            -- a pop-up covers the overview since then, or nil
local overviewDirty = false;            -- the encoders' targets changed: redraw at the next tick

----------------------------------------- FUNCTIONS -------------------------------------------

-- timer.Now() is truncated to 32 bits and turns negative for 25 days out of 50: a plain
-- difference with an earlier reading can stay negative.
local function elapsedSince(time)
    return (launchkeyMk4.timer.Now() - time) & 0xFFFFFFFF;
end

local function sendCC(channel, cc, value)
    launchkeyMk4.midiOut.SendMIDICC(channel, cc, value, dawPort);
end

local function setLed(cc, colour)
    sendCC(channels.button, cc, colour);
end

local function setLedFlash(cc, colour)
    sendCC(channels.button, cc, colours.off);
    sendCC(channels.flash, cc, colour);
end

local function sendSysexBody(body)
    for _, header in ipairs(sysexHeaders) do
        launchkeyMk4.midiOut.SendMIDISysex(header .. body, dawPort);
    end
end

local function sendSysex(...)
    sendSysexBody(string.char(...));
end

----------------------------------------- Screen ----------------------------------------------

local function screenText(target, line, text)
    local clean = string.gsub(string.sub(text or "", 1, 53), "[^\32-\126]", "?");
    sendSysexBody(string.char(0x06, target, line) .. clean);
end

-- Three lines on the temporary display, which fades after the keyboard's timeout; the same
-- text on the stationary display, which stays.
local function show(title, name, value)
    local text = table.concat({ tostring(title), tostring(name), tostring(value) }, "\n");
    -- In the encoder modes the stationary display holds the overview, drawn again when the
    -- pop-up closes.
    if encoderMode == encoderModes.plugin or encoderMode == encoderModes.mixer
        or encoderMode == encoderModes.sends or encoderMode == encoderModes.transport then
        popupShownSince = launchkeyMk4.timer.Now();
    end
    if text == shownText then
        -- Shift + turn sends a touch at every step: only keep the same text up.
        sendSysex(0x04, screens.temporary, 0x7F);
        return;
    end
    shownText = text;
    -- The stationary display takes the same text first, so that the overview does not show
    -- through while the temporary display is cancelled. Configure, write, then trigger.
    local function write(target)
        sendSysex(0x04, target, 0x02);
        screenText(target, 0, title);
        screenText(target, 1, name);
        screenText(target, 2, value);
        sendSysex(0x04, target, 0x7F);
    end
    write(screens.stationary);
    -- A temporary display already up does not refresh: cancel it first.
    sendSysex(0x04, screens.temporary, 0x00);
    write(screens.temporary);
end

local function showLater(fn)
    pendingScreen = fn;
    pendingScreenSince = launchkeyMk4.timer.Now();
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
    setLed(buttonCCs.play, mpc.sequencer.Playing.value and colours.green or colours.off);
end

-- Record on the Launchkey is overdub, Shift + Record is record: the LED shows either.
local function isRecording()
    return mpc.sequencer.RecordState.value ~= 0 or mpc.sequencer.OverdubState.value ~= 0;
end

local function updateRecordLed()
    setLed(buttonCCs.record, isRecording() and colours.red or colours.off);
end

local function updateLoopLed()
    setLed(buttonCCs.loop, mpc.sequencer.Loop.value and colours.green or colours.off);
end

local function updateMetronomeLed()
    setLed(buttonCCs.metronome, mpc.sequencer.MetronomeEnabled.value and colours.white or colours.off);
end

local function updateQuantiseLed()
    setLed(buttonCCs.quantise, mpc.sequencer.quantiser.Enabled.value and colours.white or colours.off);
end

local handleTransport;
do
    -- Two presses of Stop within this time stop all sound, as on the MPC.
    local doubleStopMs = 400;
    local lastStopAt = nil;

    function handleTransport(cc)
        local sequencer = mpc.sequencer;
        if cc == buttonCCs.play and shift then
            sequencer.PlayStart();
        elseif cc == buttonCCs.play then
            sequencer.TogglePlay();
        elseif cc == buttonCCs.stop then
            if lastStopAt ~= nil and elapsedSince(lastStopAt) < doubleStopMs then
                lastStopAt = nil;
                mpc.controlSurface.stop.DoublePress();
                show("Stop", "All sound", "");
                return;
            end
            lastStopAt = launchkeyMk4.timer.Now();
            -- Stop while stopped would move the playhead back to the start.
            if sequencer.Playing.value then
                sequencer.Stop();
            end
        elseif cc == buttonCCs.record then
            if isRecording() then
                sequencer.RecordOff();
            elseif shift then
                sequencer.Record();
            else
                sequencer.Overdub();
            end
        elseif cc == buttonCCs.loop then
            sequencer.Loop.value = not sequencer.Loop.value;
        elseif cc == buttonCCs.metronome then
            sequencer.MetronomeEnabled.value = not sequencer.MetronomeEnabled.value;
        elseif cc == buttonCCs.quantise then
            sequencer.quantiser.Enabled.value = not sequencer.quantiser.Enabled.value;
        end
    end
end

----------------------------------------- Tracks ----------------------------------------------

local function paletteIndex(argb)
    local r, g, b = (argb >> 16) & 0xFF, (argb >> 8) & 0xFF, argb & 0xFF;
    -- Match on the hue: dimmed colours, such as unlit MPC pads, scaled to full brightness.
    local top = math.max(r, g, b);
    if top > 0 then
        r, g, b = r * 255 // top, g * 255 // top, b * 255 // top;
    end
    -- Tracks without a colour, such as some outputs, would light as their nearest colour.
    if r + g + b == 0 then
        return colours.white;
    end
    local best, bestDistance = colours.white, math.huge;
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

local function numTrackBanks()
    return math.max(1, (mpc.tracks.normalTracks.Count.value + 7) // 8);
end

-- Returns and submixes in the MPC's order, then the outputs: the banks after the track banks.
-- Master Out is there too, although fader 9 drives it, so that the encoders reach it. The MPC
-- lists 16 stereo outputs whatever the hardware: only the first ones are real.
local function mixTracks()
    local tracks, list = mpc.tracks.masterTracks, {};
    for i = 0, tracks.Count.value - 1 do
        local kind = tracks[i].Type.value;
        if kind == "Send" or kind == "Submix" then
            table.insert(list, tracks[i]);
        end
    end
    local outputs = 0;
    for i = 0, tracks.Count.value - 1 do
        if tracks[i].Type.value == "Output" then
            outputs = outputs + 1;
            if outputs <= numHardwareOutputs then
                table.insert(list, tracks[i]);
            end
        end
    end
    return list;
end

local function numBanks()
    return numTrackBanks() + (#mixTracks() + 7) // 8;
end

local function isMixBank()
    return trackBank >= numTrackBanks();
end

local function bankTrack(i)
    if isMixBank() then
        return mixTracks()[(trackBank - numTrackBanks()) * 8 + i + 1];
    end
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

-- The selected return, submix or output, or nil. Past the normal tracks the selection index
-- runs on through the master tracks. The selected track's name is not up to date yet when the
-- index changes: the track is read from the index.
local function selectedMixTrack()
    local index = mpc.tracks.currentTrack.Index.value - mpc.tracks.normalTracks.Count.value;
    if index < 0 or index >= mpc.tracks.masterTracks.Count.value then
        return nil;
    end
    return mpc.tracks.masterTracks[index];
end

-- The buttons under the faders light in the track colour; a muted track flashes.
local function updateMuteLed(i)
    local track = bankTrack(i);
    local cc = buttonCCs.firstFaderButton + i;
    if track == nil then
        setLed(cc, colours.off);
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
    local colour = colours.green;
    if trackBank == 0 then
        colour = colours.white;
    elseif isMixBank() then
        colour = colours.blue;
    end
    setLed(buttonCCs.armSelect, colour);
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
            -- A volume or a pan changed on the MPC moves the encoder too.
            for _, property in ipairs({ track.Volume, track.Pan }) do
                property:listen(function()
                    if encoderMode == encoderModes.mixer then syncEncoders() end
                end, bankListenerId);
                table.insert(boundTracks, property);
            end
        end
    end
    updateTrackLeds();
    syncEncoders();
    overviewDirty = true;
end

local function showTrackBank()
    if isMixBank() then
        show("Faders", "Returns, submixes", "and outputs");
    else
        local first = trackBank * 8 + 1;
        show("Faders", string.format("Tracks %d-%d", first, first + 7), "");
    end
end

local function stepTrackBank(delta)
    trackBank = (trackBank + delta) % numBanks();
    bindTracks();
    showTrackBank();
end

local function onTrackCount()
    if trackBank >= numBanks() then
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
        if track == nil then
            return;
        elseif isMixBank() then
            local titles = { Send = "Return", Submix = "Submix", Output = "Output" };
            title = titles[track.Type.value];
        else
            title = string.format("Track %d", trackBank * 8 + index + 1);
        end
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
    local line = (qlinkBank % 2) * 2 + encoder // qlinksPerRow;
    local position = encoder % qlinksPerRow;
    if qlinkBank < 2 then
        return line * qlinksPerRow + position;
    elseif qlinkBank < 4 then
        return (numRows - 1 - line) * qlinksPerRow + position;
    end
    return (numRows - 1 - position) * qlinksPerRow + line;
end

-- Width of a bold line of the screen, in capitals: the font is proportional, so the other
-- characters count for less (estimates, set by eye on the keyboard).
local boldLineWidth = 13;

local function charWidth(c)
    if string.find(c, "[ il.,:;'!|]") then
        return 0.4;
    elseif string.find(c, "%l") then
        return 0.75;
    end
    return 1;
end

local wrapName;
do
    -- The longest start of text that fits on a bold line, cut at a space when it can be.
    local function fitLine(text)
        local width, last, space = 0, 0, nil;
        for k = 1, #text do
            local c = string.sub(text, k, k);
            width = width + charWidth(c);
            if width > boldLineWidth then
                break;
            end
            last = k;
            if c == " " then
                space = k;
            end
        end
        if last == #text then
            return text, "";
        elseif space ~= nil then
            return string.sub(text, 1, space - 1), string.sub(text, space + 1);
        end
        return string.sub(text, 1, last), string.sub(text, last + 1);
    end

    -- A name over two bold lines; what does not fit is dropped.
    function wrapName(name)
        local first, rest = fitLine(name);
        local second = fitLine(rest);
        return first, second;
    end
end

-- The number and the value on the light line, the name on the two bold ones.
local function showQLink(index)
    local qlink = mpc.controlSurface.qlinks[index];
    local first, second = wrapName(qlink.TargetName.value or "");
    show(string.format("Q-Link %d  %s", index + 1, qlink.ValueString.value or ""), first, second);
end

-- Relative value (pivot 64) to a signed step, without acceleration: Twist works on the 0-127
-- knob position and the MPC already speeds up fast turns, so a larger step made the Q-Links jump.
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
    setLed(buttonCCs.encoderUp, qlinkBank > 0 and colours.white or colours.off);
    setLed(buttonCCs.encoderDown, qlinkBank < numQLinkBanks - 1 and colours.white or colours.off);
end

local function selectedTrack()
    local index = mpc.tracks.currentTrack.Index.value;
    if index < mpc.tracks.normalTracks.Count.value then
        return mpc.tracks.normalTracks[index];
    end
    return nil;
end

local function returnName(n)
    local tracks, found = mpc.tracks.masterTracks, 0;
    for i = 0, tracks.Count.value - 1 do
        if tracks[i].Type.value == "Send" then
            found = found + 1;
            if found == n then
                return tracks[i].Name.value;
            end
        end
    end
    return string.format("Send %d", n);
end

------------------------------------ Encoder overview -----------------------------------------

-- In Plugin, Mixer and Sends the stationary display lists what the encoders drive (Q-Links,
-- tracks, returns), abbreviated; a touch or a turn shows one in full on the temporary display,
-- which fades back to the list.
-- Lua allows 200 locals in the main chunk: the overview keeps its helpers in a block.
local updateOverview, redrawOverview, unbindOverview, bindOverview;
do
    local overviewListenerId = deviceName .. "Overview";
    local boundNames = {};                  -- names of the bank's Q-Links, listened to
    local overviewShown = nil;              -- text on the stationary display, to send changes only

    local function textWidth(text)
        local width = 0;
        for k = 1, #text do
            width = width + charWidth(string.sub(text, k, k));
        end
        return width;
    end

    local function cutToWidth(text, width)
        local used = 0;
        for k = 1, #text do
            used = used + charWidth(string.sub(text, k, k));
            if used > width then
                return string.sub(text, 1, k - 1);
            end
        end
        return text;
    end

    -- Without spaces, then without vowels after the first letter, then cut. A short number at
    -- the end is kept whole, so that "Chorus I" and "Chorus II" or "PATCH 1" and "PATCH 2" stay
    -- apart; it is set aside before the vowels go, as a Roman I is one.
    local function abbreviate(name, width)
        if textWidth(name) <= width then
            return name;
        end
        local joined = (string.gsub(name, " ", ""));
        if textWidth(joined) <= width then
            return joined;
        end
        local head, tag = string.match(name, "^(.-)%s*(%d+)$");
        if head == nil then
            head, tag = string.match(name, "^(.-)%s+([IVX]+)$");
        end
        if head == nil or #tag > 3 then
            head, tag = name, "";
        end
        head = (string.gsub(head, " ", ""));
        local noVowels = string.sub(head, 1, 1) .. (string.gsub(string.sub(head, 2), "[aeiouAEIOU]", ""));
        return cutToWidth(noVowels, width - textWidth(tag)) .. tag;
    end

    -- A first word shared with another label of the line is dropped, again until no two labels
    -- share one ("VCF Env Polarity", "VCF Env" -> "Env Polarity", "Env" -> "Polarity", "Env"),
    -- down to its initial before a bare number ("Return 1" -> "R1"). A number left in front by
    -- a drop is set aside, so that the drops go on behind it, and comes back at the end, where
    -- abbreviate() keeps it ("OSC 1 Level", "OSC 2 Level" -> "Level 1", "Level 2"), unless all
    -- the labels share it ("Osc 2 EQ Freq", "Osc 2 EQ Gain" -> "Freq", "Gain"). A name that
    -- starts with a number keeps it there.
    local function dropSharedWords(names)
        local numbers = {};
        local changed = true;
        while changed do
            changed = false;
            local out = {};
            for i, name in ipairs(names) do
                local word, rest = string.match(name, "^(%S+)%s+(.+)$");
                out[i] = name;
                if word ~= nil and not string.match(word, "^%d+$") then
                    for j, other in ipairs(names) do
                        if j ~= i and string.match(other, "^(%S+)") == word then
                            local number, after = string.match(rest, "^(%d+)%s+(.+)$");
                            if number ~= nil and numbers[i] == nil then
                                numbers[i], rest = number, after;
                            elseif string.match(rest, "^%d+$") then
                                rest = string.sub(word, 1, 1) .. rest;
                            end
                            out[i] = rest;
                            changed = true;
                            break;
                        end
                    end
                end
            end
            names = out;
        end
        local shared = nil;
        for i, name in ipairs(names) do
            if name ~= "" then
                if numbers[i] == nil or (shared ~= nil and numbers[i] ~= shared) then
                    shared = false;
                    break;
                end
                shared = numbers[i];
            end
        end
        for i, name in ipairs(names) do
            if numbers[i] ~= nil and numbers[i] ~= shared then
                names[i] = name .. " " .. numbers[i];
            end
        end
        return names;
    end

    local function namesLine(names)
        names = dropSharedWords(names);
        local width = (boldLineWidth - (qlinksPerRow - 1) * charWidth(" ")) / qlinksPerRow;
        for i, name in ipairs(names) do
            names[i] = abbreviate((name == nil or name == "") and "-" or name, width);
        end
        return table.concat(names, " ");
    end

    -- The title and the names of the encoders' targets in the current mode, or a title and a
    -- message, or nil.
    local function overviewContent()
        local names = {};
        if encoderMode == encoderModes.plugin then
            local numQLinks = mpc.controlSurface.qlinks.GetNumQLinks();
            for encoder = 0, numEncoders - 1 do
                local index = qlinkIndex(encoder);
                table.insert(names, index < numQLinks and mpc.controlSurface.qlinks[index].TargetName.value or "");
            end
            return string.format("Q-Links %d/%d", qlinkBank + 1, numQLinkBanks), names;
        elseif encoderMode == encoderModes.mixer then
            for i = 0, numEncoders - 1 do
                local track = bankTrack(i);
                table.insert(names, track ~= nil and track.Name.value or "");
            end
            local page = mixerPage == 0 and "Volume" or "Pan";
            if isMixBank() then
                return page .. ": returns", names;
            end
            return string.format("%s %d-%d", page, trackBank * 8 + 1, trackBank * 8 + 8), names;
        elseif encoderMode == encoderModes.sends then
            local track = selectedTrack();
            if track == nil then
                -- Returns, submixes and outputs have no sends.
                return "Sends: " .. mpc.tracks.currentTrack.Name.value, nil, "No sends";
            end
            for n = 1, numSends do
                table.insert(names, returnName(n));
            end
            return "Sends: " .. track.Name.value, names;
        elseif encoderMode == encoderModes.transport then
            return "Transport", { "Beat", "Bar", "Event", "Grid", "Swing", "Count-in", "", "Tempo" };
        end
        return nil;
    end

    function updateOverview()
        overviewDirty = false;
        local title, names, message = overviewContent();
        local lines;
        if title == nil then
            lines = { "", "", "" };
        elseif names == nil then
            lines = { title, message, "" };
        else
            lines = { title, namesLine({ table.unpack(names, 1, qlinksPerRow) }),
                      #names > qlinksPerRow and namesLine({ table.unpack(names, qlinksPerRow + 1) }) or "" };
        end
        local text = table.concat(lines, "\n");
        if text == overviewShown then
            return;
        end
        overviewShown = text;
        -- Configure, write, then trigger: text alone does not refresh the display.
        sendSysex(0x04, screens.stationary, 0x02);
        for line = 0, 2 do
            screenText(screens.stationary, line, lines[line + 1]);
        end
        sendSysex(0x04, screens.stationary, 0x7F);
    end

    -- After a pop-up, which wrote over it.
    function redrawOverview()
        overviewShown = nil;
        updateOverview();
    end

    function unbindOverview()
        for _, property in ipairs(boundNames) do
            property:stopListening(overviewListenerId);
        end
        boundNames = {};
    end

    -- In Plugin, listens to the names of the bank's Q-Links: they change with the MPC screen or
    -- plugin tab. Track names are read again on bank and selection changes only.
    function bindOverview()
        unbindOverview();
        overviewShown = nil;
        overviewDirty = true;
        if encoderMode ~= encoderModes.plugin then
            return;
        end
        local numQLinks = mpc.controlSurface.qlinks.GetNumQLinks();
        for encoder = 0, numEncoders - 1 do
            local index = qlinkIndex(encoder);
            if index < numQLinks then
                local property = mpc.controlSurface.qlinks[index].TargetName;
                property:listen(function() overviewDirty = true end, overviewListenerId);
                table.insert(boundNames, property);
            end
        end
    end
end

local function setQLinkBank(bank)
    qlinkBank = bank;
    updateQLinkBankLeds();
    bindOverview();
    -- Rows and columns as the MPC numbers them (row 1: Q-Links 1-4), encoders 1-4 first.
    local layouts = { "Rows bottom-up", "Rows top-down", "Columns" };
    local first, second = qlinkIndex(0), qlinkIndex(4);
    local lines;
    if bank < 4 then
        lines = string.format("Rows %d-%d", first // qlinksPerRow + 1, second // qlinksPerRow + 1);
    else
        lines = string.format("Columns %d-%d", first % qlinksPerRow + 1, second % qlinksPerRow + 1);
    end
    show(string.format("Q-Links %d/%d", bank + 1, numQLinkBanks), layouts[bank // 2 + 1], lines);
end

----------------------------------------- Pan and sends ---------------------------------------

-- In the encoder mode "Mixer", the encoders drive the volume (page 1) or the pan (page 2) of
-- the 8 tracks of the bank, as in Novation's DAW integrations: the arrows beside the encoders
-- choose the page. In "Sends", encoders 1-4 drive the sends of the selected track, when it is a
-- normal track.

local function updateMixerPageLeds()
    setLed(buttonCCs.encoderUp, mixerPage == 1 and colours.white or colours.off);
    setLed(buttonCCs.encoderDown, mixerPage == 0 and colours.white or colours.off);
end

local function setMixerPage(page)
    mixerPage = page;
    updateMixerPageLeds();
    syncEncoders();
    overviewDirty = true;
    show("Mixer", page == 0 and "Volume" or "Pan", "");
end

local function sendProperty(track, n)
    if track == nil or n > numSends then
        return nil;
    end
    return track["Send" .. n];
end

-- The property an absolute encoder drives in the current mode, and its track.
local function encoderProperty(i)
    if encoderMode == encoderModes.mixer then
        local track = bankTrack(i);
        if track == nil then
            return nil;
        end
        return mixerPage == 0 and track.Volume or track.Pan, track;
    elseif encoderMode == encoderModes.sends then
        local track = selectedTrack();
        return sendProperty(track, i + 1), track;
    end
    return nil;
end

local function panText(pan)
    local percent = math.floor(math.abs(pan * 2 - 1) * 100 + 0.5);
    if percent == 0 then
        return "C";
    end
    return string.format("%s %d", pan < 0.5 and "L" or "R", percent);
end

local function showEncoder(i)
    local property, track = encoderProperty(i);
    if property == nil then
        return;
    elseif encoderMode == encoderModes.mixer and mixerPage == 0 then
        showVolume(track, "Volume");
    elseif encoderMode == encoderModes.mixer then
        show("Pan", track.Name.value, panText(property.value));
    else
        show(track.Name.value, returnName(i + 1),
            string.format("%d %%", math.floor(property.value * 100 + 0.5)));
    end
end

-- The encoders are absolute in these modes: the keyboard takes their positions from the
-- script, so that they do not jump on the first turn.
local function syncEncoder(i)
    local property = encoderProperty(i);
    local position = property ~= nil and math.floor(property.value * 127 + 0.5) or 0;
    sendCC(channels.control, controlCCs.firstAbsoluteEncoder + i, position);
end

-- The Mini ignores the request for relative encoders and stays absolute in Plugin mode: the
-- script keeps its encoders in the middle and reads each turn as a step from there.
local function centreEncoders()
    for i = 0, numEncoders - 1 do
        sendCC(channels.control, controlCCs.firstAbsoluteEncoder + i, 64);
    end
end

syncEncoders = function()
    if encoderMode == encoderModes.plugin then
        centreEncoders();
        return;
    elseif encoderMode ~= encoderModes.mixer and encoderMode ~= encoderModes.sends then
        return;
    end
    for i = 0, numEncoders - 1 do
        syncEncoder(i);
    end
end

local function unbindSends()
    for _, property in ipairs(boundSends) do
        property:stopListening(sendsListenerId);
    end
    boundSends = {};
end

-- Sends changed on the MPC move the encoders too: listeners on the selected track's sends,
-- rebound when the selection changes.
local function bindSends()
    unbindSends();
    local track = selectedTrack();
    for n = 1, numSends do
        local send = sendProperty(track, n);
        if send ~= nil then
            send:listen(function() syncEncoder(n - 1) end, sendsListenerId);
            table.insert(boundSends, send);
        end
    end
end

local function turnAbsoluteEncoder(i, value)
    if encoderMode == encoderModes.plugin then
        if value ~= 64 then
            turnEncoder(i, value);
            sendCC(channels.control, controlCCs.firstAbsoluteEncoder + i, 64);
        end
        return;
    end
    local property = encoderProperty(i);
    if property ~= nil then
        property.value = value / 127;
        showLater(function() showEncoder(i) end);
    end
end

---------------------------------------- Transport encoders -----------------------------------

-- In the encoder mode "Transport", close to Novation's DAW integrations: encoder 1 moves the
-- playhead by beats, 2 by bars, 3 from note to note, 4 and 5 set the quantise grid and swing,
-- 6 the count-in, 8 the tempo. The MPC offers no zoom, markers or settable loop points.
local transportEncoders = {};          -- turn(i, value), show(i)
do
    local ticksPerBeat = 960;
    local beatsPerBar = 4;                  -- the script cannot read the time signature
    local grids = { "1/4", "1/4T", "1/8", "1/8T", "1/16", "1/16T", "1/32", "1/32T", "1/64", "1/64T" };

    local function positionText()
        local ticks = mpc.sequencer.PlayheadPosition();
        local beats = ticks // ticksPerBeat;
        return string.format("%d.%d.%03d", beats // beatsPerBar + 1, beats % beatsPerBar + 1,
            ticks % ticksPerBeat);
    end

    local function gridIndex()
        local current = mpc.sequencer.quantiser.GetTimeDivision();
        for k, grid in ipairs(grids) do
            if grid == current then
                return k;
            end
        end
        return 5;
    end

    function transportEncoders.show(i)
        local sequencer = mpc.sequencer;
        if i <= 2 then
            show("Transport", "Position", positionText());
        elseif i == 3 then
            show("Transport", "Grid", sequencer.quantiser.GetTimeDivision());
        elseif i == 4 then
            show("Transport", "Swing", string.format("%g", sequencer.quantiser.GetSwing()));
        elseif i == 5 then
            local on = sequencer.GetCountInEnable();
            show("Transport", "Count-in", (on and on ~= 0) and "On" or "Off");
        elseif i == 7 then
            show("Transport", "Tempo", string.format("%.1f BPM", sequencer.GetBPM()));
        end
    end

    function transportEncoders.turn(i, value)
        local delta, sequencer = step(value), mpc.sequencer;
        if i <= 2 and sequencer.Playing.value then
            -- While playing, the jumps sent the playhead back near the start, and EventForward
            -- or EventBack froze the MPC.
            show("Transport", "Position", "Stop first");
            return;
        elseif i == 0 then
            sequencer.JumpByBeat(delta);
        elseif i == 1 then
            sequencer.JumpByBar(delta);
        elseif i == 2 then
            -- One event per message, however fast the turn.
            if delta > 0 then
                sequencer.EventForward();
            else
                sequencer.EventBack();
            end
        elseif i == 3 then
            sequencer.quantiser.SetTimeDivision(grids[math.max(1, math.min(#grids, gridIndex() + delta))]);
        elseif i == 4 then
            local quantiser = sequencer.quantiser;
            quantiser.SetSwing(math.max(0, math.min(100, quantiser.GetSwing() + delta)));
        elseif i == 5 then
            sequencer.SetCountInEnable(delta > 0);
        elseif i == 7 then
            sequencer.SetBPM(math.max(30, math.min(300, sequencer.GetBPM() + delta)));
        else
            return;
        end
        showLater(function() transportEncoders.show(i) end);
    end
end

local function setEncoderMode(mode)
    encoderMode = mode;
    if mode == encoderModes.sends then
        bindSends();
    else
        unbindSends();
    end
    if mode == encoderModes.plugin then
        updateQLinkBankLeds();
    elseif mode == encoderModes.mixer then
        updateMixerPageLeds();
    else
        setLed(buttonCCs.encoderUp, colours.off);
        setLed(buttonCCs.encoderDown, colours.off);
    end
    bindOverview();
    syncEncoders();
end

-- The bank of the faders and encoders follows the selected track when it leaves the bank, as
-- in Novation's Ableton integration; the Mini has no other way to change banks. The outputs
-- left out of the banks leave it where it is.
local function selectedTrackBank()
    local index = mpc.tracks.currentTrack.Index.value;
    if index < mpc.tracks.normalTracks.Count.value then
        return index // 8;
    end
    local selected = selectedMixTrack();
    if selected == nil then
        return nil;
    end
    for k, track in ipairs(mixTracks()) do
        if track.Name.value == selected.Name.value then
            return numTrackBanks() + (k - 1) // 8;
        end
    end
    return nil;
end

local function onSelectedTrack()
    showLater(showCurrentTrack);
    overviewDirty = true;
    local bank = selectedTrackBank();
    if bank ~= nil and bank ~= trackBank then
        trackBank = bank;
        bindTracks();
    end
    if encoderMode == encoderModes.sends then
        bindSends();
        syncEncoders();
    end
end

----------------------------------------- Pads ------------------------------------------------

-- The keyboard's pad mode "Drum" plays the MPC pads. In its pad mode "DAW", the arrows left
-- of the pads choose between the script's own modes.
local dawPadModes = { tracks = 1, muteSolo = 2, clips = 3, scenes = 4 };
local dawPadModeNames = { "Tracks", "Mute/Solo", "Clip launch", "Scenes" };

local function dawPadNotes()
    local notes = {};
    for i = 0, 7 do
        table.insert(notes, noteNumbers.firstTopPad + i);
        table.insert(notes, noteNumbers.firstBottomPad + i);
    end
    return notes;
end

-- Column 0-7 and row 0 (top) or 1 (bottom) of a DAW pad note.
local function padPosition(note)
    if note >= noteNumbers.firstTopPad and note < noteNumbers.firstTopPad + 8 then
        return note - noteNumbers.firstTopPad, 0;
    elseif note >= noteNumbers.firstBottomPad and note < noteNumbers.firstBottomPad + 8 then
        return note - noteNumbers.firstBottomPad, 1;
    end
    return nil;
end

local function padNote(column, row)
    return (row == 0 and noteNumbers.firstTopPad or noteNumbers.firstBottomPad) + column;
end

-- 8-bit colour channel to the pad's 7-bit level. Mid levels look too bright on the LEDs and
-- the colours pale: a gamma curve keeps them closer to the MPC's.
local padGamma = 3.0;

local function ledLevel(channel)
    return math.floor(127 * ((channel & 0xFF) / 255) ^ padGamma + 0.5);
end

-- What a pad shows: "off", an RGB colour (static), or a palette colour that flashes or
-- pulses. Only changes are sent. Drum pads take their colours on channels 9 to 11.
local function showPad(note, look, argb, drum)
    local key = look .. ":" .. tostring(argb);
    if padShown[note] == key then
        return;
    end
    padShown[note] = key;
    local midiOut = launchkeyMk4.midiOut;
    local channel = drum and channels.drum or channels.pad;
    if look == "off" then
        midiOut.SendMIDINoteOn(channel, note, 0, dawPort);
    elseif look == "rgb" and drum then
        -- The Drum mode takes no RGB message: nearest palette colour.
        midiOut.SendMIDINoteOn(channel, note, paletteIndex(argb), dawPort);
    elseif look == "rgb" then
        -- No palette note before it: the MPC sends notes after SysEx, and it would win.
        sendSysex(0x01, 0x43, note, ledLevel(argb >> 16), ledLevel(argb >> 8), ledLevel(argb));
    elseif look == "flash" then
        midiOut.SendMIDINoteOn(channel, note, 0, dawPort);
        midiOut.SendMIDINoteOn(channel + 1, note, paletteIndex(argb), dawPort);
    elseif look == "pulse" then
        midiOut.SendMIDINoteOn(channel + 2, note, paletteIndex(argb), dawPort);
    end
end

local function showMpcPads()
    local pads = mpc.controlSurface.pads;
    for index = 0, 15 do
        local colour = pads[index].Colour.value & 0xFFFFFF;
        showPad(noteNumbers.firstDrum + index, colour == 0 and "off" or "rgb", colour, true);
    end
end

local redArgb = 0xFF0000;
local whiteArgb = 0xFFFFFF;
local yellowArgb = 0xFFD500;

local function dimmed(argb)
    return (((argb >> 16) & 0xFF) // 4 << 16) | (((argb >> 8) & 0xFF) // 4 << 8) | ((argb & 0xFF) // 4);
end

local clipLooks = {
    [2] = "rgb",                        -- ready
    [3] = "flash",                      -- will play
    [4] = "pulse",                      -- playing
    [5] = "flash",                      -- will stop playing
};

local function showClipState(note, state, argb)
    local look, colour = clipLooks[state], argb & 0xFFFFFF;
    if state >= 6 then
        -- recording and overdubbing in red, flashing while pending
        look = (state == 7 or state == 10) and "pulse" or "flash";
        colour = redArgb;
    end
    showPad(note, look or "off", colour);
end

local function showClips()
    local aperture = launchkeyMk4.clipMatrixAperture;
    for column = 0, 7 do
        for row = 0, 1 do
            local clip = aperture.clipProperties[column][row];
            showClipState(padNote(column, row), clip.State.value, clip.Colour.value);
        end
    end
end

-- Scenes 1-8 on the top row, 9-16 on the bottom one, from the top of the MPC's clip matrix
-- view.
local function sceneNote(scene)
    return padNote(scene % 8, scene // 8);
end

local function showScenes()
    local aperture = launchkeyMk4.clipMatrixAperture;
    for scene = 0, numScenes - 1 do
        local properties = aperture.sceneProperties[scene];
        showClipState(sceneNote(scene), properties.State.value, properties.Colour.value);
    end
end

-- Clips and scenes have listeners, as in Akai's MPK scripts: in Clip launch and Scenes the
-- pads are redrawn on a change instead of being read again at every poll.
local clipListeners = { dirty = false, bound = {} };
do
    local listenerId = deviceName .. "Clips";

    function clipListeners.bind()
        clipListeners.unbind();
        local aperture = launchkeyMk4.clipMatrixAperture;
        local properties = {};
        for column = 0, 7 do
            for row = 0, 1 do
                table.insert(properties, aperture.clipProperties[column][row]);
            end
        end
        for scene = 0, numScenes - 1 do
            table.insert(properties, aperture.sceneProperties[scene]);
        end
        for _, cell in ipairs(properties) do
            for _, property in ipairs({ cell.State, cell.Colour }) do
                property:listen(function() clipListeners.dirty = true end, listenerId);
                table.insert(clipListeners.bound, property);
            end
        end
    end

    function clipListeners.unbind()
        for _, property in ipairs(clipListeners.bound) do
            property:stopListening(listenerId);
        end
        clipListeners.bound = {};
    end
end

-- Top row: mute, flashing when muted. Bottom row: solo, dim when off, pulsing yellow when on.
-- The tracks of the fader bank, returns and submixes included.
local function showMuteSolo()
    for column = 0, 7 do
        local track = bankTrack(column);
        if track == nil then
            showPad(padNote(column, 0), "off");
            showPad(padNote(column, 1), "off");
        else
            local colour = track.Colour.value & 0xFFFFFF;
            if colour == 0 then
                colour = whiteArgb;
            end
            showPad(padNote(column, 0), track.Mute.value and "flash" or "rgb", colour);
            if track.Solo.value then
                showPad(padNote(column, 1), "pulse", yellowArgb);
            else
                showPad(padNote(column, 1), "rgb", dimmed(colour));
            end
        end
    end
end

-- Top row: select the tracks of the fader bank, white when selected. Bottom row: rec arm,
-- flashing red when armed.
local function showTracks()
    local selected = mpc.tracks.currentTrack.Index.value;
    local selectedMix = selectedMixTrack();
    for column = 0, 7 do
        local track = bankTrack(column);
        if track == nil then
            showPad(padNote(column, 0), "off");
            showPad(padNote(column, 1), "off");
        elseif isMixBank() then
            -- Returns, submixes and outputs: select only, they cannot be armed.
            local colour = track.Colour.value & 0xFFFFFF;
            local isSelected = selectedMix ~= nil and selectedMix.Name.value == track.Name.value;
            showPad(padNote(column, 0), "rgb", isSelected and whiteArgb or (colour == 0 and dimmed(whiteArgb) or colour));
            showPad(padNote(column, 1), "off");
        else
            local colour = track.Colour.value & 0xFFFFFF;
            local isSelected = trackBank * 8 + column == selected;
            showPad(padNote(column, 0), "rgb", isSelected and whiteArgb or colour);
            if track.RecArm.value then
                showPad(padNote(column, 1), "flash", redArgb);
            else
                showPad(padNote(column, 1), "rgb", colour);
            end
        end
    end
end

local function showPads()
    if keyboardPadMode == padModes.drum then
        showMpcPads();
    elseif keyboardPadMode ~= padModes.daw then
        return;
    elseif dawPadMode == dawPadModes.clips then
        showClips();
    elseif dawPadMode == dawPadModes.scenes then
        showScenes();
    elseif dawPadMode == dawPadModes.muteSolo then
        showMuteSolo();
    else
        showTracks();
    end
end

local function unmapPads()
    local pads, script = launchkeyMk4.mappings.pads, launchkeyMk4.mappings.script;
    for index = 0, 15 do
        pads.RemoveNoteToMpcPad(channels.drum, noteNumbers.firstDrum + index);
    end
    for _, note in ipairs(dawPadNotes()) do
        script.RemoveNoteToScript(channels.pad, note);
    end
end

local function mapPads()
    unmapPads();
    if keyboardPadMode == padModes.drum then
        for index = 0, 15 do
            launchkeyMk4.mappings.pads.AddNoteToMpcPad(channels.drum, noteNumbers.firstDrum + index, index);
        end
    elseif keyboardPadMode == padModes.daw then
        for _, note in ipairs(dawPadNotes()) do
            launchkeyMk4.mappings.script.AddNoteToScript(channels.pad, note);
        end
    end
end

local function showModeNames()
    screenText(modeNameTargets.drumPads, 0, "MPC Pads");
    screenText(modeNameTargets.dawPads, 0, dawPadModeNames[dawPadMode]);
    screenText(modeNameTargets.mixer, 0, "Mixer");
    screenText(modeNameTargets.plugin, 0, "Q-Links");
end

local function updatePadArrowLeds()
    if keyboardPadMode == padModes.daw then
        setLed(buttonCCs.padsUp, colours.white);
        setLed(buttonCCs.padsDown, colours.white);
    elseif keyboardPadMode == padModes.drum then
        local bank = mpc.controlSurface.pads.CurrentBank.value;
        setLed(buttonCCs.padsUp, bank > 0 and colours.white or colours.off);
        setLed(buttonCCs.padsDown, bank < numPadBanks - 1 and colours.white or colours.off);
    else
        setLed(buttonCCs.padsUp, colours.off);
        setLed(buttonCCs.padsDown, colours.off);
    end
end

local function refreshPads()
    updatePadArrowLeds();
    padShown = {};
    showPads();
end

-- The pads play the MPC pads of the bank selected on the MPC; the arrows change it.
local function stepPadBank(delta)
    local pads = mpc.controlSurface.pads;
    local bank = math.max(0, math.min(numPadBanks - 1, pads.CurrentBank.value + delta));
    pads.CurrentBank.value = bank;
    updatePadArrowLeds();
    show("Pads", string.format("Bank %s", string.char(65 + bank)), "");
end

local function setKeyboardPadMode(mode)
    if mode == padModes.standaloneDrum then
        mode = padModes.drum;
    elseif mode ~= padModes.drum and mode ~= padModes.daw then
        print(string.format("launchkeyMk4: pad mode %d", mode));
    end
    keyboardPadMode = mode;
    mapPads();
    refreshPads();
end

local function setDawPadMode(mode)
    dawPadMode = (mode - 1) % #dawPadModeNames + 1;
    showModeNames();
    refreshPads();
    show("Pads", dawPadModeNames[dawPadMode], "");
end

local function pressPad(note)
    local column, row = padPosition(note);
    if column == nil then
        return;
    end
    if dawPadMode == dawPadModes.clips then
        launchkeyMk4.clipMatrixAperture.TriggerClip(column, row);
    elseif dawPadMode == dawPadModes.scenes then
        launchkeyMk4.clipMatrixAperture.TriggerRow(row * 8 + column);
    elseif dawPadMode == dawPadModes.muteSolo then
        local track = bankTrack(column);
        if track == nil then
            return;
        elseif row == 0 then
            track.Mute.value = not track.Mute.value;
            show("Mute", track.Name.value, track.Mute.value and "On" or "Off");
        else
            track.Solo.value = not track.Solo.value;
            show("Solo", track.Name.value, track.Solo.value and "On" or "Off");
        end
    else
        local track = bankTrack(column);
        if track == nil then
            return;
        elseif row == 0 then
            mpc.tracks.SetCurrentTrack(track.Name.value);
        elseif isMixBank() then
            return;
        else
            track.RecArm.value = not track.RecArm.value;
            show("Rec arm", track.Name.value, track.RecArm.value and "On" or "Off");
        end
    end
end

local function pollPads()
    if keyboardPadMode == padModes.daw
            and (dawPadMode == dawPadModes.clips or dawPadMode == dawPadModes.scenes) then
        if clipListeners.dirty then
            clipListeners.dirty = false;
            showPads();
        end
        return;
    end
    if elapsedSince(lastPadPoll) >= intervals.padPoll then
        lastPadPoll = launchkeyMk4.timer.Now();
        showPads();
    end
end

----------------------------------------- Routing ---------------------------------------------

local transportCCs = { buttonCCs.play, buttonCCs.stop, buttonCCs.record, buttonCCs.loop,
                       buttonCCs.metronome, buttonCCs.quantise };

local function handleButton(cc)
    if cc >= buttonCCs.firstFaderButton and cc < buttonCCs.firstFaderButton + 8 then
        toggleMute(cc - buttonCCs.firstFaderButton);
    elseif cc == buttonCCs.armSelect then
        stepTrackBank(1);
    elseif cc == buttonCCs.trackBankPrevious then
        -- The bank of the faders and encoders, as in Novation's integrations.
        stepTrackBank(-1);
    elseif cc == buttonCCs.trackBankNext then
        stepTrackBank(1);
    elseif cc == buttonCCs.trackPrevious then
        mpc.tracks.currentTrack.Previous();
    elseif cc == buttonCCs.trackNext then
        mpc.tracks.currentTrack.Next();
    elseif (cc == buttonCCs.padsUp or cc == buttonCCs.padsDown) and keyboardPadMode == padModes.daw then
        setDawPadMode(dawPadMode + (cc == buttonCCs.padsUp and -1 or 1));
    elseif (cc == buttonCCs.padsUp or cc == buttonCCs.padsDown) and keyboardPadMode == padModes.drum then
        stepPadBank(cc == buttonCCs.padsUp and -1 or 1);
    elseif (cc == buttonCCs.sceneTop or cc == buttonCCs.sceneBottom) and keyboardPadMode == padModes.daw
            and dawPadMode == dawPadModes.clips then
        launchkeyMk4.clipMatrixAperture.TriggerRow(cc == buttonCCs.sceneTop and 0 or 1);
    elseif cc == buttonCCs.encoderUp and encoderMode == encoderModes.plugin then
        setQLinkBank(math.max(qlinkBank - 1, 0));
    elseif cc == buttonCCs.encoderDown and encoderMode == encoderModes.plugin then
        setQLinkBank(math.min(qlinkBank + 1, numQLinkBanks - 1));
    elseif cc == buttonCCs.encoderUp and encoderMode == encoderModes.mixer then
        setMixerPage(0);
    elseif cc == buttonCCs.encoderDown and encoderMode == encoderModes.mixer then
        setMixerPage(1);
    else
        handleTransport(cc);
    end
end

local function handleFeature(cc, value)
    if cc == featureCCs.shift then
        shift = value > 0;
        if shift then
            muteKeyboardDisplays();
        end
    elseif cc == featureCCs.faderMode then
        if value == faderModeVolume then
            muteKeyboardDisplays();
            updateTrackLeds();
        end
    elseif cc == featureCCs.encoderMode then
        setEncoderMode(value);
    elseif cc == featureCCs.padMode then
        setKeyboardPadMode(value);
    else
        print(string.format("launchkeyMk4: feature CC %d = %d", cc, value));
    end
end

local function scriptCCs()
    local ccs = {};
    local function add(channel, cc) table.insert(ccs, { channel, cc }) end
    for _, cc in ipairs(transportCCs) do
        add(channels.button, cc);
    end
    for _, cc in ipairs({ buttonCCs.trackPrevious, buttonCCs.trackNext,
                          buttonCCs.trackBankPrevious, buttonCCs.trackBankNext,
                          buttonCCs.encoderUp, buttonCCs.encoderDown, buttonCCs.armSelect,
                          buttonCCs.padsUp, buttonCCs.padsDown, buttonCCs.sceneTop, buttonCCs.sceneBottom }) do
        add(channels.button, cc);
    end
    for i = 0, 7 do
        add(channels.button, buttonCCs.firstFaderButton + i);
    end
    -- Every CC of the control and feature channels: the unknown ones are logged, to learn
    -- what the keyboard sends in its other modes.
    for cc = 0, 127 do
        add(channels.control, cc);
        add(channels.feature, cc);
    end
    for i = 0, numEncoders - 1 do
        add(channels.touch, controlCCs.firstEncoder + i);
        add(channels.touch, controlCCs.firstAbsoluteEncoder + i);
    end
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
    function() return mpc.tracks.masterTracks.Count end, onTrackCount,
    function() return mpc.tracks.currentTrack.Index end, onSelectedTrack,
    function() return mpc.controlSurface.pads.CurrentBank end, function() updatePadArrowLeds() end,
};

--------------------------- REQUIRED FUNCTIONS -------------------------
---------------------------- Called from MPC ---------------------------

function launchkeyMk4.HandleMIDINoteOn(channel, note, velocity)
    if velocity > 0 then
        pressPad(note);
    end
end

function launchkeyMk4.HandleMIDINoteOff(channel, note, velocity)
end

function launchkeyMk4.HandleMIDICC(channel, cc, value)
    if channel == channels.control then
        if cc >= controlCCs.firstEncoder and cc < controlCCs.firstEncoder + numEncoders then
            if value == 64 then
                return;
            elseif encoderMode == encoderModes.plugin then
                turnEncoder(cc - controlCCs.firstEncoder, value);
            elseif encoderMode == encoderModes.transport then
                transportEncoders.turn(cc - controlCCs.firstEncoder, value);
            end
        elseif cc >= controlCCs.firstAbsoluteEncoder and cc < controlCCs.firstAbsoluteEncoder + numEncoders then
            turnAbsoluteEncoder(cc - controlCCs.firstAbsoluteEncoder, value);
        elseif cc >= controlCCs.firstFader and cc < controlCCs.firstFader + numFaders then
            handleFader(cc - controlCCs.firstFader, value);
        else
            print(string.format("launchkeyMk4: control CC %d = %d", cc, value));
        end
    elseif channel == channels.touch then
        if value ~= 127 then
            return;
        elseif encoderMode == encoderModes.plugin then
            -- CC 85-92 on the full-size MK4, CC 21-28 on the Mini.
            local first = cc >= controlCCs.firstEncoder and controlCCs.firstEncoder or controlCCs.firstAbsoluteEncoder;
            local index = qlinkIndex(cc - first);
            showLater(function() showQLink(index) end);
        elseif encoderMode == encoderModes.transport then
            if cc >= controlCCs.firstEncoder and cc < controlCCs.firstEncoder + numEncoders then
                local i = cc - controlCCs.firstEncoder;
                showLater(function() transportEncoders.show(i) end);
            end
        elseif cc >= controlCCs.firstAbsoluteEncoder and cc < controlCCs.firstAbsoluteEncoder + numEncoders then
            local i = cc - controlCCs.firstAbsoluteEncoder;
            showLater(function() showEncoder(i) end);
        end
    elseif channel == channels.feature then
        handleFeature(cc, value);
    elseif channel == channels.button and value > 0 then
        handleButton(cc);
    end
end

function launchkeyMk4.HandleMIDISysex(sysexChars)
end

-- Calls into MPC while a popup is open can crash it (open-mpc/mpc-controllers,
-- docs/limitations.md): the next tick catches up.
local function popupOpen()
    local popup = mpc.engineMode.GetCurrentPopup();
    return popup ~= "No Popup";
end

function launchkeyMk4.HandleTimer()
    if popupOpen() then
        return;
    end
    pollPads();
    if overviewDirty and popupShownSince == nil then
        updateOverview();
    end
    if pendingScreen ~= nil and elapsedSince(pendingScreenSince) >= intervals.screenDelay then
        local fn = pendingScreen;
        pendingScreen = nil;
        fn();
    end
    if popupShownSince ~= nil and elapsedSince(popupShownSince) >= intervals.popupHold then
        popupShownSince = nil;
        sendSysex(0x04, screens.temporary, 0x00);
        shownText = nil;
        redrawOverview();
    end
end

function launchkeyMk4.OnLoad()
    shift = false;
    trackBank = 0;
    qlinkBank = 0;
    mixerPage = 0;
    encoderMode = encoderModes.plugin;
    keyboardPadMode = padModes.drum;
    dawPadMode = dawPadModes.tracks;
    boundSends = {};
    padShown = {};
    lastPadPoll = 0;
    boundTracks = {};
    pendingScreen = nil;
    shownText = nil;
    popupShownSince = nil;

    launchkeyMk4.midiOut.SendMIDINoteOn(channels.dawMode, noteNumbers.dawMode, 127, dawPort);
    sendCC(channels.feature, featureCCs.encoderRelative, 127);
    -- Without this the faders wait for positions the script never sends.
    sendCC(channels.feature, featureCCs.faderPickup, 0);
    sendCC(channels.feature, featureCCs.touchEvents, 127);
    sendCC(channels.feature, featureCCs.faderMode, faderModeVolume);
    -- The script takes over the Drum pad mode, so that the pads play the MPC pads directly.
    sendCC(channels.feature, featureCCs.drumTakeover, 1);
    sendCC(channels.feature, featureCCs.padMode, padModes.daw);
    sendCC(channels.feature, featureCCs.encoderMode, encoderModes.plugin);
    centreEncoders();
    muteKeyboardDisplays();
    showModeNames();

    local script = launchkeyMk4.mappings.script;
    for _, m in ipairs(scriptCCs()) do
        script.AddCCToScript(m[1], m[2]);
    end
    launchkeyMk4.mappings.controlSurface.AddCCToControl(channels.button, buttonCCs.undo, "Undo");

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
    trackBank = selectedTrackBank() or 0;
    bindTracks();
    bindOverview();

    local aperture = launchkeyMk4.clipMatrixAperture;
    aperture.SetColumns(8);
    -- Show() crashes MPC sooner or later, more often after the aperture shrank: the aperture
    -- is never drawn on the MPC screen, and keeps the rows the Scenes need.
    aperture.SetRows(numScenes);
    clipListeners.bind();
    setKeyboardPadMode(padModes.daw);

    launchkeyMk4.timer.Start(intervals.timer);
    show("MPC", "Launchkey MK4", "Script loaded");
end

function launchkeyMk4.OnUnload()
    launchkeyMk4.timer.Stop();
    unbindTracks();
    unbindSends();
    unbindOverview();
    for i = 1, #listened, 2 do
        listened[i]():stopListening(deviceName);
    end

    local script = launchkeyMk4.mappings.script;
    for _, m in ipairs(scriptCCs()) do
        script.RemoveCCToScript(m[1], m[2]);
    end
    launchkeyMk4.mappings.controlSurface.RemoveCCToControl(channels.button, buttonCCs.undo);
    unmapPads();
    clipListeners.unbind();
    for _, note in ipairs(dawPadNotes()) do
        launchkeyMk4.midiOut.SendMIDINoteOn(channels.pad, note, 0, dawPort);
    end
    for _, target in pairs(modeNameTargets) do
        screenText(target, 0, "");
    end
    sendCC(channels.feature, featureCCs.drumTakeover, 0);

    for _, m in ipairs(scriptCCs()) do
        if m[1] == channels.button then
            setLed(m[2], colours.off);
        end
    end
    launchkeyMk4.midiOut.SendMIDINoteOn(channels.dawMode, noteNumbers.dawMode, 0, dawPort);
end
