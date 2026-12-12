-- Blaze Radio - server: scan mode
-- pma-voice only knows one channel per player. For scanning we add the scanner to the voice lists of the
-- scanned channel's members (listen-only: the scanner never sends to that channel), and tell the scanner
-- who is talking there so its client can play them with the radio effect.

if not Config.Scan.Enabled then return end

local wanted = {}    -- [src] = { ch, ... } what the client asked to scan (presets)
local scanning = {}  -- [src] = { [ch] = true } what is live right now
local byChannel = {} -- [ch] = { [src] = true }

local function voiceMembers(ch)
    local ok, list = pcall(function() return exports['pma-voice']:getPlayersInRadioChannel(ch) end)
    return ok and type(list) == 'table' and list or {}
end

local function homeOf(src)
    return tonumber(Player(src).state.radioChannel) or 0
end

-- Add / remove the scanner on every member's pma-voice radio list
local function attach(src, ch)
    scanning[src] = scanning[src] or {}
    if scanning[src][ch] then return end
    scanning[src][ch] = true
    byChannel[ch] = byChannel[ch] or {}
    byChannel[ch][src] = true
    for member in pairs(voiceMembers(ch)) do
        if member ~= src then TriggerClientEvent('pma-voice:addPlayerToRadio', member, src, '') end
    end
end

local function detach(src, ch, silent)
    if not (scanning[src] and scanning[src][ch]) then return end
    scanning[src][ch] = nil
    if byChannel[ch] then
        byChannel[ch][src] = nil
        if not next(byChannel[ch]) then byChannel[ch] = nil end
    end
    if silent then return end
    for member in pairs(voiceMembers(ch)) do
        if member ~= src then TriggerClientEvent('pma-voice:removePlayerFromRadio', member, src) end
    end
    TriggerClientEvent('blaze_radio:client:scanStop', src, ch)
end

local function detachAll(src)
    for ch in pairs(scanning[src] or {}) do detach(src, ch) end
    scanning[src] = nil
end

-- Works out which of the wanted channels this player may scan right now
local function apply(src)
    local list = wanted[src]
    local player = exports.qbx_core:GetPlayer(src)
    if not list or #list == 0 or not player or homeOf(src) == 0 then
        detachAll(src)
        wanted[src] = list and #list > 0 and list or nil
        TriggerClientEvent('blaze_radio:client:scanState', src, {})
        return
    end
    local job = player.PlayerData.job
    local home = homeOf(src)
    local keep, live = {}, {}
    for i = 1, #list do
        local ch = list[i]
        if ch ~= home and Config.CanScan(ch, job) then keep[ch] = true end
    end
    for ch in pairs(scanning[src] or {}) do
        -- now its own channel: it is a real member there, so remove quietly
        if not keep[ch] then detach(src, ch, ch == home) end
    end
    for ch in pairs(keep) do
        attach(src, ch)
        live[#live + 1] = ch
    end
    table.sort(live)
    TriggerClientEvent('blaze_radio:client:scanState', src, live)
end

RegisterNetEvent('blaze_radio:server:setScan', function(list)
    local src = source
    local clean, seen = {}, {}
    if type(list) == 'table' then
        for i = 1, math.min(#list, 9) do
            local ch = Config.NormalizeChannel(list[i])
            if ch and not seen[ch] then
                seen[ch] = true
                clean[#clean + 1] = ch
            end
        end
    end
    wanted[src] = clean
    apply(src)
end)

-- Someone joined a channel (from server/main.lua)
AddEventHandler('blaze_radio:server:joinedChannel', function(src, ch)
    -- a scanner made a scanned channel its own: it's a real member now, drop the scan quietly
    if scanning[src] and scanning[src][ch] then detach(src, ch, true) end
    -- the new member's pma-voice list came from pma-voice and doesn't know our scanners: add them
    for scanner in pairs(byChannel[ch] or {}) do
        if scanner ~= src then TriggerClientEvent('pma-voice:addPlayerToRadio', src, scanner, '') end
    end
    if wanted[src] then SetTimeout(250, function() apply(src) end) end
end)

-- Home channel changed or radio off: re-check (state bag set by pma-voice)
AddStateBagChangeHandler('radioChannel', nil, function(bagName, _, value)
    local src = GetPlayerFromStateBagName(bagName)
    if not src or src == 0 or not wanted[src] then return end
    SetTimeout(300, function()
        if GetPlayerName(src) then apply(src) end
    end)
end)

-- Pass "who is talking" on scanned channels to the scanners
RegisterNetEvent('pma-voice:setTalkingOnRadio', function(talking)
    local src = source
    local ch = homeOf(src)
    local list = byChannel[ch]
    if not list then return end
    local info = RadioMemberInfo(ch, src)
    local payload = {
        id = src,
        talking = talking == true,
        channel = Config.FormatChannel(ch),
        label = Config.ChannelLabel(ch),
        name = info and info.name or nil,
        callsign = info and info.callsign or nil,
    }
    for scanner in pairs(list) do
        if scanner ~= src then TriggerClientEvent('blaze_radio:client:scanTalk', scanner, payload) end
    end
end)

-- Job / duty changes can take scan access away
local function recheck(src)
    src = tonumber(src)
    if src and wanted[src] then SetTimeout(500, function() apply(src) end) end
end
AddEventHandler('QBCore:Server:SetDuty', recheck)
AddEventHandler('QBCore:Server:OnJobUpdate', recheck)

AddEventHandler('playerDropped', function()
    local src = source
    detachAll(src)
    wanted[src] = nil
end)

AddEventHandler('qbx_core:server:playerLoggedOut', function(src)
    detachAll(src)
    wanted[src] = nil
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for src in pairs(scanning) do detachAll(src) end
end)
