-- Blaze Radio - tower signal coverage
-- Your radio links through the nearest lore repeater tower (Config.Towers).
-- Weak signal = static. No signal = pma-voice radio disabled (can't talk or hear) until you're back in range.

local S = Config.Signal
local state = Radio.state

local sig = {
    bars = 4,
    tower = nil,   -- short name of the tower you're linked to
    cutOff = false,
    sent = false,  -- NUI has had at least one update
}

local function notify(description, type)
    if not S.Notify then return end
    lib.notify({ title = 'Radio', description = description, type = type or 'inform' })
end

local function channelIgnoresTowers(ch)
    local cfg = ch and ch ~= 0 and Config.Channels[ch]
    return cfg and cfg.ignoreTowers == true or false
end

-- Returns strength 0-1, the tower giving it, and the nearest tower + flat distance (for /radiosignal)
local function measure()
    local ped = cache.ped
    local pos = GetEntityCoords(ped)

    local boost = 1.0
    local veh = cache.vehicle
    if veh and veh ~= 0 then
        boost = GetVehicleClass(veh) == 18 and S.EmergencyBoost or S.VehicleBoost
    end

    local best, bestTower = 0.0, nil
    local nearest, nearestDist = nil, math.huge
    for i = 1, #Config.Towers do
        local t = Config.Towers[i]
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

    return best, bestTower, nearest, nearestDist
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
    notify('No signal. Get closer to a tower.', 'error')
end

local function restore(silent)
    sig.cutOff = false
    exports['pma-voice']:removeRadioDisableBit(S.DisableBit)
    if not silent then notify('Signal restored.', 'success') end
end

function Radio.refreshSignal()
    local bars, tower
    if not S.Enabled or channelIgnoresTowers(state.channel) then
        bars, tower = 4, S.Enabled and 'DIRECT' or nil
    else
        local strength, t = measure()
        bars, tower = barsFor(strength), t and t.short or nil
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

-- Static level (0-1) for a talker: the weaker of your link and theirs
function Radio.staticFor(src)
    if not S.Enabled or channelIgnoresTowers(state.channel) then return 0 end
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

RegisterCommand('radiosignal', function()
    local strength, tower, nearest, dist = measure()
    local pos = GetEntityCoords(cache.ped)
    local lines = {
        ('Signal: %d/4 bars (%d%%)'):format(barsFor(strength), math.floor(strength * 100 + 0.5)),
        tower and ('Linked to: %s'):format(tower.label) or 'Linked to: none',
    }
    if nearest then
        lines[#lines + 1] = ('Nearest tower: %s, %d m (range %d m)'):format(nearest.label, math.floor(dist), math.floor(nearest.range))
    end
    lines[#lines + 1] = ('You: %.1f, %.1f, %.1f'):format(pos.x, pos.y, pos.z)
    lib.notify({ title = 'Radio signal', description = table.concat(lines, '  \n'), type = 'inform', duration = 10000 })
end, false)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if sig.cutOff then exports['pma-voice']:removeRadioDisableBit(S.DisableBit) end
end)
