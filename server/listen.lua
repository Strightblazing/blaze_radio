-- Blaze Radio - server: listen-only audio
-- pma-voice only knows one channel per player. To let someone hear another channel without joining it
-- (scan mode, base station room speakers) we add them to the voice lists of that channel's members.
-- They never send to it. Several reasons can hold the same player on the same channel at once.

Listen = {}

local holds = {}     -- [src] = { [ch] = { [reason] = true } }
local byChannel = {} -- [ch] = { [src] = true }

function Listen.voiceMembers(ch)
    local ok, list = pcall(function() return exports['pma-voice']:getPlayersInRadioChannel(ch) end)
    return ok and type(list) == 'table' and list or {}
end

function Listen.has(src, ch, reason)
    local h = holds[src] and holds[src][ch]
    if not h then return false end
    if reason then return h[reason] == true end
    return next(h) ~= nil
end

-- Reasons holding src on ch (table, or nil)
function Listen.reasons(src, ch)
    return holds[src] and holds[src][ch] or nil
end

function Listen.listeners(ch)
    return byChannel[ch]
end

function Listen.add(src, ch, reason)
    holds[src] = holds[src] or {}
    local h = holds[src][ch]
    if h then h[reason] = true; return end
    holds[src][ch] = { [reason] = true }
    byChannel[ch] = byChannel[ch] or {}
    byChannel[ch][src] = true
    for member in pairs(Listen.voiceMembers(ch)) do
        if member ~= src then TriggerClientEvent('pma-voice:addPlayerToRadio', member, src, '') end
    end
end

local function unhook(src, ch, silent)
    holds[src][ch] = nil
    if not next(holds[src]) then holds[src] = nil end
    if byChannel[ch] then
        byChannel[ch][src] = nil
        if not next(byChannel[ch]) then byChannel[ch] = nil end
    end
    if silent then return end
    for member in pairs(Listen.voiceMembers(ch)) do
        if member ~= src then TriggerClientEvent('pma-voice:removePlayerFromRadio', member, src) end
    end
    TriggerClientEvent('blaze_radio:client:listenStop', src, ch)
end

-- silent: they are a real member of ch now, so leave the voice lists alone
function Listen.remove(src, ch, reason, silent)
    local h = holds[src] and holds[src][ch]
    if not h or not h[reason] then return end
    h[reason] = nil
    if next(h) then return end
    unhook(src, ch, silent)
end

function Listen.dropAll(src)
    for ch in pairs(holds[src] or {}) do unhook(src, ch, false) end
    holds[src] = nil
end

-- Someone joined a channel (from server/main.lua)
AddEventHandler('blaze_radio:server:joinedChannel', function(src, ch)
    -- a listener made the channel its own: it's a real member now, drop every hold quietly
    if holds[src] and holds[src][ch] then unhook(src, ch, true) end
    -- the new member's pma-voice list came from pma-voice and doesn't know our listeners: add them
    for listener in pairs(byChannel[ch] or {}) do
        if listener ~= src then TriggerClientEvent('pma-voice:addPlayerToRadio', src, listener, '') end
    end
end)

-- Pass "who is talking" to listeners: scan plays it on the radio, a room speaker plays it from the desk
RegisterNetEvent('pma-voice:setTalkingOnRadio', function(talking)
    local src = source
    local ch = tonumber(Player(src).state.radioChannel) or 0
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
    for listener in pairs(list) do
        if listener ~= src then
            local h = holds[listener] and holds[listener][ch] or {}
            if h.scan then
                TriggerClientEvent('blaze_radio:client:scanTalk', listener, payload)
            else
                for reason in pairs(h) do
                    local station = tonumber(reason:match('^speaker:(%d+)$'))
                    if station then
                        payload.station = station
                        TriggerClientEvent('blaze_radio:client:speakerTalk', listener, payload)
                        payload.station = nil
                        break
                    end
                end
            end
        end
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    holds[src] = nil
    for ch, l in pairs(byChannel) do
        l[src] = nil
        if not next(l) then byChannel[ch] = nil end
    end
end)

AddEventHandler('qbx_core:server:playerLoggedOut', function(src)
    Listen.dropAll(src)
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for src in pairs(holds) do Listen.dropAll(src) end
end)
