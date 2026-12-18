-----------------------------------------------------------------------------------------------
-- launchkeyMiniMk4.lua
--
-- Novation Launchkey Mini MK4 in DAW mode, derived from launchkeyMk4.lua: transport, encoders
-- (as relative steps, see turnAbsoluteEncoder), pads and the Launchkey screen. The Mini has no
-- faders, so the fader and mute features of the 61 do nothing here.
-- Channels are zero-based.
-----------------------------------------------------------------------------------------------

local deviceName = "launchkeyMiniMk4";
local bankListenerId = deviceName .. "Bank";
local sendsListenerId = deviceName .. "Sends";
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

-- Faders and encoders, channel 15. In the encoder mode "Plugin" (with relative output
-- turned on) and "Transport" the encoders are relative, pivot 64; in "Mixer" and "Sends"
-- they are absolute on other CCs.
local controlChannel = 15;
local firstFaderCC = 5;
local numFaders = 9;
local firstEncoderCC = 85;
local numEncoders = 8;
local firstAbsoluteEncoderCC = 21;
local numSends = 4;

-- Pads in the keyboard's pad mode "DAW", notes on channel 0: top row 96-103, bottom row
-- 112-119. Colours: channel 0 static, 1 flashing, 2 pulsing.
local padChannel = 0;
local firstTopPadNote = 96;
local firstBottomPadNote = 112;
local padsUpCC = 106;                   -- arrows left of the pads: pad bank or DAW pad mode
local padsDownCC = 107;
local sceneTopCC = 104;                 -- buttons right of the pads
local sceneBottomCC = 105;
-- Pads in the pad mode "Drum", once the script takes it over: notes 36-51 on channel 9, in
-- the MPC pad order (two 4x2 blocks, bottom row first). Colours on channels 9 to 11.
local drumChannel = 9;
local firstDrumNote = 36;

-- "Touch" of an encoder, channel 14: 127 at the start of a turn or on Shift + turn.
local touchChannel = 14;

-- Feature controls and reports, channel 6.
local featureChannel = 6;
local shiftCC = 63;
local faderModeCC = 31;
local padModeCC = 29;
local encoderModeCC = 30;
local drumTakeoverCC = 84;
-- The guide gives 1 for the Drum layout, but in DAW mode the keyboard reports 15.
local padModeDrum = 15;
local padModeStandaloneDrum = 1;
local padModeDaw = 2;
-- The pad mode the keyboard is put in when the script loads: padModeDrum or padModeDaw.
local startPadMode = padModeDaw;
local encoderModeMixer = 1;
local encoderModePlugin = 2;
local encoderModeSends = 4;
local encoderRelativeCC = 69;
local faderPickupCC = 70;
local touchEventsCC = 71;
local faderModeVolume = 1;

local dawModeChannel = 15;
local dawModeNote = 12;

-- The Mini MK4 uses product ID 0x13 (the full-size MK4: 0x14).
local sysexHeader = string.char(0x00, 0x20, 0x29, 0x02, 0x13);
local screenStationary = 0x20;
local screenTemporary = 0x21;
-- Names the keyboard shows for its modes (empty: its own name).
local modeNameTargets = { dawPads = 0x22, drumPads = 0x23, mixer = 0x24, plugin = 0x25 };

-- Novation palette indexes.
local off = 0;
local white = 3;
local red = 5;
local green = 21;
local blue = 41;

-- MPC track colours to Novation palette indexes, taken from Akai's MPK script.
local mpcPalette = {
    { 0xFFFFFF, 2 }, { 0x00FF00, 87 }, { 0xFF0000, 5 }, { 0xFF6D17, 96 }, { 0xFF4400, 60 },
    { 0xFF8800, 84 }, { 0xECEC24, 12 }, { 0xFFD500, 13 }, { 0xE6FF00, 109 }, { 0xA2FF00, 73 },
    { 0x55FF00, 75 }, { 0x11FF00, 88 }, { 0x00FF33, 29 }, { 0x00FF80, 33 }, { 0x00FFC4, 32 },
    { 0x00F7FF, 90 }, { 0x00AAFF, 78 }, { 0x0066FF, 91 }, { 0xA2A9AD, 3 }, { 0x0022FF, 41 },
    { 0x5200FF, 45 }, { 0x6F00FF, 49 }, { 0xB200FF, 48 }, { 0xFF00FF, 53 }, { 0xFF00BB, 56 },
    { 0xFF0077, 57 }, { 0x29B574, 77 },
};

-- The 16 Q-Links of the MPC are 4 pages of 4 knobs: page 1 is Q-Links 12, 8, 4, 0, page 2 is
-- 13, 9, 5, 1, page 3 is 14, 10, 6, 2 and page 4 is 15, 11, 7, 3 (the order of the MPC screen).
-- Encoders 1-4 drive one page and encoders 5-8 the next; the down arrow moves to pages 3 and 4.
local qlinksPerRow = 4;
local numRows = 4;

-- Stereo outputs of the MPC Live II, Master Out included.
local numHardwareOutputs = 4;

local numPadBanks = 8;                  -- A-H
local numScenes = 16;

local timerIntervalMs = 30;
-- Pad and clip colours have no listener: they are read again at this interval.
local padPollMs = 90;
-- Q-Link values and volumes are read back after the MPC has applied the change.
local screenDelayMs = 30;

------------------------------------- SHARED VARIABLES ----------------------------------------

local shift = false;
local trackBank = 0;
local qlinkBank = 0;
local encoderMode = encoderModePlugin;
local keyboardPadMode = padModeDrum;
local dawPadMode = 1;
local padShown = {};                    -- pad note -> what it shows, to send changes only
local lastPadPoll = 0;
local boundSends = {};                  -- sends of the selected track, listened to
local syncEncoders;                     -- defined with the encoders, called on bank changes
local boundTracks = {};                 -- properties listened to for the current track bank
local pendingScreen = nil;              -- function showing the screen, and when
local pendingScreenSince = 0;
local overviewPolled = 0;
local temporaryShownAt = nil;          -- when the single Q-Link went up, to hide it early
local overviewShown = nil;              -- Q-Link list on the stationary display, to send changes only

----------------------------------------- FUNCTIONS -------------------------------------------

-- timer.Now() is truncated to 32 bits and turns negative for 25 days out of 50: a plain
-- difference with an earlier reading can stay negative.
local function elapsedSince(time)
    return (launchkeyMiniMk4.timer.Now() - time) & 0xFFFFFFFF;
end

local function sendCC(channel, cc, value)
    launchkeyMiniMk4.midiOut.SendMIDICC(channel, cc, value, dawPort);
end

local function setLed(cc, colour)
    sendCC(buttonChannel, cc, colour);
end

local function setLedFlash(cc, colour)
    sendCC(buttonChannel, cc, off);
    sendCC(flashChannel, cc, colour);
end

local function sendSysex(...)
    launchkeyMiniMk4.midiOut.SendMIDISysex(sysexHeader .. string.char(...), dawPort);
end

----------------------------------------- Screen ----------------------------------------------

local function screenText(target, line, text)
    local clean = string.gsub(string.sub(text or "", 1, 53), "[^\32-\126]", "?");
    launchkeyMiniMk4.midiOut.SendMIDISysex(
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
    overviewShown = nil;
end

-- Q-Link mode: the stationary display always lists the 8 labels of the rows the encoders drive;
-- the temporary display (a turn or a touch) shows one Q-Link and fades back to the list.
-- How long the single Q-Link stays up after the last turn or touch (the keyboard's own timeout
-- is longer and cannot be set from the script).
local temporaryStayMs = 1000;
local overviewWidth = 14;               -- bold lines of the Mini screen: a little under 15 capitals

local function showTemporary(title, name, value)
    sendSysex(0x04, screenTemporary, 0x00);
    sendSysex(0x04, screenTemporary, 0x02);
    screenText(screenTemporary, 0, title);
    screenText(screenTemporary, 1, name);
    screenText(screenTemporary, 2, value);
    sendSysex(0x04, screenTemporary, 0x7F);
    temporaryShownAt = launchkeyMiniMk4.timer.Now();
end

local function showLater(fn)
    pendingScreen = fn;
    pendingScreenSince = launchkeyMiniMk4.timer.Now();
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
    -- Match on the hue: dimmed colours, such as unlit MPC pads, scaled to full brightness.
    local top = math.max(r, g, b);
    if top > 0 then
        r, g, b = r * 255 // top, g * 255 // top, b * 255 // top;
    end
    -- Tracks without a colour, such as some outputs, would light as their nearest colour.
    if r + g + b == 0 then
        return white;
    end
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

local function numTrackBanks()
    return math.max(1, (mpc.tracks.normalTracks.Count.value + 7) // 8);
end

-- Returns and submixes in the MPC's order, then the outputs but Master Out, which stays on
-- fader 9: the banks after the track banks. The MPC lists 16 stereo outputs whatever the
-- hardware: only the first ones are real.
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
            if outputs <= numHardwareOutputs and tracks[i].Name.value ~= "Master Out" then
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
    local colour = green;
    if trackBank == 0 then
        colour = white;
    elseif isMixBank() then
        colour = blue;
    end
    setLed(armSelectCC, colour);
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
            -- A pan changed on the MPC moves the encoder too.
            track.Pan:listen(function()
                if encoderMode == encoderModeMixer then syncEncoders() end
            end, bankListenerId);
            table.insert(boundTracks, track.Pan);
        end
    end
    updateTrackLeds();
    syncEncoders();
end

local function showTrackBank()
    if isMixBank() then
        show("Faders", "Returns, submixes", "and outputs");
    else
        local first = trackBank * 8 + 1;
        show("Faders", string.format("Tracks %d-%d", first, first + 7), "");
    end
end

local function nextTrackBank()
    trackBank = (trackBank + 1) % numBanks();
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
    local page = qlinkBank * 2 + encoder // qlinksPerRow;
    return (numRows - 1 - encoder % qlinksPerRow) * qlinksPerRow + page;
end

local function showQLink(index)
    local qlink = mpc.controlSurface.qlinks[index];
    showTemporary(string.format("Q-Link %d", index + 1), qlink.TargetName.value, qlink.ValueString.value);
end

local function overviewName(encoder)
    local index = qlinkIndex(encoder);
    if index >= mpc.controlSurface.qlinks.GetNumQLinks() then
        return "-";
    end
    local name = mpc.controlSurface.qlinks[index].TargetName.value;
    if name == nil or name == "" then
        name = "-";
    end
    return name;
end

-- "alternate": two labels per line, the screen swapping between encoders 1-4 and 5-8;
-- "compact": all 8 labels at once, about 3 letters each.
local overviewStyle = "compact";
local overviewHalfMs = 2500;

-- A first word that another label of the line starts with too is dropped ("VCF Freq", "VCF Res"
-- -> "Freq", "Res"), as long as the label keeps something.
local function stripSharedWord(names)
    local out = {};
    for i, name in ipairs(names) do
        out[i] = name;
    end
    local changed = true;
    while changed do
        changed = false;
        for i = 1, #out do
            local word, rest = string.match(out[i], "^(%S+)%s+(.+)$");
            if word ~= nil then
                for j = 1, #out do
                    if j ~= i and (out[j] == word or string.match(out[j], "^(%S+)") == word) then
                        out[i] = rest;
                        changed = true;
                        break;
                    end
                end
            end
        end
    end
    return out;
end

-- A name cut to width: without spaces, then without vowels, then cut; a short tag at the end
-- ("Chorus II", "PATCH 1") is kept.
local function shortenName(name, width)
    if #name <= width then
        return name;
    end
    local head, tail = string.match(name, "^(.-)%s+(%S%S?)$");
    if head ~= nil and width > #tail + 1 then
        return string.sub((string.gsub(head, " ", "")), 1, width - #tail) .. tail;
    end
    local joined = string.gsub(name, " ", "");
    if #joined <= width then
        return joined;
    end
    local noVowels = string.sub(joined, 1, 1) .. string.gsub(string.sub(joined, 2), "[aeiou]", "");
    if #noVowels <= width then
        return noVowels;
    end
    return string.sub(joined, 1, width);
end

local function pairLine(a, b)
    local total = overviewWidth - 2;
    local half = total // 2;
    local wa;
    if #a <= half then
        wa = #a;
    elseif #b <= half then
        wa = total - #b;
    else
        wa = half;
    end
    local wb = math.min(#b, total - wa);
    return shortenName(a, wa) .. "  " .. shortenName(b, wb);
end

-- Four labels on one line, about 3 letters each: a shared first word is dropped first.
local function compactLine(names)
    names = stripSharedWord(names);
    local total = overviewWidth - (#names - 1);
    local widths, used = {}, 0;
    for i, name in ipairs(names) do
        widths[i] = math.min(#name, 3);
        used = used + widths[i];
    end
    while used > total do
        local k = 1;
        for i = 2, #widths do
            if #names[i] > #names[k] then k = i end
        end
        widths[k] = widths[k] - 1;
        used = used - 1;
    end
    while used < total do
        local k, unmet = nil, 0;
        for i = 1, #widths do
            if #names[i] - widths[i] > unmet then k, unmet = i, #names[i] - widths[i] end
        end
        if k == nil then break end
        widths[k] = widths[k] + 1;
        used = used + 1;
    end
    local out = {};
    for i, name in ipairs(names) do
        out[i] = shortenName(name, widths[i]);
    end
    return table.concat(out, " ");
end

local function updateOverview()
    if encoderMode ~= encoderModePlugin then
        return;
    end
    local names = {};
    for e = 0, 7 do
        table.insert(names, overviewName(e));
    end
    local row = qlinkBank * 2 + 1;
    local lines;
    if overviewStyle == "alternate" then
        local second = (launchkeyMiniMk4.timer.Now() // overviewHalfMs) % 2;
        local part = stripSharedWord({ table.unpack(names, second * 4 + 1, second * 4 + 4) });
        lines = {
            string.format("Enc %d-%d  Pg %d", second * 4 + 1, second * 4 + 4, row + second),
            pairLine(part[1], part[2]),
            pairLine(part[3], part[4]),
        };
    else
        -- Line 1 of the screen is light, lines 2 and 3 bold: the labels get the bold ones.
        lines = { string.format("Pages %d-%d", row, row + 1),
                  compactLine({ table.unpack(names, 1, 4) }), compactLine({ table.unpack(names, 5, 8) }) };
    end
    local text = table.concat(lines, "\n");
    if text == overviewShown then
        return;
    end
    overviewShown = text;
    sendSysex(0x04, screenStationary, 0x02);
    for line = 0, 2 do
        screenText(screenStationary, line, lines[line + 1]);
    end
    sendSysex(0x04, screenStationary, 0x7F);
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
    setLed(encoderUpCC, qlinkBank == 1 and white or off);
    setLed(encoderDownCC, qlinkBank == 0 and white or off);
end

local function setQLinkBank(bank)
    qlinkBank = bank;
    updateQLinkBankLeds();
    local row = bank * 2 + 1;
    overviewShown = nil;
    updateOverview();
    showTemporary("Q-Links", string.format("Enc 1-4: page %d", row), string.format("Enc 5-8: page %d", row + 1));
end

----------------------------------------- Pan and sends ---------------------------------------

-- In the encoder mode "Mixer", the encoders drive the pan of the 8 tracks of the fader bank;
-- in "Sends", encoders 1-4 drive the sends of the selected track, when it is a normal track.

local function selectedTrack()
    local index = mpc.tracks.currentTrack.Index.value;
    if index < mpc.tracks.normalTracks.Count.value then
        return mpc.tracks.normalTracks[index];
    end
    return nil;
end

local function sendProperty(track, n)
    if track == nil or n > numSends then
        return nil;
    end
    return track["Send" .. n];
end

-- The property an absolute encoder drives in the current mode, and its track.
local function encoderProperty(i)
    if encoderMode == encoderModeMixer then
        local track = bankTrack(i);
        return track ~= nil and track.Pan or nil, track;
    elseif encoderMode == encoderModeSends then
        local track = selectedTrack();
        return sendProperty(track, i + 1), track;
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
    elseif encoderMode == encoderModeMixer then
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
    sendCC(controlChannel, firstAbsoluteEncoderCC + i, position);
end

syncEncoders = function()
    if encoderMode ~= encoderModeMixer and encoderMode ~= encoderModeSends then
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

local encoderCentred = {};
local function turnAbsoluteEncoder(i, value)
    if encoderMode == encoderModePlugin then
        if not encoderCentred[i] then
            encoderCentred[i] = true;
            sendCC(controlChannel, firstAbsoluteEncoderCC + i, 64);
            return;
        end
        -- Launchkey Mini: the keyboard keeps sending absolute positions. Turn them into relative
        -- steps around 64 and put the encoder back to the middle.
        if value ~= 64 then
            turnEncoder(i, 64 + (value - 64));
            sendCC(controlChannel, firstAbsoluteEncoderCC + i, 64);
        end
        return;
    end
    local property = encoderProperty(i);
    if property ~= nil then
        property.value = value / 127;
        showLater(function() showEncoder(i) end);
    end
end

local function setEncoderMode(mode)
    encoderMode = mode;
    overviewShown = nil;
    if mode == encoderModeSends then
        bindSends();
    else
        unbindSends();
    end
    if mode == encoderModePlugin then
        updateQLinkBankLeds();
    else
        setLed(encoderUpCC, off);
        setLed(encoderDownCC, off);
    end
    syncEncoders();
end

local function onSelectedTrack()
    showLater(showCurrentTrack);
    if encoderMode == encoderModeSends then
        bindSends();
        syncEncoders();
    end
end

----------------------------------------- Pads ------------------------------------------------

-- The keyboard's pad mode "Drum" plays the MPC pads. In its pad mode "DAW", the arrows left
-- of the pads choose between the script's own modes.
local dawPadModeTracks, dawPadModeMuteSolo, dawPadModeClips, dawPadModeScenes = 1, 2, 3, 4;
local dawPadModeNames = { "Tracks", "Mute/Solo", "Clip launch", "Scenes" };

local function dawPadNotes()
    local notes = {};
    for i = 0, 7 do
        table.insert(notes, firstTopPadNote + i);
        table.insert(notes, firstBottomPadNote + i);
    end
    return notes;
end

-- Column 0-7 and row 0 (top) or 1 (bottom) of a DAW pad note.
local function padPosition(note)
    if note >= firstTopPadNote and note < firstTopPadNote + 8 then
        return note - firstTopPadNote, 0;
    elseif note >= firstBottomPadNote and note < firstBottomPadNote + 8 then
        return note - firstBottomPadNote, 1;
    end
    return nil;
end

local function padNote(column, row)
    return (row == 0 and firstTopPadNote or firstBottomPadNote) + column;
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
    local midiOut = launchkeyMiniMk4.midiOut;
    local channel = drum and drumChannel or padChannel;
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
        showPad(firstDrumNote + index, colour == 0 and "off" or "rgb", colour, true);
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
    local aperture = launchkeyMiniMk4.clipMatrixAperture;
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
    local aperture = launchkeyMiniMk4.clipMatrixAperture;
    for scene = 0, numScenes - 1 do
        local properties = aperture.sceneProperties[scene];
        showClipState(sceneNote(scene), properties.State.value, properties.Colour.value);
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
    for column = 0, 7 do
        local track = bankTrack(column);
        if track == nil or isMixBank() then
            showPad(padNote(column, 0), "off");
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
    if keyboardPadMode == padModeDrum then
        showMpcPads();
    elseif keyboardPadMode ~= padModeDaw then
        return;
    elseif dawPadMode == dawPadModeClips then
        showClips();
    elseif dawPadMode == dawPadModeScenes then
        showScenes();
    elseif dawPadMode == dawPadModeMuteSolo then
        showMuteSolo();
    else
        showTracks();
    end
end

local function unmapPads()
    local pads, script = launchkeyMiniMk4.mappings.pads, launchkeyMiniMk4.mappings.script;
    for index = 0, 15 do
        pads.RemoveNoteToMpcPad(drumChannel, firstDrumNote + index);
    end
    for _, note in ipairs(dawPadNotes()) do
        script.RemoveNoteToScript(padChannel, note);
    end
end

local function mapPads()
    unmapPads();
    if keyboardPadMode == padModeDrum then
        for index = 0, 15 do
            launchkeyMiniMk4.mappings.pads.AddNoteToMpcPad(drumChannel, firstDrumNote + index, index);
        end
    elseif keyboardPadMode == padModeDaw then
        for _, note in ipairs(dawPadNotes()) do
            launchkeyMiniMk4.mappings.script.AddNoteToScript(padChannel, note);
        end
    end
end

local function showModeNames()
    screenText(modeNameTargets.drumPads, 0, "MPC Pads");
    screenText(modeNameTargets.dawPads, 0, dawPadModeNames[dawPadMode]);
    screenText(modeNameTargets.mixer, 0, "Pan");
    screenText(modeNameTargets.plugin, 0, "Q-Links");
end

local function updatePadArrowLeds()
    if keyboardPadMode == padModeDaw then
        setLed(padsUpCC, white);
        setLed(padsDownCC, white);
    elseif keyboardPadMode == padModeDrum then
        local bank = mpc.controlSurface.pads.CurrentBank.value;
        setLed(padsUpCC, bank > 0 and white or off);
        setLed(padsDownCC, bank < numPadBanks - 1 and white or off);
    else
        setLed(padsUpCC, off);
        setLed(padsDownCC, off);
    end
end

local function refreshPads()
    local aperture = launchkeyMiniMk4.clipMatrixAperture;
    local clipView = keyboardPadMode == padModeDaw
        and (dawPadMode == dawPadModeClips or dawPadMode == dawPadModeScenes);
    aperture.SetRows(dawPadMode == dawPadModeScenes and numScenes or 2);
    if clipView then
        aperture.Show();
    else
        aperture.Hide();
    end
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
    if mode == padModeStandaloneDrum then
        mode = padModeDrum;
    elseif mode ~= padModeDrum and mode ~= padModeDaw then
        print(string.format("launchkeyMiniMk4: pad mode %d", mode));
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
    if dawPadMode == dawPadModeClips then
        launchkeyMiniMk4.clipMatrixAperture.TriggerClip(column, row);
    elseif dawPadMode == dawPadModeScenes then
        launchkeyMiniMk4.clipMatrixAperture.TriggerRow(row * 8 + column);
    elseif dawPadMode == dawPadModeMuteSolo then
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
    elseif not isMixBank() then
        local track = bankTrack(column);
        if track == nil then
            return;
        elseif row == 0 then
            mpc.tracks.SetCurrentTrack(track.Name.value);
        else
            track.RecArm.value = not track.RecArm.value;
            show("Rec arm", track.Name.value, track.RecArm.value and "On" or "Off");
        end
    end
end

local function pollPads()
    if elapsedSince(lastPadPoll) >= padPollMs then
        lastPadPoll = launchkeyMiniMk4.timer.Now();
        showPads();
    end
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
    elseif (cc == padsUpCC or cc == padsDownCC) and keyboardPadMode == padModeDaw then
        setDawPadMode(dawPadMode + (cc == padsUpCC and -1 or 1));
    elseif (cc == padsUpCC or cc == padsDownCC) and keyboardPadMode == padModeDrum then
        stepPadBank(cc == padsUpCC and -1 or 1);
    elseif (cc == sceneTopCC or cc == sceneBottomCC) and keyboardPadMode == padModeDaw
            and dawPadMode == dawPadModeClips then
        launchkeyMiniMk4.clipMatrixAperture.TriggerRow(cc == sceneTopCC and 0 or 1);
    elseif cc == encoderUpCC and encoderMode == encoderModePlugin then
        setQLinkBank(0);
    elseif cc == encoderDownCC and encoderMode == encoderModePlugin then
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
    elseif cc == faderModeCC then
        if value == faderModeVolume then
            muteKeyboardDisplays();
            updateTrackLeds();
        end
    elseif cc == encoderModeCC then
        setEncoderMode(value);
    elseif cc == padModeCC then
        setKeyboardPadMode(value);
    else
        print(string.format("launchkeyMiniMk4: feature CC %d = %d", cc, value));
    end
end

local function scriptCCs()
    local ccs = {};
    local function add(channel, cc) table.insert(ccs, { channel, cc }) end
    for _, cc in ipairs(transportCCs) do
        add(buttonChannel, cc);
    end
    for _, cc in ipairs({ trackPreviousCC, trackNextCC, encoderUpCC, encoderDownCC, armSelectCC,
                          padsUpCC, padsDownCC, sceneTopCC, sceneBottomCC }) do
        add(buttonChannel, cc);
    end
    for i = 0, 7 do
        add(buttonChannel, firstFaderButtonCC + i);
    end
    -- Every CC of the control and feature channels: the unknown ones are logged, to learn
    -- what the keyboard sends in its other modes.
    for cc = 0, 127 do
        add(controlChannel, cc);
        add(featureChannel, cc);
    end
    for i = 0, numEncoders - 1 do
        add(touchChannel, firstEncoderCC + i);
        add(touchChannel, firstAbsoluteEncoderCC + i);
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

function launchkeyMiniMk4.HandleMIDINoteOn(channel, note, velocity)
    if velocity > 0 then
        pressPad(note);
    end
end

function launchkeyMiniMk4.HandleMIDINoteOff(channel, note, velocity)
end

function launchkeyMiniMk4.HandleMIDICC(channel, cc, value)
    if channel == controlChannel then
        if cc >= firstEncoderCC and cc < firstEncoderCC + numEncoders then
            if value ~= 64 and encoderMode == encoderModePlugin then
                turnEncoder(cc - firstEncoderCC, value);
            end
        elseif cc >= firstAbsoluteEncoderCC and cc < firstAbsoluteEncoderCC + numEncoders then
            turnAbsoluteEncoder(cc - firstAbsoluteEncoderCC, value);
        elseif cc >= firstFaderCC and cc < firstFaderCC + numFaders then
            handleFader(cc - firstFaderCC, value);
        else
            print(string.format("launchkeyMiniMk4: control CC %d = %d", cc, value));
        end
    elseif channel == touchChannel then
        if value ~= 127 then
            return;
        elseif cc >= firstAbsoluteEncoderCC and cc < firstAbsoluteEncoderCC + numEncoders then
            local i = cc - firstAbsoluteEncoderCC;
            showLater(function() showEncoder(i) end);
        elseif encoderMode == encoderModePlugin then
            local index = qlinkIndex(cc - firstEncoderCC);
            showLater(function() showQLink(index) end);
        end
    elseif channel == featureChannel then
        handleFeature(cc, value);
    elseif channel == buttonChannel and value > 0 then
        handleButton(cc);
    end
end

function launchkeyMiniMk4.HandleMIDISysex(sysexChars)
end

-- Calls into MPC while a popup is open can crash it (open-mpc/mpc-controllers,
-- docs/limitations.md): the next tick catches up.
local function popupOpen()
    local popup = mpc.engineMode.GetCurrentPopup();
    return popup ~= "No Popup";
end

function launchkeyMiniMk4.HandleTimer()
    if popupOpen() then
        return;
    end
    pollPads();
    if temporaryShownAt ~= nil and elapsedSince(temporaryShownAt) >= temporaryStayMs then
        temporaryShownAt = nil;
        sendSysex(0x04, screenTemporary, 0x00);
    end
    if elapsedSince(overviewPolled) >= 300 then
        overviewPolled = launchkeyMiniMk4.timer.Now();
        updateOverview();
    end
    if pendingScreen ~= nil and elapsedSince(pendingScreenSince) >= screenDelayMs then
        local fn = pendingScreen;
        pendingScreen = nil;
        fn();
    end
end

function launchkeyMiniMk4.OnLoad()
    shift = false;
    trackBank = 0;
    qlinkBank = 0;
    encoderMode = encoderModePlugin;
    keyboardPadMode = startPadMode;
    dawPadMode = dawPadModeTracks;
    boundSends = {};
    padShown = {};
    lastPadPoll = 0;
    boundTracks = {};
    pendingScreen = nil;

    launchkeyMiniMk4.midiOut.SendMIDINoteOn(dawModeChannel, dawModeNote, 127, dawPort);
    sendCC(featureChannel, encoderRelativeCC, 127);
    -- Without this the faders wait for positions the script never sends.
    sendCC(featureChannel, faderPickupCC, 0);
    sendCC(featureChannel, touchEventsCC, 127);
    sendCC(featureChannel, faderModeCC, faderModeVolume);
    -- The script takes over the Drum pad mode, so that the pads play the MPC pads directly.
    sendCC(featureChannel, drumTakeoverCC, 1);
    sendCC(featureChannel, padModeCC, startPadMode);
    sendCC(featureChannel, encoderModeCC, encoderModePlugin);
    muteKeyboardDisplays();
    showModeNames();

    local script = launchkeyMiniMk4.mappings.script;
    for _, m in ipairs(scriptCCs()) do
        script.AddCCToScript(m[1], m[2]);
    end
    launchkeyMiniMk4.mappings.controlSurface.AddCCToControl(buttonChannel, undoCC, "Undo");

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

    local aperture = launchkeyMiniMk4.clipMatrixAperture;
    aperture.SetColumns(8);
    aperture.SetRows(2);
    aperture.SetLabel("Launchkey");
    setKeyboardPadMode(startPadMode);

    launchkeyMiniMk4.timer.Start(timerIntervalMs);
    show("MPC", "Launchkey MK4", "Script loaded");
end

function launchkeyMiniMk4.OnUnload()
    launchkeyMiniMk4.timer.Stop();
    unbindTracks();
    unbindSends();
    for i = 1, #listened, 2 do
        listened[i]():stopListening(deviceName);
    end

    local script = launchkeyMiniMk4.mappings.script;
    for _, m in ipairs(scriptCCs()) do
        script.RemoveCCToScript(m[1], m[2]);
    end
    launchkeyMiniMk4.mappings.controlSurface.RemoveCCToControl(buttonChannel, undoCC);
    unmapPads();
    launchkeyMiniMk4.clipMatrixAperture.Hide();
    for _, note in ipairs(dawPadNotes()) do
        launchkeyMiniMk4.midiOut.SendMIDINoteOn(padChannel, note, 0, dawPort);
    end
    for _, target in pairs(modeNameTargets) do
        screenText(target, 0, "");
    end
    sendCC(featureChannel, drumTakeoverCC, 0);

    for _, m in ipairs(scriptCCs()) do
        if m[1] == buttonChannel then
            setLed(m[2], off);
        end
    end
    launchkeyMiniMk4.midiOut.SendMIDINoteOn(dawModeChannel, dawModeNote, 0, dawPort);
end
