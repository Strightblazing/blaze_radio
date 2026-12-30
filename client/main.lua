-- Blaze Radio - client
Radio = Radio or {}

local KVP_HUD = 'blaze_radio:hud'       -- 1 = on, 2 = off (0 = never set, defaults to on)
local KVP_VOLUME = 'blaze_radio:volume' -- string '0'..'10'

local state = {
    open = false,
    channel = 0,           -- channel we are on (server confirmed)
    target = nil,          -- channel shown while CH +/- is being pressed
    lastChannel = nil,
    volume = Config.DefaultVolume,
    hudEnabled = GetResourceKvpInt(KVP_HUD) ~= 2,
    listVisible = true,
    members = {},          -- array from the server { id, name, callsign }
    memberIds = {},        -- [serverId] = true
    profile = { name = '', callsign = '', nickname = '' },
    talking = {},          -- [serverId] = true while they transmit
}
Radio.state = state -- read by client/signal.lua

local commitToken = 0

local function notify(description, type)
    lib.notify({ title = 'Radio', description = description, type = type or 'inform' })
end

---------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------
local hasRadio
function Radio.hasRadio() return hasRadio() end
hasRadio = function()
    local count = exports.ox_inventory:Search('count', Config.Item)
    return (tonumber(count) or 0) > 0
end

local function canJoinLocal(ch)
    if not Config.IsLocked(ch) then return true end
    local pd = exports.qbx_core:GetPlayerData()
    return pd ~= nil and Config.JobAllowed(ch, pd.job)
end

local function applyVolume()
    exports['pma-voice']:setRadioVolume(state.volume * 10)
end

-- Agency for the zone line on the screen
local function agencyTag()
    local pd = exports.qbx_core:GetPlayerData() or {}
    local job = pd.job or {}
    return Config.AgencyTags[job.name] or (job.type and Config.AgencyTags[job.type]) or nil
end

-- One handheld for everyone (the TX-9 case)
local function radioModel() return 'tx' end

---------------------------------------------------------------------
-- Channel presets: keypad slots 1-9, saved per character in KVP
---------------------------------------------------------------------
local presets, presetsCid = {}, nil -- presets[slot] = channel number
local usingJobDefaults = false      -- nothing saved yet: showing the job's default presets (/radiochannels)

local function jobDefaults()
    local pd = exports.qbx_core:GetPlayerData() or {}
    local out = {}
    for slot, ch in pairs(Config.PresetsForJob(pd.job) or {}) do out[slot] = ch end
    return out
end

local function currentCid()
    local pd = exports.qbx_core:GetPlayerData()
    return pd and pd.citizenid or nil
end

local function loadPresets()
    local cid = currentCid()
    if cid == presetsCid and not usingJobDefaults then return presets end
    presetsCid, presets, usingJobDefaults = cid, {}, false
    if not cid then return presets end
    local raw = GetResourceKvpString('blaze_radio:presets:' .. cid)
    if not raw then
        -- never saved any: start from the job's defaults (follows job changes until you save your own)
        presets, usingJobDefaults = jobDefaults(), true
        return presets
    end
    local ok, data = pcall(json.decode, raw or '')
    if ok and type(data) == 'table' then
        for k, v in pairs(data) do
            local slot, ch = tonumber(k), Config.NormalizeChannel(v)
            if slot and slot >= 1 and slot <= 9 and ch then presets[math.tointeger(slot)] = ch end
        end
    end
    return presets
end

local function savePresets()
    if not presetsCid then return end
    usingJobDefaults = false
    local out = {}
    for slot, ch in pairs(presets) do out[tostring(slot)] = ch end
    SetResourceKvp('blaze_radio:presets:' .. presetsCid, json.encode(out))
end

local function presetFor(ch)
    if not ch or ch == 0 then return nil end
    for slot = 1, 9 do
        if loadPresets()[slot] == ch then return slot end
    end
    return nil
end

local function pushPresets()
    local list = {}
    loadPresets()
    for slot = 1, 9 do
        local ch = presets[slot]
        list[slot] = ch and { channel = Config.FormatChannel(ch), label = Config.ChannelLabel(ch), locked = Config.IsLocked(ch) } or false
    end
    NUI.send('presets', list)
end
Radio.pushPresets = pushPresets

---------------------------------------------------------------------
-- Channel list + favourites (the CH tile, MENU > Channel): every channel you may join, with how many
-- are on it; star the ones you use. Saved per character. First time: your job's channels start starred.
---------------------------------------------------------------------
local favs, favsCid = nil, nil

local function loadFavs()
    local cid = currentCid()
    if favs and cid == favsCid then return favs end
    favsCid, favs = cid, {}
    if not cid then return favs end
    local raw = GetResourceKvpString('blaze_radio:favs:' .. cid)
    if raw then
        local ok, data = pcall(json.decode, raw)
        if ok and type(data) == 'table' then
            for _, v in ipairs(data) do
                local ch = Config.NormalizeChannel(v)
                if ch then favs[#favs + 1] = ch end
            end
        end
    else
        local pd = exports.qbx_core:GetPlayerData()
        for ch in pairs(Config.Channels) do
            if pd and Config.IsLocked(ch) and Config.JobAllowed(ch, pd.job) then favs[#favs + 1] = ch end
        end
        table.sort(favs)
    end
    return favs
end

local function isFav(ch)
    for _, v in ipairs(loadFavs()) do if v == ch then return true end end
    return false
end

local function pushChannelList()
    local list, seen = {}, {}
    local function add(ch)
        if seen[ch] or not canJoinLocal(ch) then return end
        seen[ch] = true
        local cfg = Config.Channels[ch]
        list[#list + 1] = {
            ch = ch,
            channel = Config.FormatChannel(ch),
            label = Config.ChannelLabel(ch),
            named = cfg ~= nil,
            locked = Config.IsLocked(ch),
            encrypted = cfg ~= nil and cfg.encrypted == true,
            fav = isFav(ch),
        }
    end
    for ch in pairs(Config.Channels) do add(ch) end
    for _, ch in ipairs(loadFavs()) do add(ch) end
    table.sort(list, function(a, b) return a.ch < b.ch end)
    local asked = {}
    for i, e in ipairs(list) do asked[i] = e.ch end
    local counts = lib.callback.await('blaze_radio:channelCounts', false, asked) or {}
    for i, e in ipairs(list) do e.count = counts[i] or 0; e.ch = nil end
    NUI.send('channelList', { list = list, current = state.channel ~= 0 and Config.FormatChannel(state.channel) or nil })
end
Radio.pushChannelList = function() CreateThread(pushChannelList) end

local pushScreenLater -- set below (pushScreen is defined after this block)
function Radio.toggleFav(raw)
    local ch = Config.NormalizeChannel(raw)
    if not ch then return end
    loadFavs()
    if not favsCid then return end
    local found
    for i, v in ipairs(favs) do if v == ch then found = i break end end
    if found then table.remove(favs, found) else favs[#favs + 1] = ch; table.sort(favs) end
    SetResourceKvp('blaze_radio:favs:' .. favsCid, json.encode(favs))
    if pushScreenLater then pushScreenLater() end
end

-- Admin pushed the job's default presets (/radiochannels > Default presets > Send to players now)
RegisterNetEvent('blaze_radio:client:applyJobPresets', function()
    loadPresets()
    local d = jobDefaults()
    if not next(d) then return end
    presets = d
    savePresets()
    pushPresets()
    notify('Your radio presets were updated to your job\'s defaults.', 'inform')
end)

-- Channels saved in presets, in slot order (scan list)
function Radio.presetChannels()
    local out = {}
    loadPresets()
    for slot = 1, 9 do
        if presets[slot] then out[#out + 1] = presets[slot] end
    end
    return out
end

local function screenData()
    local ch = state.target or state.channel
    local cfg = ch ~= 0 and Config.GetChannel(ch) or nil
    local agency = agencyTag()
    local cs = state.profile.callsign
    if cs == 'NO CALLSIGN' then cs = '' end
    local name = state.profile.nickname ~= '' and state.profile.nickname or state.profile.name
    return {
        power = ch ~= 0,
        channel = ch ~= 0 and Config.FormatChannel(ch) or '',
        label = ch ~= 0 and (cfg and cfg.label or '') or '',
        encrypted = cfg ~= nil and cfg.encrypted == true,
        zone = cfg and cfg.jobs and agency or (cfg and cfg.jobs and 'SECURE' or 'OPEN'),
        unit = cs,
        name = name,
        volume = state.volume,
        pending = state.target ~= nil and state.target ~= state.channel,
        preset = presetFor(ch),
        fav = ch ~= 0 and isFav(ch) or false,
        model = radioModel(),
        battery = Radio.batteryLevel and Radio.batteryLevel() or nil,
        batteryDead = Radio.batteryDead and Radio.batteryDead() or false,
    }
end

local function pushScreen()
    NUI.send('screen', screenData())
end
pushScreenLater = pushScreen
Radio.onBatteryChanged = function() NUI.send('screen', screenData()) end

local hudHeld = {} -- scripts that hide the radio HUD for a moment
local function pushHud()
    local ch = state.channel
    local cfg = ch ~= 0 and Config.GetChannel(ch) or nil
    NUI.send('hud', {
        visible = Config.RadioList ~= false and state.hudEnabled and ch ~= 0 and next(hudHeld) == nil,
        enabled = state.hudEnabled, -- the player's own on / off (MENU > Settings > Radio list)
        listVisible = state.listVisible,
        channel = ch ~= 0 and Config.FormatChannel(ch) or '',
        label = ch ~= 0 and Config.ChannelLabel(ch) or '',
        encrypted = cfg ~= nil and cfg.encrypted == true,
        members = state.members,
        selfId = cache.serverId,
        maxRows = Config.MaxHudRows,
    })
end

local function refreshProfile()
    CreateThread(function()
        local profile = lib.callback.await('blaze_radio:getProfile', false)
        if profile then
            state.profile = profile
            pushScreen()
        end
    end)
end

local function syncSoon()
    SetTimeout(600, function() TriggerServerEvent('blaze_radio:server:sync') end)
end

---------------------------------------------------------------------
-- Channels
---------------------------------------------------------------------
-- Joins a channel. Returns true if the join was sent to pma-voice.
-- viaStation: joined from a base station console (no handheld or battery needed; the server checks access)
function Radio.join(raw, fromMenu, viaStation)
    local ch = Config.NormalizeChannel(raw)
    if not ch then
        notify(('Pick a channel from %d to %d.'):format(Config.MinChannel, Config.MaxChannel), 'error')
        return false
    end
    if Radio.atStation and Radio.atStation() and not viaStation then
        notify('You are on a base station. Walk away from the desk to use your handheld.', 'error')
        state.target = nil
        pushScreen()
        return false
    end
    if viaStation then
        -- skip the handheld checks
    elseif not hasRadio() then
        notify('You need a radio.', 'error')
        return false
    end
    if Radio.batteryDead and Radio.batteryDead() then
        notify('Radio battery is dead. Swap in a spare or charge it in a vehicle.', 'error')
        state.target = nil
        pushScreen()
        return false
    end
    if not viaStation and not canJoinLocal(ch) then
        notify(('%s is locked.'):format(Config.ChannelLabel(ch)), 'error')
        state.target = nil
        pushScreen()
        return false
    end

    state.target = nil
    if ch == state.channel then
        pushScreen()
        return true
    end

    exports['pma-voice']:setRadioChannel(ch)
    state.channel = ch
    state.lastChannel = ch
    state.members, state.memberIds, state.talking = {}, {}, {}
    pushScreen()
    pushHud()
    syncSoon()
    Radio.refreshSignal()
    if fromMenu then
        notify(('Joined %s.'):format(Config.ChannelLabel(ch)), 'success')
    end
    return true
end

function Radio.leave(silent)
    commitToken = commitToken + 1
    state.target = nil
    if state.channel ~= 0 then
        exports['pma-voice']:setRadioChannel(0)
        if not silent then
            notify(('Left %s.'):format(Config.ChannelLabel(state.channel)), 'inform')
        end
    end
    state.channel = 0
    state.members, state.memberIds, state.talking = {}, {}, {}
    NUI.send('talkReset')
    pushScreen()
    pushHud()
    Radio.refreshSignal()
end

function Radio.savePreset(slot)
    slot = math.tointeger(tonumber(slot))
    if not slot or slot < 1 or slot > 9 then return end
    if state.channel == 0 then return notify('Join a channel first, then hold a key to save it.', 'error') end
    loadPresets()
    for s, ch in pairs(presets) do
        if ch == state.channel and s ~= slot then presets[s] = nil end
    end
    presets[slot] = state.channel
    savePresets()
    notify(('Saved %s to preset %d.'):format(Config.ChannelLabel(state.channel), slot), 'success')
    pushPresets()
    if Radio.onPresetsChanged then Radio.onPresetsChanged() end
    pushScreen()
end

function Radio.recallPreset(slot)
    slot = math.tointeger(tonumber(slot))
    local ch = slot and loadPresets()[slot]
    if not ch then return notify(('Preset %d is empty. Hold the key to save a channel there.'):format(slot or 0), 'inform') end
    Radio.join(ch, true)
end

function Radio.clearPreset(slot)
    slot = math.tointeger(tonumber(slot))
    if not slot or not loadPresets()[slot] then return end
    presets[slot] = nil
    savePresets()
    notify(('Preset %d cleared.'):format(slot), 'inform')
    pushPresets()
    if Radio.onPresetsChanged then Radio.onPresetsChanged() end
    pushScreen()
end

function Radio.powerOff()
    Radio.leave(false)
end

-- Next whole channel you are allowed on, from cur in direction dir (wraps around)
local function nextChannel(cur, dir)
    local nextCh
    if not cur then
        nextCh = dir > 0 and Config.MinChannel or Config.MaxChannel
    else
        nextCh = dir > 0 and math.floor(cur) + 1 or math.ceil(cur) - 1
    end
    local span = Config.MaxChannel - Config.MinChannel + 1
    for _ = 1, span do
        if nextCh > Config.MaxChannel then nextCh = Config.MinChannel end
        if nextCh < Config.MinChannel then nextCh = Config.MaxChannel end
        if canJoinLocal(nextCh) then break end
        nextCh = nextCh + dir
    end
    return math.tointeger(nextCh) or nextCh
end

-- CH +/- : steps through whole channels you are allowed on, then joins after a short pause
function Radio.step(dir)
    local cur = state.target or (state.channel ~= 0 and state.channel) or state.lastChannel
    state.target = nextChannel(cur, dir)
    pushScreen()

    commitToken = commitToken + 1
    local token = commitToken
    SetTimeout(450, function()
        if token ~= commitToken or not state.target then return end
        Radio.join(state.target, false)
    end)
end

-- Power on: back on the channel the selector is set to (last channel, else preset 1, else the first channel)
function Radio.powerOn()
    if state.channel ~= 0 then return end
    local ch = state.lastChannel or loadPresets()[1] or Config.MinChannel
    Radio.join(ch, false)
end

-- Right knob: on / off / volume. Down past 1 clicks off, up while off clicks on.
function Radio.volumeKnob(dir)
    if state.channel == 0 then
        if dir > 0 then Radio.powerOn() end
        return
    end
    if dir < 0 and state.volume <= 1 then return Radio.powerOff() end
    Radio.changeVolume(dir)
end

-- Left knob: channel selector. Off, it only sets the channel the radio turns on to.
function Radio.channelKnob(dir)
    if state.channel ~= 0 then return Radio.step(dir) end
    if not hasRadio() then return end
    state.lastChannel = nextChannel(state.lastChannel, dir)
    notify(('Selector on %s (radio off). Turn the volume knob up to power on.'):format(Config.ChannelLabel(state.lastChannel)), 'inform')
end

---------------------------------------------------------------------
-- Volume / list / nickname
---------------------------------------------------------------------
function Radio.changeVolume(dir)
    local vol = math.max(0, math.min(10, state.volume + dir))
    if vol == state.volume then return end
    state.volume = vol
    SetResourceKvp(KVP_VOLUME, tostring(vol))
    applyVolume()
    pushScreen()
end

function Radio.toggleList()
    if Config.RadioList == false then return notify('The radio list is turned off on this server.', 'inform') end
    if not state.hudEnabled then -- the whole list is off: LIST brings it back
        state.listVisible = true
        return Radio.toggleHud()
    end
    state.listVisible = not state.listVisible
    pushHud()
end

-- The whole radio list on / off, saved (MENU > Settings > Radio list and /radiohud)
function Radio.toggleHud()
    if Config.RadioList == false then return notify('The radio list is turned off on this server.', 'inform') end
    state.hudEnabled = not state.hudEnabled
    SetResourceKvpInt(KVP_HUD, state.hudEnabled and 1 or 2)
    pushHud()
end

function Radio.setNickname(raw)
    CreateThread(function()
        local ok, result = lib.callback.await('blaze_radio:setNickname', false, raw or '')
        if not ok then
            notify(result or 'Could not save nickname.', 'error')
            return
        end
        if result == '' then
            notify('Nickname cleared. Your character name will show.', 'success')
        else
            notify(('Nickname set to "%s".'):format(result), 'success')
        end
        refreshProfile()
    end)
end

---------------------------------------------------------------------
-- Emergency button (Config.Emergency): alerts everyone on your channel
---------------------------------------------------------------------
local E = Config.Emergency or {}
local lastEmergency = 0

function Radio.emergency()
    if not E.Enabled then return notify('The emergency button is turned off on this server.', 'inform') end
    if state.channel == 0 then return notify('Join a channel first.', 'error') end
    if Radio.isCutOff and Radio.isCutOff() then return notify('No signal: the emergency can\'t go out.', 'error') end
    if GetGameTimer() - lastEmergency < (E.Cooldown or 30) * 1000 then
        return notify('Emergency already sent. Wait a moment.', 'error')
    end
    lastEmergency = GetGameTimer()
    TriggerServerEvent('blaze_radio:server:emergency')
end

local emergencyBlips = {}
RegisterNetEvent('blaze_radio:client:emergency', function(data)
    if type(data) ~= 'table' or not data.coords then return end
    local who = data.callsign ~= '' and ('%s · %s'):format(data.callsign, data.name) or data.name
    local mine = data.id == cache.serverId
    local down = data.kind == 'mandown'
    lib.notify({
        title = ('%s · CH %s'):format(down and 'MAN DOWN' or 'EMERGENCY', data.channel),
        description = mine and (down and 'Your radio sent a man-down alert to the channel.' or 'Your emergency went out to the channel.')
            or (down and ('%s is down.'):format(who) or ('%s pressed their emergency button.'):format(who)),
        type = 'error', duration = 10000,
    })
    NUI.send('emergency', { text = who, tag = down and 'DOWN' or 'EMER', channel = data.channel, duration = (E.Duration or 60), tone = E.Tone ~= false })
    if mine then return end
    if emergencyBlips[data.id] and DoesBlipExist(emergencyBlips[data.id]) then RemoveBlip(emergencyBlips[data.id]) end
    local b = AddBlipForCoord(data.coords.x, data.coords.y, data.coords.z)
    local bc = E.Blip or {}
    SetBlipSprite(b, bc.sprite or 161)
    SetBlipColour(b, bc.colour or 1)
    SetBlipScale(b, bc.scale or 1.3)
    SetBlipFlashes(b, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName((down and 'Man down: %s' or 'Radio emergency: %s'):format(who))
    EndTextCommandSetBlipName(b)
    emergencyBlips[data.id] = b
    SetTimeout((E.Duration or 60) * 1000, function()
        if emergencyBlips[data.id] == b then
            if DoesBlipExist(b) then RemoveBlip(b) end
            emergencyBlips[data.id] = nil
        end
    end)
end)

---------------------------------------------------------------------
-- Handheld open / close
---------------------------------------------------------------------
function Radio.open()
    if state.open then return end
    if Radio.finderOnRadio and Radio.finderOnRadio() then Radio.stopFinder(true) end -- radio key ends the finder game
    if not hasRadio() then
        notify('You need a radio.', 'error')
        return
    end
    if not LocalPlayer.state.isLoggedIn then return end
    state.open = true
    NUI.focus(true)
    NUI.send('open', screenData())
    if Radio.setHolding then Radio.setHolding(true) end
    pushPresets()
    refreshProfile()
end

-- Let go of the mouse but leave the radio on screen (the signal finder game runs on it)
function Radio.release()
    if not state.open then return end
    state.open = false
    NUI.focus(false)
    if Radio.setHolding then Radio.setHolding(false) end
end

function Radio.close()
    if not state.open then return end
    state.open = false
    NUI.focus(false)
    NUI.send('close')
    if Radio.setHolding then Radio.setHolding(false) end
end

---------------------------------------------------------------------
-- Layout mode: drag + resize the handheld and the member HUD (saved per player in KVP)
---------------------------------------------------------------------
local KVP_LAYOUT = 'blaze_radio:layout'

local function loadLayout()
    local raw = GetResourceKvpString(KVP_LAYOUT)
    if not raw or raw == '' then return nil end
    local ok, data = pcall(json.decode, raw)
    return ok and type(data) == 'table' and data or nil
end

local function cleanBox(b)
    if type(b) ~= 'table' then return nil end
    local s = tonumber(b.s) or 1.0
    local out = { s = math.min(1.5, math.max(0.5, s)) }
    local x, y = tonumber(b.x), tonumber(b.y)
    if x and y then
        out.x = math.min(1.0, math.max(-0.5, x))
        out.y = math.min(1.0, math.max(-0.5, y))
    end
    return out
end

function Radio.layout()
    if not LocalPlayer.state.isLoggedIn then return end
    state.layout = true
    NUI.focus(true)
    NUI.send('layout', { screen = screenData() })
end

-- Screen display: dark / light mode and brightness 1-5, saved on the player's PC
local KVP_DISPLAY = 'blaze_radio:display'
local function loadDisplay()
    local ok, data = pcall(json.decode, GetResourceKvpString(KVP_DISPLAY) or '')
    if not ok or type(data) ~= 'table' then data = {} end
    local CASES = { black = true, lime = true, rugged = true, county = true }
    local case = CASES[data.case] and data.case or nil
    if not case then -- never picked one: the job's default (Config.CaseColor)
        local cc = Config.CaseColor or {}
        local job = (exports.qbx_core:GetPlayerData() or {}).job or {}
        case = (cc.Jobs and (cc.Jobs[job.name] or (job.type and cc.Jobs[job.type]))) or cc.Default or 'black'
    end
    return {
        mode = data.mode == 'light' and 'light' or 'dark',
        brightness = math.max(1, math.min(5, math.floor(tonumber(data.brightness) or 5))),
        style = (data.style == 'cards' or data.style == 'classic') and data.style or (Config.ScreenStyle == 'classic' and 'classic' or 'cards'),
        case = case,
        rows = math.max(0, math.min(30, math.floor(tonumber(data.rows) or 0))),
    }
end

function Radio.saveDisplay(data)
    if type(data) ~= 'table' then return end
    SetResourceKvp(KVP_DISPLAY, json.encode({
        mode = data.mode == 'light' and 'light' or 'dark',
        brightness = math.max(1, math.min(5, math.floor(tonumber(data.brightness) or 5))),
        style = data.style == 'cards' and 'cards' or 'classic',
        case = ({ lime = 'lime', rugged = 'rugged', county = 'county' })[data.case] or 'black',
        rows = math.max(0, math.min(30, math.floor(tonumber(data.rows) or 0))),
    }))
end

function Radio.saveLayout(layout, quiet)
    if quiet then -- MENU > Radio list (size / reset): save without leaving layout mode or a notification
        if type(layout) == 'table' then
            local data = { radio = cleanBox(layout.radio), hud = cleanBox(layout.hud) }
            if data.radio or data.hud then SetResourceKvp(KVP_LAYOUT, json.encode(data)) else DeleteResourceKvp(KVP_LAYOUT) end
        end
        return
    end
    state.layout = false
    if type(layout) == 'table' then
        local data = { radio = cleanBox(layout.radio), hud = cleanBox(layout.hud) }
        if data.radio or data.hud then
            SetResourceKvp(KVP_LAYOUT, json.encode(data))
        else
            DeleteResourceKvp(KVP_LAYOUT)
        end
    end
    if not state.open then NUI.focus(false) end
    notify('Radio layout saved.', 'success')
end

RegisterCommand('radiolayout', function()
    if state.layout then return end
    Radio.layout()
end, false)

function Radio.toggle()
    if state.open then Radio.close() else Radio.open() end
end

function Radio.onNuiReady()
    NUI.send('config', {
        openKey = Config.OpenKey,
        clickVolume = Config.ClickVolume,
        maxNickname = Config.NicknameMaxLength,
        radioList = Config.RadioList ~= false,
        minChannel = Config.MinChannel,
        maxChannel = Config.MaxChannel,
        staticVolume = Config.Signal.StaticVolume,
        scale = Config.RadioScale,
        boot = Config.Boot == nil or Config.Boot.Enabled ~= false,
        bootSound = Config.Boot == nil or Config.Boot.Sound ~= false,
        talkAnim = Config.TalkAnim ~= nil and Config.TalkAnim.Enabled == true,
        tones = Config.Tones or {},
        battery = { low = Config.Battery and Config.Battery.Low or 15, critical = Config.Battery and Config.Battery.Critical or 5 },
        finder = { beeps = not Config.SignalFinder or Config.SignalFinder.Beeps ~= false },
        layout = loadLayout(),
        display = loadDisplay(),
    })
    pushScreen()
    pushHud()
    pushPresets()
    if Radio.pushSignal then Radio.pushSignal() end
    if Radio.pushScan then Radio.pushScan() end
    if Radio.pushBattery then Radio.pushBattery() end
end

-- ox_inventory: client = { export = 'blaze_radio.useRadio' }
exports('useRadio', function()
    exports.ox_inventory:closeInventory()
    Radio.toggle()
end)

lib.addKeybind({
    name = 'blaze_radio_open',
    description = 'Open handheld radio',
    defaultKey = Config.OpenKey,
    onPressed = function()
        if IsPauseMenuActive() or state.layout then return end
        if state.open then
            Radio.close()
        elseif hasRadio() then
            Radio.open()
        end
    end,
})

-- Other scripts can hide the radio HUD for a while without touching the player's own setting:
-- exports.blaze_radio:SetHudHidden(true) / exports.blaze_radio:SetHudHidden(false)
exports('SetHudHidden', function(hidden)
    hudHeld[GetInvokingResource() or '?'] = hidden == true or nil
    pushHud()
end)
AddEventHandler('onClientResourceStop', function(res)
    if hudHeld[res] then hudHeld[res] = nil pushHud() end
end)

RegisterCommand('radiohud', function()
    if Config.RadioList == false then return notify('The radio list is turned off on this server.', 'inform') end
    Radio.toggleHud()
    notify(state.hudEnabled and 'Radio list shown.' or 'Radio list hidden.', 'inform')
end, false)

---------------------------------------------------------------------
-- Server member list
---------------------------------------------------------------------
RegisterNetEvent('blaze_radio:client:members', function(ch, list)
    ch = tonumber(ch) or 0
    if ch == 0 then
        if state.channel ~= 0 then
            state.channel = 0
            NUI.send('talkReset')
        end
        state.members, state.memberIds, state.talking = {}, {}, {}
    else
        if ch ~= state.channel then state.talking = {} end
        state.channel = ch
        state.lastChannel = ch
        state.members = list or {}
        state.memberIds = {}
        for i = 1, #state.members do
            local m = state.members[i]
            state.memberIds[m.id] = true
            if m.id == cache.serverId then
                state.profile.name = m.name
                state.profile.callsign = m.callsign
            end
        end
        for id in pairs(state.talking) do
            if not state.memberIds[id] then state.talking[id] = nil end
        end
    end
    pushScreen()
    pushHud()
    Radio.refreshSignal()
end)

-- pma-voice rejected the join (server-side channel check)
RegisterNetEvent('pma-voice:radioChangeRejected', function()
    if state.channel ~= 0 then
        notify(('%s is locked.'):format(Config.ChannelLabel(state.channel)), 'error')
    end
    state.channel = 0
    state.members, state.memberIds, state.talking = {}, {}, {}
    pushScreen()
    pushHud()
    Radio.refreshSignal()
end)

---------------------------------------------------------------------
-- Talking indicator (pma-voice)
---------------------------------------------------------------------
local talkaroundMuted = {}
RegisterNetEvent('pma-voice:setTalkingOnRadio', function(src, talking)
    if state.channel == 0 or not state.memberIds[src] then return end
    talking = talking == true
    -- talkaround: out of direct range = you don't hear them (after pma-voice set its own volume)
    if talking and Radio.talkaroundBlocks and Radio.talkaroundBlocks(src) then
        talkaroundMuted[src] = true
        CreateThread(function()
            Wait(0)
            if talkaroundMuted[src] then MumbleSetVolumeOverrideByServerId(src, 0.0) end
        end)
        return
    end
    if not talking and talkaroundMuted[src] then
        talkaroundMuted[src] = nil
        MumbleSetVolumeOverrideByServerId(src, -1.0)
        return
    end
    state.talking[src] = talking or nil
    -- no signal: you can't hear them, so the dots stay dark
    if Radio.isCutOff() then return end
    NUI.send('talking', { id = src, talking = talking, static = talking and Radio.staticFor(src) or 0 })
end)

AddEventHandler('pma-voice:radioActive', function(talking)
    if state.channel == 0 then return end
    NUI.send('talking', { id = cache.serverId, talking = talking == true, static = 0 })
end)

---------------------------------------------------------------------
-- Lost the radio item: check on inventory updates (no loop)
---------------------------------------------------------------------
local checkQueued = false

local function lostRadio()
    if state.channel == 0 and not state.open then return end
    if Radio.atStation and Radio.atStation() then return Radio.close() end -- the desk keeps you on
    Radio.close()
    Radio.leave(true)
    notify('You no longer have a radio.', 'error')
end

local function queueItemCheck()
    if checkQueued then return end
    checkQueued = true
    SetTimeout(300, function()
        checkQueued = false
        if not hasRadio() then lostRadio() end
    end)
end

AddEventHandler('ox_inventory:updateInventory', queueItemCheck)

AddEventHandler('ox_inventory:itemCount', function(itemName, count)
    if itemName == Config.Item and (count or 0) <= 0 then queueItemCheck() end
end)

---------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------
local function resetAll()
    if state.layout then
        state.layout = false
        NUI.send('layoutEnd')
        NUI.focus(false)
    end
    Radio.close()
    Radio.leave(true)
    state.lastChannel = nil
    state.profile = { name = '', callsign = '', nickname = '' }
end

RegisterNetEvent('QBCore:Client:OnPlayerUnload', resetAll)
RegisterNetEvent('qbx_core:client:playerLoggedOut', resetAll)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if state.open then NUI.focus(false) end
    if state.channel ~= 0 then exports['pma-voice']:setRadioChannel(0) end
end)

CreateThread(function()
    local saved = tonumber(GetResourceKvpString(KVP_VOLUME) or '')
    if saved then state.volume = math.max(0, math.min(10, math.floor(saved))) end
    -- wait until pma-voice is up before touching volume
    while GetResourceState('pma-voice') ~= 'started' do Wait(500) end
    Wait(1000)
    applyVolume()
    -- in case the page loaded before our NUI callbacks were registered
    Radio.onNuiReady()
end)

---------------------------------------------------------------------
-- /radiochannels changed something: names, locks, presets and the radio model update live
---------------------------------------------------------------------
AddEventHandler('blaze_radio:channelsChanged', function()
    pushPresets()
    pushScreen()
    pushHud()
end)
