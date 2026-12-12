-- Blaze Radio - server: base stations
-- Desk radios placed by admins. A player at the desk talks on the station's channel without a handheld
-- (StationAllows lets them through pma-voice's channel lock). Room speaker: people near the desk hear
-- the channel listen-only (server/listen.lua). Antenna: clients treat each station as a small tower.

local ST = Config.Stations or {}
if not ST.Enabled then return end

local stations = {} -- array, same shape as GlobalState.blazeRadioStations
local using = {}    -- [src] = { id = stationId, ch = channel }
local speakerHold = {} -- [src] = { id = stationId, ch = channel }

local function notify(src, description, type)
    TriggerClientEvent('ox_lib:notify', src, { title = 'Base station', description = description, type = type or 'inform' })
end

local function isAdmin(src)
    return IsPlayerAceAllowed(src, 'command.radiochannels')
end

local function byId(id)
    id = tonumber(id)
    for i = 1, #stations do
        if stations[i].id == id then return stations[i], i end
    end
end

local function coordsOf(s) return vec3(s.x, s.y, s.z) end

local function near(src, s, extra)
    local ped = GetPlayerPed(src)
    if ped == 0 then return false end
    return #(GetEntityCoords(ped) - coordsOf(s)) <= (ST.StayDistance or 3.5) + (extra or 0)
end

-- Channel a station is on right now: the console user's pick, else its home channel
local function liveChannel(s)
    for _, u in pairs(using) do
        if u.id == s.id and u.ch then return u.ch end
    end
    return s.channel
end

local function stationHas(s, ch)
    if s.channel == ch then return true end
    for _, c in ipairs(s.channels or {}) do
        if c == ch then return true end
    end
    return false
end

local function publish()
    local out = {}
    for i = 1, #stations do
        local s = stations[i]
        out[i] = {
            id = s.id, label = s.label, model = s.model, x = s.x, y = s.y, z = s.z, h = s.h,
            channel = s.channel, channels = s.channels, jobs = s.jobs, speaker = s.speaker, antenna = s.antenna,
            live = liveChannel(s),
        }
    end
    GlobalState.blazeRadioStations = out
end

---------------------------------------------------------------------
-- Database
---------------------------------------------------------------------
local function decodeList(raw)
    local ok, v = pcall(json.decode, raw or '')
    return ok and type(v) == 'table' and v or {}
end

MySQL.ready(function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `blaze_radio_stations` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `label` VARCHAR(64) NOT NULL,
            `model` VARCHAR(64) NOT NULL,
            `x` DOUBLE NOT NULL,
            `y` DOUBLE NOT NULL,
            `z` DOUBLE NOT NULL,
            `heading` DOUBLE NOT NULL DEFAULT 0,
            `channel` DOUBLE NOT NULL,
            `channels` LONGTEXT NULL,
            `jobs` LONGTEXT NULL,
            `speaker` TINYINT(1) NOT NULL DEFAULT 1,
            `antenna` DOUBLE NOT NULL DEFAULT 0,
            `created_by` VARCHAR(50) NULL,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]])
    local rows = MySQL.query.await('SELECT * FROM blaze_radio_stations ORDER BY id') or {}
    stations = {}
    for _, r in ipairs(rows) do
        local channels = {}
        for _, c in ipairs(decodeList(r.channels)) do
            local ch = Config.NormalizeChannel(c)
            if ch then channels[#channels + 1] = ch end
        end
        local jobs = decodeList(r.jobs)
        stations[#stations + 1] = {
            id = r.id, label = r.label, model = r.model, x = r.x, y = r.y, z = r.z, h = r.heading,
            channel = Config.NormalizeChannel(r.channel) or Config.MinChannel,
            channels = channels, jobs = #jobs > 0 and jobs or nil,
            speaker = r.speaker == 1 or r.speaker == true, antenna = tonumber(r.antenna) or 0,
        }
    end
    publish()
    print(('[blaze_radio] %d base station(s) loaded'):format(#stations))
end)

local function cleanText(s, max)
    if type(s) ~= 'string' then return nil end
    s = s:gsub('[%c<>]', ''):match('^%s*(.-)%s*$')
    if s == '' then return nil end
    return s:sub(1, max)
end

local function cleanJobs(v)
    if type(v) ~= 'table' then return nil end
    local out, seen = {}, {}
    for _, j in ipairs(v) do
        j = cleanText(j, 32)
        if j and not seen[j:lower()] then seen[j:lower()] = true; out[#out + 1] = j:lower() end
        if #out >= 30 then break end
    end
    return #out > 0 and out or nil
end

local function cleanChannels(v, home)
    local out, seen = {}, { [home] = true }
    for _, c in ipairs(type(v) == 'table' and v or {}) do
        local ch = Config.NormalizeChannel(c)
        if ch and not seen[ch] then seen[ch] = true; out[#out + 1] = ch end
        if #out >= 20 then break end
    end
    table.sort(out)
    return out
end

-- Shared by add and edit: returns a clean station table or nil, error
local function readForm(data)
    if type(data) ~= 'table' then return nil, 'Missing details.' end
    local label = cleanText(data.label, 64)
    if not label then return nil, 'Give it a name.' end
    local ch = Config.NormalizeChannel(data.channel)
    if not ch then return nil, 'Pick a valid home channel.' end
    local antenna = tonumber(data.antenna) or 0
    if antenna ~= 0 and (antenna < 50 or antenna > 3000) then return nil, 'Antenna range must be 0 (off) or 50 to 3000 m.' end
    return {
        label = label, channel = ch, channels = cleanChannels(data.channels, ch),
        jobs = cleanJobs(data.jobs), speaker = data.speaker == true, antenna = antenna,
    }
end

---------------------------------------------------------------------
-- Admin callbacks
---------------------------------------------------------------------
lib.callback.register('blaze_radio:stations:add', function(src, data)
    if not isAdmin(src) then return false, 'Not allowed.' end
    local s, err = readForm(data)
    if not s then return false, err end
    local model = cleanText(data.model, 64)
    local coords = data.coords
    if not model or type(coords) ~= 'vector3' then return false, 'Missing details.' end
    local player = exports.qbx_core:GetPlayer(src)
    local id = MySQL.insert.await(
        'INSERT INTO blaze_radio_stations (label, model, x, y, z, heading, channel, channels, jobs, speaker, antenna, created_by) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        { s.label, model, coords.x, coords.y, coords.z, tonumber(data.heading) or 0.0, s.channel, json.encode(s.channels),
            json.encode(s.jobs or {}), s.speaker and 1 or 0, s.antenna, player and player.PlayerData.citizenid or nil })
    if not id then return false, 'Database error.' end
    s.id, s.model, s.x, s.y, s.z, s.h = id, model, coords.x, coords.y, coords.z, tonumber(data.heading) or 0.0
    stations[#stations + 1] = s
    publish()
    Logs.log('channel', src, ('Placed base station "%s".'):format(s.label), {
        Station = id, Channel = Config.FormatChannel(s.channel), Model = model,
        Coords = ('%.1f, %.1f, %.1f'):format(coords.x, coords.y, coords.z),
    })
    return true, id
end)

lib.callback.register('blaze_radio:stations:edit', function(src, id, data)
    if not isAdmin(src) then return false, 'Not allowed.' end
    local s = byId(id)
    if not s then return false, 'Base station not found.' end
    local f, err = readForm(data)
    if not f then return false, err end
    MySQL.update.await('UPDATE blaze_radio_stations SET label = ?, channel = ?, channels = ?, jobs = ?, speaker = ?, antenna = ? WHERE id = ?',
        { f.label, f.channel, json.encode(f.channels), json.encode(f.jobs or {}), f.speaker and 1 or 0, f.antenna, s.id })
    for k, v in pairs(f) do s[k] = v end
    s.jobs = f.jobs
    -- a console user on a channel the station no longer has goes back to the home channel
    for user, u in pairs(using) do
        if u.id == s.id and u.ch and not stationHas(s, u.ch) then
            u.ch = s.channel
            TriggerClientEvent('blaze_radio:client:stationChannel', user, s.channel)
        end
    end
    publish()
    Logs.log('channel', src, ('Edited base station "%s".'):format(s.label), { Station = s.id, Channel = Config.FormatChannel(s.channel) })
    return true
end)

lib.callback.register('blaze_radio:stations:move', function(src, id, coords, heading)
    if not isAdmin(src) or type(coords) ~= 'vector3' then return false, 'Not allowed.' end
    local s = byId(id)
    if not s then return false, 'Base station not found.' end
    s.x, s.y, s.z, s.h = coords.x, coords.y, coords.z, tonumber(heading) or 0.0
    MySQL.update.await('UPDATE blaze_radio_stations SET x = ?, y = ?, z = ?, heading = ? WHERE id = ?', { s.x, s.y, s.z, s.h, s.id })
    publish()
    Logs.log('channel', src, ('Moved base station "%s".'):format(s.label), { Station = s.id })
    return true
end)

lib.callback.register('blaze_radio:stations:delete', function(src, id)
    if not isAdmin(src) then return false, 'Not allowed.' end
    local s, i = byId(id)
    if not s then return false, 'Base station not found.' end
    for user, u in pairs(using) do
        if u.id == s.id then
            using[user] = nil
            TriggerClientEvent('blaze_radio:client:stationGone', user)
        end
    end
    MySQL.query.await('DELETE FROM blaze_radio_stations WHERE id = ?', { s.id })
    table.remove(stations, i)
    publish()
    Logs.log('channel', src, ('Deleted base station "%s".'):format(s.label), { Station = s.id })
    return true
end)

---------------------------------------------------------------------
-- Using a console
---------------------------------------------------------------------
local function mayUse(src, s)
    if not s.jobs then return true end
    local player = exports.qbx_core:GetPlayer(src)
    return player ~= nil and Config.JobInList(player.PlayerData.job, s.jobs)
end

-- For server/main.lua: can this player use ch through the console they're at?
function StationAllows(src, ch)
    local u = using[src]
    if not u then return false end
    local s = byId(u.id)
    return s ~= nil and stationHas(s, ch) and mayUse(src, s) and near(src, s, 2.0)
end

lib.callback.register('blaze_radio:stations:use', function(src, id)
    local s = byId(id)
    if not s then return false, 'Base station not found.' end
    if not mayUse(src, s) then return false, 'This base station is not for your job.' end
    if not near(src, s, 1.5) then return false, 'Get closer to the desk.' end
    -- one person per console
    for other, u in pairs(using) do
        if other ~= src and u.id == s.id and GetPlayerName(other) then return false, 'Someone is already on this console.' end
    end
    local ch = liveChannel(s)
    using[src] = { id = s.id, ch = ch }
    publish()
    Logs.log('channel', src, ('Took the console at base station "%s".'):format(s.label), { Channel = Config.FormatChannel(ch) })
    return true, ch
end)

lib.callback.register('blaze_radio:stations:switch', function(src, ch)
    local u = using[src]
    local s = u and byId(u.id)
    ch = Config.NormalizeChannel(ch)
    if not s or not ch then return false, 'You are not at a console.' end
    if not stationHas(s, ch) then return false, 'This base station cannot use that channel.' end
    u.ch = ch
    publish()
    return true
end)

lib.callback.register('blaze_radio:stations:leave', function(src)
    if using[src] then
        using[src] = nil
        publish()
    end
    return true
end)

-- Who is on a channel (console screen)
lib.callback.register('blaze_radio:stations:members', function(src, ch)
    if not using[src] then return {} end
    ch = Config.NormalizeChannel(ch)
    local out = {}
    for id, m in pairs(ch and RadioChannelMembers(ch) or {}) do
        out[#out + 1] = { id = id, name = m.name, callsign = m.callsign }
    end
    table.sort(out, function(a, b) return (a.callsign or '') < (b.callsign or '') end)
    return out
end)

---------------------------------------------------------------------
-- Room speakers + walked-away check (1 s)
---------------------------------------------------------------------
local SP = ST.Speaker or {}

local function setSpeaker(src, want)
    local cur = speakerHold[src]
    if cur and want and cur.id == want.id and cur.ch == want.ch then return end
    if cur then Listen.remove(src, cur.ch, 'speaker:' .. cur.id) end
    speakerHold[src] = want
    if want then Listen.add(src, want.ch, 'speaker:' .. want.id) end
end

CreateThread(function()
    while true do
        Wait(1000)
        -- console users who walked off or left the server
        local changed = false
        for src, u in pairs(using) do
            local s = byId(u.id)
            if not GetPlayerName(src) or not s or not near(src, s, 3.0) then
                using[src] = nil
                changed = true
            end
        end
        if changed then publish() end

        if SP.Enabled then
            local speakers = {}
            for i = 1, #stations do
                local s = stations[i]
                if s.speaker then speakers[#speakers + 1] = { s = s, pos = coordsOf(s), ch = liveChannel(s) } end
            end
            for _, p in ipairs(GetPlayers()) do
                local src = tonumber(p)
                local want
                if #speakers > 0 then
                    local ped = GetPlayerPed(src)
                    if ped ~= 0 then
                        local pos = GetEntityCoords(ped)
                        local home = tonumber(Player(src).state.radioChannel) or 0
                        local best
                        for _, sp in ipairs(speakers) do
                            local d = #(pos - sp.pos)
                            if d <= (SP.Range or 8.0) and sp.ch ~= home and (not best or d < best) then
                                best, want = d, { id = sp.s.id, ch = sp.ch }
                            end
                        end
                    end
                end
                setSpeaker(src, want)
            end
        end
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    speakerHold[src] = nil -- server/listen.lua clears the voice lists
    if using[src] then
        using[src] = nil
        publish()
    end
end)
