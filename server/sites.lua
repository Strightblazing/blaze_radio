-- Blaze Radio - server: mobile repeaters, jammers and admin-placed towers
-- Clients read the live lists from GlobalState:
--   blazeRadioRepeaters = { { id, x, y, short, range } }
--   blazeRadioJammers   = { { id, x, y, z, radius, fringe, active } }
--   blazeRadioTowers    = { { id, label, short, model, x, y, z, h, range } }

local R, J, T = Config.Repeaters, Config.Jammers, Config.TowerPlacement

local function notify(src, description, type)
    TriggerClientEvent('ox_lib:notify', src, { title = 'Radio', description = description, type = type or 'inform' })
end

local function playerOf(src)
    return exports.qbx_core:GetPlayer(src)
end

local function callsignOf(player)
    local cs = player and player.PlayerData.metadata and player.PlayerData.metadata.callsign
    if type(cs) ~= 'string' then return nil end
    cs = cs:match('^%s*(.-)%s*$')
    if cs == '' or cs:upper() == 'NO CALLSIGN' then return nil end
    return cs
end

local function near(src, coords, maxDist)
    local ped = GetPlayerPed(src)
    if ped == 0 then return false end
    return #(GetEntityCoords(ped) - coords) <= maxDist
end

local modelSet = {}
for i = 1, #R.Models do modelSet[joaat(R.Models[i])] = true end

---------------------------------------------------------------------
-- Mobile repeaters
---------------------------------------------------------------------
local repeaters = {} -- [netId] = { veh, owner, coords, short }

local function publishRepeaters()
    local list = {}
    for netId, r in pairs(repeaters) do
        list[#list + 1] = { id = netId, x = r.coords.x, y = r.coords.y, short = r.short, range = R.Range }
    end
    GlobalState.blazeRadioRepeaters = list
end

local function dropRepeater(netId, reason)
    local r = repeaters[netId]
    if not r then return end
    repeaters[netId] = nil
    if DoesEntityExist(r.veh) then Entity(r.veh).state:set('blazeRepeater', nil, true) end
    publishRepeaters()
    if reason and GetPlayerPed(r.owner) ~= 0 then notify(r.owner, reason, 'warning') end
    Logs.log('repeater', r.owner, reason or 'Mobile repeater taken down.', { Repeater = r.short })
end

lib.callback.register('blaze_radio:repeater:deploy', function(src, netId)
    if not R.Enabled then return false, 'Mobile repeaters are turned off.' end
    local player = playerOf(src)
    if not player or not Config.JobInList(player.PlayerData.job, R.Jobs) then
        return false, 'Only on-duty units can deploy a repeater.'
    end
    local veh = NetworkGetEntityFromNetworkId(netId or 0)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return false, 'Vehicle not found.' end
    if not modelSet[GetEntityModel(veh)] then return false, 'This vehicle has no repeater.' end
    if repeaters[netId] then return false, 'The repeater is already up.' end
    local vcoords = GetEntityCoords(veh)
    if not near(src, vcoords, 8.0) then return false, 'You are too far from the vehicle.' end
    if #GetEntityVelocity(veh) > 1.0 then return false, 'Park the vehicle first.' end
    if not GetIsVehicleEngineRunning(veh) then return false, 'Start the engine first.' end

    local count = 0
    for _, r in pairs(repeaters) do if r.owner == src then count = count + 1 end end
    if count >= R.MaxPerPlayer then return false, 'You already have a repeater up.' end

    local cs = callsignOf(player)
    repeaters[netId] = { veh = veh, owner = src, coords = vcoords, short = cs and ('RPT · ' .. cs) or 'MOBILE RPT' }
    Entity(veh).state:set('blazeRepeater', true, true)
    publishRepeaters()
    Logs.log('repeater', src, 'Mobile repeater deployed.', { Repeater = repeaters[netId].short, Coords = ('%.1f, %.1f, %.1f'):format(vcoords.x, vcoords.y, vcoords.z) })
    return true
end)

lib.callback.register('blaze_radio:repeater:stop', function(src, netId)
    local r = repeaters[netId]
    if not r then return false, 'No repeater on this vehicle.' end
    local player = playerOf(src)
    if r.owner ~= src and not (player and Config.JobInList(player.PlayerData.job, R.Jobs)) then
        return false, 'You can\'t shut this repeater down.'
    end
    if not near(src, GetEntityCoords(r.veh), 8.0) then return false, 'You are too far from the vehicle.' end
    dropRepeater(netId)
    return true
end)

---------------------------------------------------------------------
-- Jammers
---------------------------------------------------------------------
local jammers = {} -- [id] = { obj, owner, citizenid, coords, expires, active }
local nextJammer = 0

local function publishJammers()
    local list = {}
    for id, j in pairs(jammers) do
        list[#list + 1] = { id = id, x = j.coords.x, y = j.coords.y, z = j.coords.z, radius = J.Radius, fringe = J.Fringe, active = j.active }
    end
    GlobalState.blazeRadioJammers = list
end

local function removeJammer(id)
    local j = jammers[id]
    if not j then return end
    jammers[id] = nil
    if DoesEntityExist(j.obj) then DeleteEntity(j.obj) end
    publishJammers()
end

lib.callback.register('blaze_radio:jammer:place', function(src, coords, heading)
    if not J.Enabled then return false, 'Jammers are turned off.' end
    if type(coords) ~= 'vector3' or type(heading) ~= 'number' then return false end
    if not near(src, coords, 5.0) then return false, 'Too far away.' end
    local player = playerOf(src)
    if not player then return false end
    local cid = player.PlayerData.citizenid

    local count = 0
    for _, j in pairs(jammers) do if j.citizenid == cid then count = count + 1 end end
    if count >= J.MaxPerPlayer then return false, 'You already have a jammer out.' end

    if not exports.ox_inventory:RemoveItem(src, J.Item, 1) then return false, 'You don\'t have a jammer.' end

    local obj = CreateObjectNoOffset(joaat(J.Model), coords.x, coords.y, coords.z, true, true, false)
    local tries = 0
    while not DoesEntityExist(obj) and tries < 50 do Wait(20); tries = tries + 1 end
    if not DoesEntityExist(obj) then
        exports.ox_inventory:AddItem(src, J.Item, 1)
        return false, 'The jammer could not be placed.'
    end
    SetEntityHeading(obj, heading)
    FreezeEntityPosition(obj, true)

    nextJammer = nextJammer + 1
    local id = nextJammer
    jammers[id] = { obj = obj, owner = src, citizenid = cid, coords = coords, expires = os.time() + J.Battery, active = true }
    Entity(obj).state:set('blazeJammer', { id = id, owner = cid }, true)
    publishJammers()
    Logs.log('jammer', src, 'Placed a radio jammer.', { Jammer = id, Coords = ('%.1f, %.1f, %.1f'):format(coords.x, coords.y, coords.z) })
    return true
end)

lib.callback.register('blaze_radio:jammer:pickup', function(src, id)
    local j = jammers[id]
    if not j then return false end
    local player = playerOf(src)
    if not player or player.PlayerData.citizenid ~= j.citizenid then return false, 'This isn\'t your jammer.' end
    if not near(src, j.coords, 4.0) then return false, 'Too far away.' end
    if not exports.ox_inventory:CanCarryItem(src, J.Item, 1) then return false, 'You can\'t carry it.' end
    removeJammer(id)
    exports.ox_inventory:AddItem(src, J.Item, 1)
    Logs.log('jammer', src, 'Picked up their radio jammer.', { Jammer = id })
    return true
end)

lib.callback.register('blaze_radio:jammer:disable', function(src, id)
    local j = jammers[id]
    if not j then return false end
    local player = playerOf(src)
    if not player or not Config.JobInList(player.PlayerData.job, J.DisableJobs) then return false, 'You can\'t do that.' end
    if not near(src, j.coords, 4.0) then return false, 'Too far away.' end
    local owner = j.owner
    removeJammer(id)
    if owner ~= src and GetPlayerPed(owner) ~= 0 then notify(owner, 'Your jammer was found and disabled.', 'error') end
    Logs.log('jammer', src, 'Disabled a radio jammer.', { Jammer = id, Owner = j.citizenid })
    return true
end)

---------------------------------------------------------------------
-- Admin-placed towers (saved)
---------------------------------------------------------------------
local towers = {} -- array, same shape as GlobalState.blazeRadioTowers

local function publishTowers()
    GlobalState.blazeRadioTowers = towers
end

local function isAdmin(src)
    return IsPlayerAceAllowed(src, 'command.radiotowers')
end

MySQL.ready(function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `blaze_radio_towers` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `label` VARCHAR(64) NOT NULL,
            `short` VARCHAR(16) NOT NULL,
            `model` VARCHAR(64) NOT NULL,
            `x` DOUBLE NOT NULL,
            `y` DOUBLE NOT NULL,
            `z` DOUBLE NOT NULL,
            `heading` DOUBLE NOT NULL DEFAULT 0,
            `range` DOUBLE NOT NULL,
            `created_by` VARCHAR(50) NULL,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]])
    local rows = MySQL.query.await('SELECT id, label, short, model, x, y, z, heading, `range` FROM blaze_radio_towers ORDER BY id') or {}
    towers = {}
    for i = 1, #rows do
        local r = rows[i]
        towers[#towers + 1] = { id = r.id, label = r.label, short = r.short, model = r.model, x = r.x, y = r.y, z = r.z, h = r.heading, range = r.range }
    end
    publishTowers()
end)

local function cleanText(s, max)
    if type(s) ~= 'string' then return nil end
    s = s:gsub('[%c<>]', ''):match('^%s*(.-)%s*$')
    if s == '' then return nil end
    return s:sub(1, max)
end

lib.callback.register('blaze_radio:towers:add', function(src, data)
    if not T.Enabled or not isAdmin(src) or type(data) ~= 'table' then return false, 'Not allowed.' end
    local label = cleanText(data.label, 64)
    local model = cleanText(data.model, 64)
    local range = tonumber(data.range)
    local coords = data.coords
    if not label or not model or not range or type(coords) ~= 'vector3' then return false, 'Missing details.' end
    if range < 100 or range > 10000 then return false, 'Range must be 100 to 10000 m.' end
    local short = (cleanText(data.short, 12) or label:sub(1, 12)):upper()
    local heading = tonumber(data.heading) or 0.0
    local player = playerOf(src)
    local id = MySQL.insert.await(
        'INSERT INTO blaze_radio_towers (label, short, model, x, y, z, heading, `range`, created_by) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
        { label, short, model, coords.x, coords.y, coords.z, heading, range, player and player.PlayerData.citizenid or nil })
    if not id then return false, 'Database error.' end
    towers[#towers + 1] = { id = id, label = label, short = short, model = model, x = coords.x, y = coords.y, z = coords.z, h = heading, range = range }
    publishTowers()
    Logs.log('tower', src, ('Placed tower "%s".'):format(label), { Tower = id, Model = model, Range = ('%d m'):format(range), Coords = ('%.1f, %.1f, %.1f'):format(coords.x, coords.y, coords.z) })
    return true
end)

lib.callback.register('blaze_radio:towers:delete', function(src, id)
    if not isAdmin(src) then return false, 'Not allowed.' end
    id = tonumber(id)
    for i = 1, #towers do
        if towers[i].id == id then
            MySQL.query.await('DELETE FROM blaze_radio_towers WHERE id = ?', { id })
            Logs.log('tower', src, ('Deleted tower "%s".'):format(towers[i].label), { Tower = id })
            table.remove(towers, i)
            publishTowers()
            return true
        end
    end
    return false, 'Tower not found.'
end)

lib.addCommand('radiotowers', {
    help = 'Place and manage radio towers',
    restricted = T.Admin,
}, function(src)
    if not T.Enabled then return notify(src, 'Tower placement is turned off.', 'error') end
    TriggerClientEvent('blaze_radio:client:towerMenu', src)
end)

---------------------------------------------------------------------
-- Watchdog: repeaters that moved / lost their engine / vanished, owners who left the job, dead jammer batteries
---------------------------------------------------------------------
CreateThread(function()
    while true do
        Wait(2000)
        for netId, r in pairs(repeaters) do
            if not DoesEntityExist(r.veh) then
                dropRepeater(netId, 'Mobile repeater lost: the vehicle is gone.')
            elseif #(GetEntityCoords(r.veh) - r.coords) > R.MoveLimit then
                dropRepeater(netId, 'Mobile repeater went down: the vehicle moved.')
            elseif not GetIsVehicleEngineRunning(r.veh) then
                dropRepeater(netId, 'Mobile repeater went down: the engine is off.')
            else
                local p = playerOf(r.owner)
                if not p or not Config.JobInList(p.PlayerData.job, R.Jobs) then
                    dropRepeater(netId, 'Mobile repeater shut down: you went off duty.')
                end
            end
        end

        local now, changed = os.time(), false
        for id, j in pairs(jammers) do
            if not DoesEntityExist(j.obj) then
                jammers[id] = nil
                changed = true
            elseif not j.active and now >= j.expires + 900 then
                removeJammer(id) -- dead jammers clean up after 15 minutes
            elseif j.active and now >= j.expires then
                j.active = false
                changed = true
                if GetPlayerPed(j.owner) ~= 0 then notify(j.owner, 'Your jammer\'s battery died.', 'warning') end
                Logs.log('jammer', nil, 'A radio jammer\'s battery died.', { Jammer = id, Owner = j.citizenid })
            end
        end
        if changed then publishJammers() end
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    for netId, r in pairs(repeaters) do
        if r.owner == src then dropRepeater(netId) end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, j in pairs(jammers) do
        if DoesEntityExist(j.obj) then DeleteEntity(j.obj) end
    end
    for _, r in pairs(repeaters) do
        if DoesEntityExist(r.veh) then Entity(r.veh).state:set('blazeRepeater', nil, true) end
    end
    GlobalState.blazeRadioRepeaters = {}
    GlobalState.blazeRadioJammers = {}
end)

publishRepeaters()
publishJammers()
