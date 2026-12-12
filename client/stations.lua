-- Blaze Radio - base stations (client)
-- Desk props stream in near the player. ox_target "Use base station" puts you on the station's channel
-- without a handheld; walking away puts you back on your handheld's channel. Room speaker audio, the
-- station antenna (client/signal.lua) and charging (client/battery.lua) hang off the same list.

local ST = Config.Stations or {}
if not ST.Enabled then
    function Radio.atStation() return false end
    return
end

local state = Radio.state
local SP = ST.Speaker or {}

local function notify(description, type)
    lib.notify({ title = 'Base station', description = description, type = type or 'inform' })
end

local list -- cached GlobalState.blazeRadioStations
local function stations()
    if not list then list = GlobalState.blazeRadioStations or {} end
    return list
end
function Radio.stations() return stations() end

local function byId(id)
    for _, s in ipairs(stations()) do
        if s.id == id then return s end
    end
end

local function coordsOf(s) return vec3(s.x, s.y, s.z) end

---------------------------------------------------------------------
-- At the console
---------------------------------------------------------------------
local desk -- { id, prev = handheld channel before, ch }

function Radio.atStation() return desk ~= nil end

function Radio.nearStationCharger()
    local C = ST.Charge or {}
    if not C.Enabled or not Radio.hasRadio() then return false end
    local pos = GetEntityCoords(cache.ped)
    for _, s in ipairs(stations()) do
        if #(pos - coordsOf(s)) <= (C.Range or 4.0) then return true end
    end
    return false
end

local function myJob()
    local pd = exports.qbx_core:GetPlayerData() or {}
    return pd.job
end

local function mayUse(s)
    return not s.jobs or Config.JobInList(myJob(), s.jobs)
end

local function stationChannels(s)
    local out, seen = { s.channel }, { [s.channel] = true }
    for _, c in ipairs(s.channels or {}) do
        if not seen[c] then seen[c] = true; out[#out + 1] = c end
    end
    return out
end

local function showDeskText()
    if not desk then return end
    lib.showTextUI(('Base station · CH %s %s  \nTalk with your radio key · walk away to leave'):format(
        Config.FormatChannel(desk.ch), Config.ChannelLabel(desk.ch)), { position = 'left-center', icon = 'tower-broadcast' })
end

local function leaveDesk(reason)
    if not desk then return end
    local prev = desk.prev
    desk = nil
    lib.hideTextUI()
    lib.callback('blaze_radio:stations:leave', false, function() end)
    -- back to the handheld (or off when there is none)
    if prev and prev ~= 0 and Radio.hasRadio() and not (Radio.batteryDead and Radio.batteryDead()) then
        Radio.join(prev)
        notify(reason or ('Back on your handheld: %s.'):format(Config.ChannelLabel(prev)), 'inform')
    else
        Radio.leave(true)
        notify(reason or 'You left the base station.', 'inform')
    end
    Radio.refreshSignal()
end
Radio.leaveStation = leaveDesk

local function switchTo(ch)
    if not desk then return end
    local ok, err = lib.callback.await('blaze_radio:stations:switch', false, ch)
    if not ok then return notify(err or 'Could not switch.', 'error') end
    desk.ch = ch
    Radio.join(ch, false, true)
    showDeskText()
end

local console

function console()
    if not desk then return end
    local s = byId(desk.id)
    if not s then return leaveDesk('The base station was removed.') end
    local members = lib.callback.await('blaze_radio:stations:members', false, desk.ch) or {}
    local opts = {
        { title = ('On the air: CH %s · %s'):format(Config.FormatChannel(desk.ch), Config.ChannelLabel(desk.ch)), description = 'Push to talk with your radio key', icon = 'tower-broadcast', readOnly = true },
    }
    local names = {}
    for i = 1, math.min(#members, 12) do
        local m = members[i]
        names[i] = (m.callsign and m.callsign ~= '' and (m.callsign .. ' ') or '') .. (m.name or ('#' .. m.id))
    end
    opts[#opts + 1] = {
        title = ('On this channel: %d'):format(#members),
        description = #names > 0 and table.concat(names, ' · ') .. (#members > 12 and ' ...' or '') or 'Nobody yet',
        icon = 'users', readOnly = true,
    }
    for _, ch in ipairs(stationChannels(s)) do
        if ch ~= desk.ch then
            opts[#opts + 1] = {
                title = ('Switch to CH %s · %s'):format(Config.FormatChannel(ch), Config.ChannelLabel(ch)),
                icon = 'right-left',
                onSelect = function() switchTo(ch); console() end,
            }
        end
    end
    opts[#opts + 1] = { title = 'Refresh', icon = 'rotate', onSelect = console }
    opts[#opts + 1] = { title = 'Leave the console', icon = 'right-from-bracket', onSelect = function() leaveDesk() end }
    lib.registerContext({ id = 'blaze_radio_console', title = s.label, options = opts })
    lib.showContext('blaze_radio_console')
end

local function useStation(s)
    if desk then
        if desk.id == s.id then return console() end
        leaveDesk()
    end
    if not mayUse(s) then return notify('This base station is not for your job.', 'error') end
    local ok, ch = lib.callback.await('blaze_radio:stations:use', false, s.id)
    if not ok then return notify(ch or 'You cannot use this base station.', 'error') end
    Radio.close()
    desk = { id = s.id, prev = state.channel, ch = ch }
    Radio.join(ch, false, true)
    Radio.refreshSignal()
    showDeskText()
    notify(('On the base station: %s.'):format(Config.ChannelLabel(ch)), 'success')
    console()
    -- walked off?
    CreateThread(function()
        while desk and desk.id == s.id do
            Wait(500)
            local cur = byId(s.id)
            if not cur then leaveDesk('The base station was removed.'); break end
            if #(GetEntityCoords(cache.ped) - coordsOf(cur)) > (ST.StayDistance or 3.5) or IsEntityDead(cache.ped) then
                leaveDesk()
                break
            end
        end
    end)
end

RegisterNetEvent('blaze_radio:client:stationChannel', function(ch)
    if not desk then return end
    desk.ch = ch
    Radio.join(ch, false, true)
    showDeskText()
end)

RegisterNetEvent('blaze_radio:client:stationGone', function()
    leaveDesk('The base station was removed.')
end)

---------------------------------------------------------------------
-- Props (local objects, only near the player)
---------------------------------------------------------------------
local spawned = {} -- [id] = { obj, model, x, y, z }

local function despawn(id)
    local o = spawned[id]
    if o and DoesEntityExist(o.obj) then
        pcall(function() exports.ox_target:removeLocalEntity(o.obj) end)
        DeleteEntity(o.obj)
    end
    spawned[id] = nil
end

local function addTarget(obj, id)
    exports.ox_target:addLocalEntity(obj, {
        {
            name = 'blaze_radio_station_use', icon = 'fa-solid fa-tower-broadcast', label = 'Use base station',
            distance = ST.UseDistance or 2.0,
            canInteract = function()
                local s = byId(id)
                return s ~= nil and mayUse(s)
            end,
            onSelect = function()
                local s = byId(id)
                if s then useStation(s) end
            end,
        },
        {
            name = 'blaze_radio_station_info', icon = 'fa-solid fa-circle-info', label = 'Base station info',
            distance = ST.UseDistance or 2.0,
            onSelect = function()
                local s = byId(id)
                if not s then return end
                local chs = {}
                for _, c in ipairs(stationChannels(s)) do chs[#chs + 1] = ('%s %s'):format(Config.FormatChannel(c), Config.ChannelLabel(c)) end
                lib.alertDialog({
                    header = s.label,
                    content = table.concat({
                        ('**On air:** CH %s %s'):format(Config.FormatChannel(s.live or s.channel), Config.ChannelLabel(s.live or s.channel)),
                        ('**Channels:** %s'):format(table.concat(chs, ', ')),
                        ('**For:** %s'):format(s.jobs and table.concat(s.jobs, ', ') or 'everyone'),
                        ('**Room speaker:** %s'):format(s.speaker and 'on' or 'off'),
                        ('**Antenna:** %s'):format((s.antenna or 0) > 0 and ('%d m'):format(math.floor(s.antenna)) or 'off'),
                    }, '  \n'),
                    centered = true,
                })
            end,
        },
        {
            name = 'blaze_radio_station_manage', icon = 'fa-solid fa-screwdriver-wrench', label = 'Manage base station',
            distance = ST.UseDistance or 2.0,
            canInteract = function() return Radio.isChannelAdmin and Radio.isChannelAdmin() end,
            onSelect = function()
                local s = byId(id)
                if s and Radio.stationMenu then Radio.stationMenu(s) end
            end,
        },
    })
end

local function spawn(s)
    local hash = joaat(s.model)
    if not IsModelInCdimage(hash) then return end
    if not pcall(lib.requestModel, hash, 5000) then return end
    local obj = CreateObjectNoOffset(hash, s.x, s.y, s.z, false, false, false)
    SetEntityHeading(obj, s.h or 0.0)
    FreezeEntityPosition(obj, true)
    SetModelAsNoLongerNeeded(hash)
    spawned[s.id] = { obj = obj, model = s.model, x = s.x, y = s.y, z = s.z }
    addTarget(obj, s.id)
end

local function stream()
    local all = stations()
    if #all == 0 and not next(spawned) then return end
    local pos = GetEntityCoords(cache.ped)
    local keep = {}
    for _, s in ipairs(all) do
        if #(pos - coordsOf(s)) <= (ST.DrawDistance or 150.0) then
            keep[s.id] = true
            local o = spawned[s.id]
            if o and (o.model ~= s.model or o.x ~= s.x or o.y ~= s.y or o.z ~= s.z or not DoesEntityExist(o.obj)) then
                despawn(s.id); o = nil
            end
            if not o then spawn(s) end
        end
    end
    for id in pairs(spawned) do
        if not keep[id] then despawn(id) end
    end
end

CreateThread(function()
    while true do
        stream()
        Wait(1500)
    end
end)

AddStateBagChangeHandler('blazeRadioStations', 'global', function(_, _, value)
    list = value or {}
    SetTimeout(0, stream)
end)

---------------------------------------------------------------------
-- Room speaker: the server adds us listen-only; play talkers quietly, fading with distance
---------------------------------------------------------------------
local submix
local function getSubmix()
    if submix then return submix end
    submix = CreateAudioSubmix('BlazeRadioSpeaker')
    SetAudioSubmixEffectRadioFx(submix, 0)
    SetAudioSubmixEffectParamInt(submix, 0, `default`, 1)
    AddAudioSubmixOutput(submix, 0)
    return submix
end

local talkers = {} -- [serverId] = { station, channel }

local function speakerVolume(s)
    if not s then return 0.0 end
    local d = #(GetEntityCoords(cache.ped) - coordsOf(s))
    local range = SP.Range or 8.0
    if d >= range then return 0.0 end
    local v = (SP.Volume or 0.35) * (1.0 - (d / range) * 0.8)
    return math.max(0.0, math.min(1.0, v))
end

local function stopTalker(id)
    if not talkers[id] then return end
    talkers[id] = nil
    MumbleSetVolumeOverrideByServerId(id, -1.0)
    MumbleSetSubmixForServerId(id, -1)
end

RegisterNetEvent('blaze_radio:client:speakerTalk', function(p)
    if type(p) ~= 'table' or not p.id then return end
    if not p.talking then return stopTalker(p.id) end
    if state.memberIds[p.id] then return end -- you hear them on your own radio already
    local s = byId(p.station)
    if not s then return end
    talkers[p.id] = { station = p.station, channel = p.channel }
    MumbleSetVolumeOverrideByServerId(p.id, speakerVolume(s))
    MumbleSetSubmixForServerId(p.id, getSubmix())
end)

RegisterNetEvent('blaze_radio:client:listenStop', function(ch)
    local label = Config.FormatChannel(ch)
    for id, t in pairs(talkers) do
        if t.channel == label then stopTalker(id) end
    end
end)

-- fade while walking around the room
CreateThread(function()
    while true do
        Wait(300)
        for id, t in pairs(talkers) do
            MumbleSetVolumeOverrideByServerId(id, speakerVolume(byId(t.station)))
        end
    end
end)

---------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------
local function reset()
    if desk then
        desk = nil
        lib.hideTextUI()
    end
    for id in pairs(talkers) do stopTalker(id) end
end
RegisterNetEvent('QBCore:Client:OnPlayerUnload', reset)
RegisterNetEvent('qbx_core:client:playerLoggedOut', reset)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    reset()
    for id in pairs(spawned) do despawn(id) end
end)
