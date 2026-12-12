-- Blaze Radio - admin-placed towers
-- Props for placed towers spawn locally near each player. /radiotowers (admins) places and manages them.

local T = Config.TowerPlacement

local function notify(description, type)
    lib.notify({ title = 'Radio towers', description = description, type = type or 'inform' })
end

---------------------------------------------------------------------
-- Prop streaming (local objects, only near the player)
---------------------------------------------------------------------
local spawned = {} -- [towerId] = { obj = entity, model = string }

local function despawn(id)
    local s = spawned[id]
    if s and DoesEntityExist(s.obj) then DeleteEntity(s.obj) end
    spawned[id] = nil
end

local function spawnTower(t)
    local hash = joaat(t.model)
    if not IsModelInCdimage(hash) then return end
    if not pcall(lib.requestModel, hash, 5000) then return end
    local obj = CreateObjectNoOffset(hash, t.x, t.y, t.z, false, false, false)
    SetEntityHeading(obj, t.h or 0.0)
    FreezeEntityPosition(obj, true)
    SetEntityLodDist(obj, math.floor(T.DrawDistance))
    SetModelAsNoLongerNeeded(hash)
    spawned[t.id] = { obj = obj, model = t.model }
end

local towerList -- cached copy of GlobalState.blazeRadioTowers, refreshed on change

local function streamTowers()
    if not towerList then towerList = GlobalState.blazeRadioTowers or {} end
    local list = towerList
    if #list == 0 and not next(spawned) then return end -- nothing placed: nothing to do
    local pos = GetEntityCoords(cache.ped)
    local keep = {}
    for i = 1, #list do
        local t = list[i]
        local inRange = #(pos - vec3(t.x, t.y, t.z)) <= T.DrawDistance
        local s = spawned[t.id]
        if inRange then
            keep[t.id] = true
            if s and (s.model ~= t.model or not DoesEntityExist(s.obj)) then despawn(t.id); s = nil end
            if not s then spawnTower(t) end
        end
    end
    for id in pairs(spawned) do
        if not keep[id] then despawn(id) end
    end
end

if T.Enabled then
    CreateThread(function()
        while true do
            streamTowers()
            Wait(1500)
        end
    end)
    AddStateBagChangeHandler('blazeRadioTowers', 'global', function(_, _, value)
        towerList = value or {}
        SetTimeout(0, streamTowers)
    end)
end

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for id in pairs(spawned) do despawn(id) end
end)

---------------------------------------------------------------------
-- Placement mode: a see-through copy follows your aim
---------------------------------------------------------------------
local function camRay(dist, ignore)
    local rot = GetGameplayCamRot(2)
    local from = GetGameplayCamCoord()
    local rx, rz = math.rad(rot.x), math.rad(rot.z)
    local dir = vec3(-math.sin(rz) * math.abs(math.cos(rx)), math.cos(rz) * math.abs(math.cos(rx)), math.sin(rx))
    local to = from + dir * dist
    local handle = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, 1 | 16, ignore, 4)
    local _, hit, coords = GetShapeTestResult(handle)
    return hit == 1, coords
end

local CTRL_PLACE, CTRL_CANCEL = 191, 194          -- Enter, Backspace
local CTRL_ROT_L, CTRL_ROT_R = 14, 15             -- mouse wheel
local CTRL_UP, CTRL_DOWN, CTRL_FINE = 10, 11, 21  -- Page Up, Page Down, Shift
local BLOCKED = { 24, 25, 37, 140, 141, 142, 257, 263, 199, 200, 14, 15, 10, 11, 16, 17, 99, 100, 115, 116, 261, 262 }

local function placeProp(model)
    local hash = joaat(model)
    if not pcall(lib.requestModel, hash, 10000) then
        notify('That model could not be loaded.', 'error')
        return nil
    end
    local obj = CreateObjectNoOffset(hash, 0.0, 0.0, 0.0, false, false, false)
    SetModelAsNoLongerNeeded(hash)
    SetEntityAlpha(obj, 170, false)
    SetEntityCollision(obj, false, false)
    FreezeEntityPosition(obj, true)
    SetEntityLodDist(obj, 1000)

    local heading = GetEntityHeading(cache.ped)
    local lift = 0.0
    local result
    lib.showTextUI(table.concat({
        '[Mouse wheel] Rotate (hold Shift: fine)',
        '[Page Up / Page Down] Raise / lower',
        '[Enter] Place  ·  [Backspace] Cancel',
    }, '  \n'), { position = 'left-center', icon = 'tower-broadcast' })

    while true do
        Wait(0)
        for i = 1, #BLOCKED do DisableControlAction(0, BLOCKED[i], true) end
        local fine = IsDisabledControlPressed(0, CTRL_FINE)
        if IsDisabledControlJustPressed(0, CTRL_ROT_L) then heading = (heading + (fine and 1 or 7.5)) % 360 end
        if IsDisabledControlJustPressed(0, CTRL_ROT_R) then heading = (heading - (fine and 1 or 7.5)) % 360 end
        if IsDisabledControlPressed(0, CTRL_UP) then lift = lift + (fine and 0.01 or 0.05) end
        if IsDisabledControlPressed(0, CTRL_DOWN) then lift = lift - (fine and 0.01 or 0.05) end

        local hit, coords = camRay(250.0, obj)
        if hit then
            SetEntityCoordsNoOffset(obj, coords.x, coords.y, coords.z + lift, false, false, false)
            SetEntityHeading(obj, heading)
            SetEntityVisible(obj, true, false)
        else
            SetEntityVisible(obj, false, false)
        end

        if IsDisabledControlJustPressed(0, CTRL_CANCEL) then break end
        if hit and IsDisabledControlJustPressed(0, CTRL_PLACE) then
            result = { coords = GetEntityCoords(obj), heading = heading }
            break
        end
    end

    lib.hideTextUI()
    DeleteEntity(obj)
    return result
end

---------------------------------------------------------------------
-- Admin menu
---------------------------------------------------------------------
local openMenu

local function startPlacement(model)
    local spot = placeProp(model)
    if not spot then return openMenu() end
    local input = lib.inputDialog('New radio tower', {
        { type = 'input', label = 'Name', placeholder = 'Del Perro Rooftop', required = true, max = 64 },
        { type = 'input', label = 'Short name on the radio screen', description = 'Up to 12 letters, e.g. DEL PERRO', max = 12 },
        { type = 'number', label = 'Range (meters)', default = T.DefaultRange, min = 100, max = 10000, required = true },
    })
    if not input then return openMenu() end
    local done, err = lib.callback.await('blaze_radio:towers:add', false, {
        label = input[1], short = input[2], range = input[3], model = model,
        coords = spot.coords, heading = spot.heading,
    })
    if done then
        notify(('Tower "%s" placed.'):format(input[1]), 'success')
        Radio.refreshSignal()
    else
        notify(err or 'The tower could not be saved.', 'error')
    end
    openMenu()
end

local function askModel()
    local input = lib.inputDialog('Any GTA model', {
        { type = 'input', label = 'Model name', placeholder = 'prop_radiomast01', required = true, max = 64 },
    })
    if not input then return openMenu() end
    local model = input[1]:match('^%s*(.-)%s*$')
    if not IsModelInCdimage(joaat(model)) then
        notify(('"%s" is not a GTA model.'):format(model), 'error')
        return askModel()
    end
    startPlacement(model)
end

local function propMenu()
    local options = {}
    for i = 1, #T.Props do
        local p = T.Props[i]
        if IsModelInCdimage(joaat(p.model)) then
            options[#options + 1] = {
                title = p.label,
                description = p.model,
                icon = 'tower-broadcast',
                onSelect = function() startPlacement(p.model) end,
            }
        end
    end
    options[#options + 1] = { title = 'Other GTA model...', description = 'Type any prop name', icon = 'keyboard', onSelect = askModel }
    lib.registerContext({ id = 'blaze_radio_tower_props', title = 'Pick a tower prop', menu = 'blaze_radio_towers', options = options })
    lib.showContext('blaze_radio_tower_props')
end

local function teleport(x, y, z)
    local ped = cache.ped
    DoScreenFadeOut(250)
    Wait(300)
    SetEntityCoords(ped, x, y, z + 1.5, false, false, false, false)
    Wait(300)
    DoScreenFadeIn(250)
end

local function towerMenu(t)
    lib.registerContext({
        id = 'blaze_radio_tower_one',
        title = t.label,
        menu = 'blaze_radio_tower_list',
        options = {
            { title = ('%s · %d m range'):format(t.short, math.floor(t.range)), description = t.model, icon = 'circle-info', readOnly = true },
            { title = 'Teleport here', icon = 'location-arrow', onSelect = function() teleport(t.x, t.y, t.z) end },
            {
                title = 'Delete tower', icon = 'trash', iconColor = '#e05a5a',
                onSelect = function()
                    local yes = lib.alertDialog({
                        header = 'Delete tower?',
                        content = ('"%s" will be removed for everyone.'):format(t.label),
                        centered = true, cancel = true,
                    })
                    if yes ~= 'confirm' then return lib.showContext('blaze_radio_tower_one') end
                    local done, err = lib.callback.await('blaze_radio:towers:delete', false, t.id)
                    notify(done and ('Tower "%s" deleted.'):format(t.label) or (err or 'Delete failed.'), done and 'success' or 'error')
                    openMenu()
                end,
            },
        },
    })
    lib.showContext('blaze_radio_tower_one')
end

local function listMenu()
    local pos = GetEntityCoords(cache.ped)
    local list = {}
    for _, t in ipairs(GlobalState.blazeRadioTowers or {}) do list[#list + 1] = t end
    table.sort(list, function(a, b) return #(pos - vec3(a.x, a.y, a.z)) < #(pos - vec3(b.x, b.y, b.z)) end)
    local options = {}
    for i = 1, #list do
        local t = list[i]
        options[#options + 1] = {
            title = t.label,
            description = ('%s · %d m away · range %d m'):format(t.short, math.floor(#(pos - vec3(t.x, t.y, t.z))), math.floor(t.range)),
            icon = 'tower-broadcast',
            onSelect = function() towerMenu(t) end,
        }
    end
    if #options == 0 then options[1] = { title = 'No placed towers yet', readOnly = true } end
    lib.registerContext({ id = 'blaze_radio_tower_list', title = 'Placed towers', menu = 'blaze_radio_towers', options = options })
    lib.showContext('blaze_radio_tower_list')
end

local function builtinMenu()
    local options = {}
    for i = 1, #Config.Towers do
        local t = Config.Towers[i]
        options[#options + 1] = {
            title = t.label,
            description = ('%s · range %d m · teleport'):format(t.short, math.floor(t.range)),
            icon = 'building',
            onSelect = function() teleport(t.coords.x, t.coords.y, t.coords.z) end,
        }
    end
    lib.registerContext({ id = 'blaze_radio_tower_builtin', title = 'Built-in towers (config.lua)', menu = 'blaze_radio_towers', options = options })
    lib.showContext('blaze_radio_tower_builtin')
end

function openMenu()
    local placed = #(GlobalState.blazeRadioTowers or {})
    lib.registerContext({
        id = 'blaze_radio_towers',
        title = 'Radio towers',
        options = {
            { title = 'Place new tower', description = 'Pick a GTA prop and put it on any building', icon = 'plus', onSelect = propMenu },
            { title = ('Placed towers (%d)'):format(placed), description = 'Teleport or delete', icon = 'list', onSelect = listMenu },
            { title = ('Built-in towers (%d)'):format(#Config.Towers), description = 'From config.lua', icon = 'building', onSelect = builtinMenu },
            { title = 'Check signal here', icon = 'signal', onSelect = function() ExecuteCommand('radiosignal') end },
        },
    })
    lib.showContext('blaze_radio_towers')
end

RegisterNetEvent('blaze_radio:client:towerMenu', function()
    if GetInvokingResource() then return end
    openMenu()
end)
