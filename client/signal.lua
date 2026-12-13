-- Blaze Radio - tower signal coverage
-- Your radio links through the nearest lore repeater tower (Config.Towers).
-- Weak signal = static. No signal = pma-voice radio disabled (can't talk or hear) until you're back in range.

local S = Config.Signal
local state = Radio.state

-- In-game strength edits (/radiotowers > Signal strength) sit on top of config.lua
local S_CONFIG = { Bars = { S.Bars[1], S.Bars[2], S.Bars[3] }, InteriorPenalty = S.InteriorPenalty, VehicleBoost = S.VehicleBoost, EmergencyBoost = S.EmergencyBoost }
local function applySignalEdits(v)
    v = type(v) == 'table' and v or {}
    S.Bars = (type(v.Bars) == 'table' and #v.Bars == 3) and { v.Bars[1], v.Bars[2], v.Bars[3] } or { S_CONFIG.Bars[1], S_CONFIG.Bars[2], S_CONFIG.Bars[3] }
    S.InteriorPenalty = tonumber(v.InteriorPenalty) or S_CONFIG.InteriorPenalty
    S.VehicleBoost = tonumber(v.VehicleBoost) or S_CONFIG.VehicleBoost
    S.EmergencyBoost = tonumber(v.EmergencyBoost) or S_CONFIG.EmergencyBoost
end
applySignalEdits(GlobalState.blazeRadioSignal)
AddStateBagChangeHandler('blazeRadioSignal', 'global', function(_, _, value) applySignalEdits(value) end)
Radio.signalConfig = function() return S_CONFIG end

local sig = {
    bars = 4,
    tower = nil,   -- short name of the tower you're linked to
    cutOff = false,
    jammed = false,
    talkaround = false, -- no tower, radio-to-radio only (Config.Talkaround)
    sent = false,  -- NUI has had at least one update
}
local TA = Config.Talkaround or {}

local function notify(description, type)
    if not S.Notify then return end
    lib.notify({ title = 'Radio', description = description, type = type or 'inform' })
end

local function channelIgnoresTowers(ch)
    local cfg = ch and ch ~= 0 and Config.Channels[ch]
    return cfg and cfg.ignoreTowers == true or false
end

-- Towers and jammers are cached and rebuilt only when the server changes them
-- (reading GlobalState unpacks the whole list every time, so the 1 s check never touches it)
local towerCache, jammerCache

-- Every tower right now: Config.Towers + admin-placed towers + deployed mobile repeaters
local function allTowers()
    if towerCache then return towerCache end
    local list = {}
    local edits = GlobalState.blazeRadioBuiltin or {}
    local down = GlobalState.blazeRadioDown or {}
    for i = 1, #Config.Towers do
        local c = Config.Towers[i]
        local e = edits[c.label] or {}
        if not e.off and not down['cfg:' .. c.label] then
            list[#list + 1] = { label = c.label, short = c.short, coords = c.coords, range = tonumber(e.range) or c.range,
                key = 'cfg:' .. c.label, builtin = true, configRange = c.range }
        end
    end
    for _, t in ipairs(GlobalState.blazeRadioTowers or {}) do
        if not down['pl:' .. t.id] and not t.off then
            list[#list + 1] = { label = t.label, short = t.short, coords = vec3(t.x, t.y, t.z), range = t.range, key = 'pl:' .. t.id, id = t.id }
        end
    end
    for _, r in ipairs(GlobalState.blazeRadioRepeaters or {}) do
        list[#list + 1] = { label = 'Mobile repeater (' .. r.short .. ')', short = r.short, coords = vec3(r.x, r.y, 0.0), range = r.range, mobile = true, key = 'rp:' .. tostring(r.id) }
    end
    local ST = Config.Stations or {}
    if ST.Enabled and (ST.Antenna or {}).Enabled then
        for _, s in ipairs(GlobalState.blazeRadioStations or {}) do
            if (tonumber(s.antenna) or 0) > 0 then
                list[#list + 1] = { label = s.label .. ' (base station)', short = 'BASE', coords = vec3(s.x, s.y, s.z), range = s.antenna, key = 'st:' .. s.id, station = s.id }
            end
        end
    end
    towerCache = list
    return list
end

local function activeJammers()
    if jammerCache then return jammerCache end
    local list = {}
    for _, j in ipairs(GlobalState.blazeRadioJammers or {}) do
        if j.active then
            list[#list + 1] = { coords = vec3(j.x, j.y, j.z), radius = j.radius, outer = j.radius + j.fringe }
        end
    end
    jammerCache = list
    return list
end

-- the handler runs before GlobalState holds the new value, so drop the cache on the next tick
local function dropTowers() SetTimeout(0, function() towerCache = nil end) end
AddStateBagChangeHandler('blazeRadioStations', 'global', dropTowers)
AddStateBagChangeHandler('blazeRadioTowers', 'global', dropTowers)
AddStateBagChangeHandler('blazeRadioRepeaters', 'global', dropTowers)
AddStateBagChangeHandler('blazeRadioBuiltin', 'global', dropTowers)
AddStateBagChangeHandler('blazeRadioDown', 'global', dropTowers)

-- Sabotaged towers: seconds until it's back, or nil when it's up
function Radio.towerDownFor(key)
    local u = (GlobalState.blazeRadioDown or {})[key]
    if not u then return nil end
    return math.max(0, u - GetCloudTimeAsInt())
end

-- Built-in tower as shown in menus (also when off or down): range with edits, access spot
function Radio.builtinTower(c)
    local e = (GlobalState.blazeRadioBuiltin or {})[c.label] or {}
    local a = e.access
    return { label = c.label, short = c.short, coords = c.coords, range = tonumber(e.range) or c.range, configRange = c.range,
        key = 'cfg:' .. c.label, builtin = true, off = e.off == true, edited = e.range ~= nil,
        access = a and vec3(a.x, a.y, a.z) or c.coords, hasAccess = a ~= nil }
end
AddStateBagChangeHandler('blazeRadioJammers', 'global', function() SetTimeout(0, function() jammerCache = nil end) end)

-- Jamming at pos: 'jammed' inside an active jammer, 'fringe' just outside it, nil when clear
local function jamAt(pos)
    if not Config.Jammers.Enabled then return nil end
    local result
    local list = activeJammers()
    for i = 1, #list do
        local d = #(pos - list[i].coords)
        if d <= list[i].radius then return 'jammed' end
        if d <= list[i].outer then result = 'fringe' end
    end
    return result
end
Radio.jamAt = jamAt

-- Returns strength 0-1, the tower giving it, the nearest tower + flat distance (for /radiosignal), and the jam state
local function rangeBoost()
    local veh = cache.vehicle
    if veh and veh ~= 0 then
        return GetVehicleClass(veh) == 18 and S.EmergencyBoost or S.VehicleBoost
    end
    return 1.0
end

local function measure()
    local ped = cache.ped
    local pos = GetEntityCoords(ped)

    local jam = jamAt(pos)
    if jam == 'jammed' then return 0.0, nil, nil, 0, jam end

    local boost = rangeBoost()

    local towers = allTowers()
    local best, bestTower = 0.0, nil
    local nearest, nearestDist = nil, math.huge
    for i = 1, #towers do
        local t = towers[i]
        local d = #(pos.xy - t.coords.xy)
        if d < nearestDist then nearest, nearestDist = t, d end
        local s = 1.0 - d / (t.range * boost)
        if s > best then best, bestTower = s, t end
    end

    if best > 0 then
        if GetInteriorFromEntity(ped) ~= 0 then best = best - S.InteriorPenalty end
        if IsPedSwimmingUnderWater(ped) then best = 0 end
    end
    if best <= 0 then best, bestTower = 0.0, nil end
    -- fringe of a jammer: never better than 1 bar (heavy static)
    if jam == 'fringe' and best > 0 then best = math.min(best, S.Bars[3] - 0.01) end

    return best, bestTower, nearest, nearestDist, jam
end

local function barsFor(strength)
    if strength <= 0 then return 0 end
    if strength >= S.Bars[1] then return 4 end
    if strength >= S.Bars[2] then return 3 end
    if strength >= S.Bars[3] then return 2 end
    return 1
end

function Radio.pushSignal()
    sig.sent = true
    NUI.send('signal', {
        bars = sig.bars,
        tower = sig.tower,
        cutOff = sig.cutOff,
        jammed = sig.jammed,
        talkaround = sig.talkaround,
        enabled = S.Enabled,
    })
end

local function cutOff()
    sig.cutOff = true
    -- end anyone mid-transmission first, pma-voice ignores their "stopped talking" once the radio is disabled
    local talking = {}
    for id in pairs(state.talking) do talking[#talking + 1] = id end
    for i = 1, #talking do
        TriggerEvent('pma-voice:setTalkingOnRadio', talking[i], false)
    end
    exports['pma-voice']:addRadioDisableBit(S.DisableBit)
    NUI.send('talkReset')
    notify(sig.jammed and 'Radio jammed. Something nearby is blocking the signal.' or 'No signal. Get closer to a tower.', 'error')
end

local function restore(silent)
    sig.cutOff = false
    exports['pma-voice']:removeRadioDisableBit(S.DisableBit)
    if not silent then notify('Signal restored.', 'success') end
end

function Radio.refreshSignal()
    local bars, tower, jam, towerKey
    if not S.Enabled then
        bars, tower = 4, nil
    elseif Radio.atStation and Radio.atStation() then
        bars, tower = 4, 'BASE' -- wired to the network
    elseif channelIgnoresTowers(state.channel) then
        jam = Config.Jammers.JamDirect and jamAt(GetEntityCoords(cache.ped)) == 'jammed' and 'jammed' or nil
        bars, tower = jam and 0 or 4, jam and 'JAMMED' or 'DIRECT'
    else
        local strength, t, _, _, j = measure()
        jam = j
        bars, tower = barsFor(strength), j == 'jammed' and 'JAMMED' or (t and t.short or nil)
        towerKey = j ~= 'jammed' and t and t.key or nil
    end
    if towerKey ~= sig.towerKey then
        sig.towerKey = towerKey
        LocalPlayer.state:set('radioTower', towerKey, true)
    end
    local jammed = jam == 'jammed'
    if jammed ~= sig.jammed then sig.jammed = jammed; sig.sent = false end

    -- no tower but not jammed: talkaround (direct, short range, 1 bar)
    local talkaround = TA.Enabled == true and S.Enabled and state.channel ~= 0 and bars == 0 and not jammed
        and tower ~= 'BASE'
        and not channelIgnoresTowers(state.channel)
    if talkaround then bars, tower = 1, 'TALKAROUND' end
    if talkaround ~= sig.talkaround then
        sig.talkaround = talkaround
        sig.sent = false
        LocalPlayer.state:set('blazeTalkaround', talkaround, true)
        if state.channel ~= 0 then
            notify(talkaround and ('No tower. Talkaround: only radios within %d m hear you.'):format(TA.Range or 400) or 'Tower signal back.', talkaround and 'warning' or 'success')
        end
    end

    local changed = bars ~= sig.bars or tower ~= sig.tower or not sig.sent
    if bars ~= sig.bars or LocalPlayer.state.radioSignal == nil then
        LocalPlayer.state:set('radioSignal', bars, true)
    end
    sig.bars, sig.tower = bars, tower

    local shouldCut = state.channel ~= 0 and bars == 0
    if shouldCut and not sig.cutOff then
        cutOff()
        changed = true
    elseif not shouldCut and sig.cutOff then
        restore(state.channel == 0)
        changed = true
    end

    if changed then Radio.pushSignal() end
end

function Radio.isCutOff()
    return sig.cutOff
end

function Radio.inTalkaround() return sig.talkaround end

-- Talkaround reaches only Config.Talkaround.Range: true = this talker is out of reach (you or they are on talkaround)
function Radio.talkaroundBlocks(src)
    if not TA.Enabled then return false end
    if not sig.talkaround and not Player(src).state.blazeTalkaround then return false end
    local p = GetPlayerFromServerId(src)
    if p == -1 then return true end -- not even streamed in: far away
    return #(GetEntityCoords(GetPlayerPed(p)) - GetEntityCoords(cache.ped)) > (TA.Range or 400)
end

-- Your bars right now (4 when coverage is off)
function Radio.signalBars()
    if not S.Enabled then return 4 end
    return sig.bars
end

-- Static level (0-1) for a talker: the weaker of your link and theirs
function Radio.staticFor(src)
    if not S.Enabled then return 0 end
    if channelIgnoresTowers(state.channel) then
        return Config.Jammers.JamDirect and jamAt(GetEntityCoords(cache.ped)) == 'fringe' and (S.Static[1] or 0) or 0
    end
    if sig.talkaround or Player(src).state.blazeTalkaround then return S.Static[2] or 0.45 end
    local theirs = tonumber(Player(src).state.radioSignal) or 4
    local eff = math.max(1, math.min(sig.bars, theirs))
    return S.Static[eff] or 0
end

-- Slow check (Config.Signal.Interval) only while the radio is on or open
CreateThread(function()
    while true do
        local active = state.channel ~= 0 or state.open
        if active then Radio.refreshSignal() end
        Wait(active and S.Interval or 2000)
    end
end)

-- Signal you'd get from one tower where you stand (tower info screens): strength 0-1, bars, flat distance
function Radio.towerStrength(t)
    local ped = cache.ped
    local pos = GetEntityCoords(ped)
    local d = #(pos.xy - t.coords.xy)
    local s = 1.0 - d / (t.range * rangeBoost())
    if s > 0 and GetInteriorFromEntity(ped) ~= 0 then s = s - S.InteriorPenalty end
    if s < 0 then s = 0.0 end
    return s, barsFor(s), d
end
Radio.linkedTowerKey = function() return sig.towerKey end

-- for the signal finder (client/finder.lua)
Radio.measureSignal = function() return measure() end
Radio.allTowers = function() return allTowers() end
Radio.barsFor = function(strength) return barsFor(strength) end

-- Text report of your signal (/radiosignal when the signal finder is off)
function Radio.signalReport()
    local strength, tower, nearest, dist, jam = measure()
    local pos = GetEntityCoords(cache.ped)
    local lines = {
        ('Signal: %d/4 bars (%d%%)'):format(barsFor(strength), math.floor(strength * 100 + 0.5)),
        jam == 'jammed' and 'Linked to: none (JAMMED)' or (tower and ('Linked to: %s'):format(tower.label) or 'Linked to: none'),
    }
    if jam == 'fringe' then lines[#lines + 1] = 'A jammer nearby is causing interference.' end
    if nearest then
        lines[#lines + 1] = ('Nearest tower: %s, %d m (range %d m)'):format(nearest.label, math.floor(dist), math.floor(nearest.range))
    end
    lines[#lines + 1] = ('You: %.1f, %.1f, %.1f'):format(pos.x, pos.y, pos.z)
    lib.notify({ title = 'Radio signal', description = table.concat(lines, '  \n'), type = 'inform', duration = 10000 })
end

RegisterCommand('radiosignal', function(_, args)
    if args[1] == 'info' then return Radio.signalReport() end
    if Radio.toggleFinder then Radio.toggleFinder() else Radio.signalReport() end
end, false)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if sig.cutOff then exports['pma-voice']:removeRadioDisableBit(S.DisableBit) end
end)
