-- Blaze Radio - server: scan mode
-- pma-voice only knows one channel per player. For scanning we add the scanner to the voice lists of the
-- scanned channel's members (listen-only: the scanner never sends to that channel), and tell the scanner
-- who is talking there so its client can play them with the radio effect.

if not Config.Scan.Enabled then return end

local wanted = {}    -- [src] = { ch, ... } what the client asked to scan (presets)
local scanning = {}  -- [src] = { [ch] = true } what is live right now

local function homeOf(src)
    return tonumber(Player(src).state.radioChannel) or 0
end

-- Listen-only on a channel (server/listen.lua does the pma-voice lists)
local function attach(src, ch)
    scanning[src] = scanning[src] or {}
    if scanning[src][ch] then return end
    scanning[src][ch] = true
    Listen.add(src, ch, 'scan')
end

local function detach(src, ch, silent)
    if not (scanning[src] and scanning[src][ch]) then return end
    scanning[src][ch] = nil
    Listen.remove(src, ch, 'scan', silent)
    if not silent then TriggerClientEvent('blaze_radio:client:scanStop', src, ch) end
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

-- Someone joined a channel (from server/main.lua; server/listen.lua fixes the voice lists)
AddEventHandler('blaze_radio:server:joinedChannel', function(src, ch)
    -- a scanner made a scanned channel its own: it's a real member now
    if scanning[src] and scanning[src][ch] then scanning[src][ch] = nil end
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

-- Job / duty changes can take scan access away
local function recheck(src)
    src = tonumber(src)
    if src and wanted[src] then SetTimeout(500, function() apply(src) end) end
end
AddEventHandler('QBCore:Server:SetDuty', recheck)
AddEventHandler('QBCore:Server:OnJobUpdate', recheck)

AddEventHandler('playerDropped', function()
    local src = source
    scanning[src] = nil -- server/listen.lua clears the voice lists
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
