-- Blaze Radio - server
-- The member list here is the source of truth: channel -> { [source] = { name, callsign } }

-- pma-voice reads its click volumes when a player's client loads, so this covers everyone who joins from now on
if Config.Tones and Config.Tones.PmaVoiceClicks == false then
    SetConvarReplicated('voice_onClickVolume', '0')
    SetConvarReplicated('voice_offClickVolume', '0')
end

local members = {}        -- [channel] = { [src] = { name = string, callsign = string } }

-- For server/scan.lua: name + call sign of a member
function RadioMemberInfo(ch, src)
    return members[ch] and members[ch][src] or nil
end

-- For server/stations.lua: everyone on a channel { [src] = { name, callsign } }
function RadioChannelMembers(ch)
    return members[ch] or {}
end
local playerChannel = {}  -- [src] = channel
local nicknames = {}      -- [citizenid] = string | false (cache)
local lastNickChange = {} -- [src] = os.time()
local busy, dirty = {}, {}

local function notify(src, description, type)
    TriggerClientEvent('ox_lib:notify', src, {
        title = 'Radio',
        description = description,
        type = type or 'inform',
    })
end

---------------------------------------------------------------------
-- Database
---------------------------------------------------------------------
MySQL.ready(function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `blaze_radio_profiles` (
            `citizenid` VARCHAR(50) NOT NULL,
            `nickname` VARCHAR(32) NULL DEFAULT NULL,
            `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (`citizenid`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]])
end)

local function getNickname(citizenid)
    if not citizenid then return nil end
    local cached = nicknames[citizenid]
    if cached == nil then
        local row = MySQL.scalar.await('SELECT nickname FROM blaze_radio_profiles WHERE citizenid = ?', { citizenid })
        cached = (type(row) == 'string' and row ~= '') and row or false
        nicknames[citizenid] = cached
    end
    return cached or nil
end

---------------------------------------------------------------------
-- Player info
---------------------------------------------------------------------
local function getCallsign(player)
    local cs = player.PlayerData.metadata and player.PlayerData.metadata.callsign
    if type(cs) ~= 'string' then return '' end
    cs = cs:match('^%s*(.-)%s*$')
    if cs == '' or cs:upper() == 'NO CALLSIGN' then return '' end
    return cs
end

local function getCharName(player)
    local ci = player.PlayerData.charinfo or {}
    local name = ('%s %s'):format(ci.firstname or '', ci.lastname or ''):match('^%s*(.-)%s*$')
    return name ~= '' and name or GetPlayerName(player.PlayerData.source) or 'Unknown'
end

-- May yield (database read on first use)
local function buildInfo(src)
    local player = exports.qbx_core:GetPlayer(src)
    if not player then
        return { name = GetPlayerName(src) or ('ID ' .. src), callsign = '', nickname = nil }
    end
    local nick = getNickname(player.PlayerData.citizenid)
    return {
        name = nick or getCharName(player),
        callsign = getCallsign(player),
        nickname = nick,
    }
end

---------------------------------------------------------------------
-- Member list
---------------------------------------------------------------------
local function buildList(ch)
    local list = {}
    for src, info in pairs(members[ch] or {}) do
        list[#list + 1] = { id = src, name = info.name, callsign = info.callsign }
    end
    table.sort(list, function(a, b)
        if a.callsign ~= b.callsign then
            if a.callsign == '' then return false end
            if b.callsign == '' then return true end
            return a.callsign < b.callsign
        end
        return a.name < b.name
    end)
    return list
end

-- Sends a channel's list only to the players in it
local function sendChannel(ch)
    local chMembers = members[ch]
    if not chMembers then return end
    local list = buildList(ch)
    for src in pairs(chMembers) do
        TriggerClientEvent('blaze_radio:client:members', src, ch, list)
    end
end

local function removeMember(src)
    local old = playerChannel[src]
    if not old then return end
    playerChannel[src] = nil
    if members[old] then
        members[old][src] = nil
        if next(members[old]) then
            sendChannel(old)
        else
            members[old] = nil
        end
    end
end

-- Syncs our table with the channel pma-voice says the player is on
local function applyState(src)
    if not GetPlayerName(src) then
        removeMember(src)
        return
    end

    local ch = tonumber(Player(src).state.radioChannel) or 0
    if ch == 0 then
        if playerChannel[src] then removeMember(src) end
        TriggerClientEvent('blaze_radio:client:members', src, 0, {})
        return
    end

    local info = buildInfo(src) -- may yield
    ch = tonumber(Player(src).state.radioChannel) or 0
    if ch == 0 or not GetPlayerName(src) then
        removeMember(src)
        if GetPlayerName(src) then TriggerClientEvent('blaze_radio:client:members', src, 0, {}) end
        return
    end

    local old = playerChannel[src]
    if old ~= ch then
        removeMember(src)
        playerChannel[src] = ch
        members[ch] = members[ch] or {}
        members[ch][src] = { name = info.name, callsign = info.callsign }
        sendChannel(ch)
        TriggerEvent('blaze_radio:server:joinedChannel', src, ch, old)
        Logs.log('channel', src, ('Joined channel %s.'):format(Logs.channel(ch)), { From = old and Logs.channel(old) or 'off' })
        return
    end

    local cur = members[ch] and members[ch][src]
    if not cur or cur.name ~= info.name or cur.callsign ~= info.callsign then
        members[ch] = members[ch] or {}
        members[ch][src] = { name = info.name, callsign = info.callsign }
        sendChannel(ch)
    else
        -- nothing changed, but make sure the asking player has the list
        TriggerClientEvent('blaze_radio:client:members', src, ch, buildList(ch))
    end
end

local function reconcile(src)
    src = tonumber(src)
    if not src or src <= 0 then return end
    if busy[src] then
        dirty[src] = true
        return
    end
    busy[src] = true
    CreateThread(function()
        repeat
            dirty[src] = nil
            local ok, err = pcall(applyState, src)
            if not ok then print(('^1[blaze_radio] sync error for %s: %s^0'):format(src, err)) end
        until not dirty[src]
        busy[src] = nil
    end)
end

-- pma-voice sets Player(src).state.radioChannel whenever a join/leave goes through (or is rejected)
AddStateBagChangeHandler('radioChannel', nil, function(bagName)
    local src = GetPlayerFromStateBagName(bagName)
    if not src or src == 0 then return end
    SetTimeout(0, function() reconcile(src) end)
end)

-- Client asks after it changes channel (backup for the state bag handler)
RegisterNetEvent('blaze_radio:server:sync', function()
    reconcile(source)
end)

AddEventHandler('playerDropped', function()
    local src = source
    removeMember(src)
    lastNickChange[src] = nil
    busy[src], dirty[src] = nil, nil
end)

---------------------------------------------------------------------
-- Locked channels (the real lock)
---------------------------------------------------------------------
local function canUseChannel(src, ch)
    if not Config.IsLocked(ch) then return true end
    -- at a base station that is allowed on this channel (server/stations.lua)
    if StationAllows and StationAllows(src, ch) then return true end
    local player = exports.qbx_core:GetPlayer(src)
    if not player then return false end
    return Config.JobAllowed(ch, player.PlayerData.job)
end

-- A check stays registered once added; it reads the live channel list, so a channel that is
-- unlocked later simply lets everyone in. New locked channels (/radiochannels) get added here.
local checked = {}
local function registerChecks(quiet)
    local count, added = 0, 0
    for ch in pairs(Config.Channels) do
        if Config.IsLocked(ch) then
            count = count + 1
            if not checked[ch] then
                local channel = ch
                exports['pma-voice']:addChannelCheck(channel, function(source)
                    return canUseChannel(source, channel)
                end)
                checked[ch] = true
                added = added + 1
            end
        end
    end
    if not quiet or added > 0 then
        print(('[blaze_radio] %d locked channel(s) registered with pma-voice'):format(count))
    end
end

CreateThread(registerChecks)

-- A channel above Config.MaxChannel (or below MinChannel) can never be joined: say so at start
CreateThread(function()
    for ch, c in pairs(Config.Channels) do
        if type(ch) == 'number' and (ch > Config.MaxChannel or ch < Config.MinChannel) then
            print(('^3[blaze_radio] Channel %s (%s) is outside Config.MinChannel-MaxChannel (%s-%s): nobody can join it. Raise Config.MaxChannel.^0'):format(
                tostring(ch), c.label or '?', Config.MinChannel, Config.MaxChannel))
        end
    end
end)

AddEventHandler('onResourceStart', function(res)
    if res == 'pma-voice' then
        checked = {}
        SetTimeout(500, registerChecks)
    end
end)

-- Kick players off locked channels they no longer qualify for (went off duty, lost the job)
local function recheckAccess(src)
    local ch = playerChannel[src] or tonumber(Player(src).state.radioChannel)
    if not ch or ch == 0 or not Config.IsLocked(ch) then return end
    if not canUseChannel(src, ch) then
        exports['pma-voice']:setPlayerRadio(src, 0)
        notify(src, ('You were removed from %s.'):format(Config.ChannelLabel(ch)), 'error')
    end
end

AddEventHandler('QBCore:Server:SetDuty', function(src)
    SetTimeout(0, function() recheckAccess(src) end)
end)

AddEventHandler('QBCore:Server:OnJobUpdate', function(src)
    SetTimeout(0, function() recheckAccess(src) end)
end)

-- /radiochannels changed something: lock new channels, remove anyone who no longer qualifies
AddEventHandler('blaze_radio:channelsChanged', function()
    registerChecks(true)
    for _, p in ipairs(GetPlayers()) do recheckAccess(tonumber(p)) end
end)

AddEventHandler('qbx_core:server:onSetMetaData', function(key, _, _, src)
    if key == 'callsign' and src and playerChannel[src] then
        reconcile(src)
    end
end)

---------------------------------------------------------------------
-- Nicknames
---------------------------------------------------------------------
local function cleanNickname(raw)
    if type(raw) ~= 'string' then return nil, 'Invalid nickname.' end
    local s = raw:gsub('%c', ''):gsub("[^%w %-_%.'#/]", ''):gsub('%s+', ' ')
    s = s:match('^%s*(.-)%s*$')
    if #s > Config.NicknameMaxLength then
        s = s:sub(1, Config.NicknameMaxLength):match('^(.-)%s*$')
    end
    if s == '' then return '' end

    local squashed = s:lower():gsub('[^%w]', '')
    for i = 1, #Config.BlockedWords do
        if squashed:find(Config.BlockedWords[i]:lower(), 1, true) then
            return nil, 'That nickname is not allowed.'
        end
    end
    return s
end

lib.callback.register('blaze_radio:setNickname', function(src, raw)
    local player = exports.qbx_core:GetPlayer(src)
    if not player then return false, 'Character not loaded.' end

    local now = os.time()
    if lastNickChange[src] and now - lastNickChange[src] < Config.NicknameCooldown then
        return false, 'Wait a moment before changing your nickname again.'
    end

    local nick, err = cleanNickname(raw)
    if not nick then return false, err end

    local cid = player.PlayerData.citizenid
    lastNickChange[src] = now
    MySQL.prepare.await([[
        INSERT INTO blaze_radio_profiles (citizenid, nickname) VALUES (?, ?)
        ON DUPLICATE KEY UPDATE nickname = VALUES(nickname)
    ]], { cid, nick ~= '' and nick or nil })
    nicknames[cid] = nick ~= '' and nick or false
    Logs.log('nickname', src, nick ~= '' and ('Radio nickname set to "%s".'):format(nick) or 'Radio nickname cleared.')

    if playerChannel[src] then reconcile(src) end
    return true, nick
end)

lib.callback.register('blaze_radio:getProfile', function(src)
    local info = buildInfo(src)
    return { name = info.name, callsign = info.callsign, nickname = info.nickname or '' }
end)

-- Logging out to character select takes the player off the member list
AddEventHandler('qbx_core:server:playerLoggedOut', function(src)
    removeMember(src)
end)

---------------------------------------------------------------------
-- Emergency button: alert everyone on the presser's channel
---------------------------------------------------------------------
local lastEmergency = {}
RegisterNetEvent('blaze_radio:server:emergency', function(kind)
    local src = source
    local E = Config.Emergency or {}
    kind = kind == 'mandown' and 'mandown' or 'button'
    if kind == 'button' and not E.Enabled then return end
    if kind == 'mandown' and not (Config.ManDown and Config.ManDown.Enabled) then return end
    local ch = playerChannel[src]
    if not ch or not members[ch] then return end
    local now = os.time()
    local key = kind == 'mandown' and -src or src -- man-down has its own cooldown
    if lastEmergency[key] and now - lastEmergency[key] < (E.Cooldown or 30) then return end
    lastEmergency[key] = now

    local info = buildInfo(src)
    local coords = GetEntityCoords(GetPlayerPed(src))
    local data = {
        id = src, name = info.name, callsign = info.callsign or '',
        channel = Config.FormatChannel(ch), coords = coords, kind = kind,
    }
    for member in pairs(members[ch]) do
        TriggerClientEvent('blaze_radio:client:emergency', member, data)
    end
    Logs.log('emergency', src, (kind == 'mandown' and 'MAN DOWN alert (went down) on channel %s.' or 'Pressed the emergency button on channel %s.'):format(Logs.channel(ch)), {
        Callsign = data.callsign ~= '' and data.callsign or 'none',
        Coords = ('%.1f, %.1f, %.1f'):format(coords.x, coords.y, coords.z),
    })
end)

---------------------------------------------------------------------
-- Battery: spare swap (takes the item) and logs
---------------------------------------------------------------------
lib.callback.register('blaze_radio:battery:swap', function(src, oldLevel)
    local B = Config.Battery or {}
    if not B.Enabled then return false, 'Radio batteries are turned off.' end
    if not exports.ox_inventory:RemoveItem(src, B.Item, 1) then return false, 'You don\'t have a spare battery.' end
    Logs.log('battery', src, 'Swapped in a fresh radio battery.', { Old = ('%s%%'):format(tonumber(oldLevel) or '?') })
    return true
end)

local lastBatteryLog = {}
RegisterNetEvent('blaze_radio:server:batteryLog', function(kind)
    local src = source
    if kind ~= 'dead' then return end
    local now = os.time()
    if lastBatteryLog[src] and now - lastBatteryLog[src] < 60 then return end
    lastBatteryLog[src] = now
    Logs.log('battery', src, 'Radio battery died.')
end)

AddEventHandler('playerDropped', function()
    lastEmergency[source] = nil
    lastEmergency[-source] = nil
    lastBatteryLog[source] = nil
end)

---------------------------------------------------------------------
-- Unit locations: members of channels with blips = true see each other on the map
---------------------------------------------------------------------
CreateThread(function()
    local U = Config.UnitBlips or {}
    if not U.Enabled then return end
    while true do
        Wait((U.Interval or 3) * 1000)
        for ch, list in pairs(members) do
            local c = Config.Channels[ch]
            if c and c.blips then
                local units, ids = {}, {}
                for src, m in pairs(list) do
                    local ped = GetPlayerPed(src)
                    if ped ~= 0 then
                        local p = GetEntityCoords(ped)
                        units[#units + 1] = { id = src, x = p.x, y = p.y, z = p.z, h = GetEntityHeading(ped), label = m.callsign ~= '' and ('%s · %s'):format(m.callsign, m.name) or m.name }
                        ids[#ids + 1] = src
                    end
                end
                if #units > 1 then
                    for i = 1, #ids do TriggerClientEvent('blaze_radio:client:unitBlips', ids[i], ch, units) end
                end
            end
        end
    end
end)

-- Channel list on the radio: how many are on each channel (only channels this player may use)
lib.callback.register('blaze_radio:channelCounts', function(src, chs)
    local out = {}
    if type(chs) ~= 'table' then return out end
    for i = 1, math.min(#chs, 300) do
        local ch = Config.NormalizeChannel(chs[i])
        local n = 0
        if ch and canUseChannel(src, ch) then
            for _ in pairs(RadioChannelMembers(ch)) do n = n + 1 end
        end
        out[i] = n
    end
    return out
end)
