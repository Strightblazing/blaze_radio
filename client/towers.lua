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
local towerTarget -- adds ox_target options to a spawned tower prop (set further down)

local function despawn(id)
    local s = spawned[id]
    if s and DoesEntityExist(s.obj) then
        pcall(function() exports.ox_target:removeLocalEntity(s.obj) end)
        DeleteEntity(s.obj)
    end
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
    if towerTarget then towerTarget(obj, t) end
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
Radio.placeProp = placeProp -- also used for base stations (client/stations.lua)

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

local SB = Config.Sabotage or {}

---------------------------------------------------------------------
-- Tower info (menus and ox_target)
---------------------------------------------------------------------
local function fmtDist(m)
    return m >= 1000 and ('%.1f km'):format(m / 1000) or ('%d m'):format(math.floor(m))
end

local function fmtTime(s)
    return ('%d:%02d'):format(math.floor(s / 60), s % 60)
end

-- a placed tower from GlobalState in the shape the menus use
local function placedTower(p)
    return { label = p.label, short = p.short, coords = vec3(p.x, p.y, p.z), range = p.range, key = 'pl:' .. p.id, id = p.id, model = p.model, x = p.x, y = p.y, z = p.z }
end

local function infoOptions(t)
    local opts = {}
    local downFor = Radio.towerDownFor(t.key)
    local strength, bars, dist = Radio.towerStrength(t)
    if t.off then
        opts[#opts + 1] = { title = 'Status: turned off', description = 'An admin turned this tower off', icon = 'power-off', iconColor = '#8a93a0', readOnly = true }
    elseif downFor then
        opts[#opts + 1] = { title = ('Status: OFFLINE · back in %s'):format(fmtTime(downFor)), description = 'Sabotaged. Radios here need another tower, a repeater or talkaround.', icon = 'triangle-exclamation', iconColor = '#e05a5a', readOnly = true }
    else
        opts[#opts + 1] = { title = 'Status: online', icon = 'circle-check', iconColor = '#3ee07f', readOnly = true }
    end
    local live = not t.off and not downFor
    opts[#opts + 1] = {
        title = live and (strength > 0 and ('Signal from it here: %d%% · %d/4 bars'):format(math.floor(strength * 100 + 0.5), bars) or 'Signal from it here: out of range')
            or 'Signal from it here: none (tower is down)',
        description = ('%s away · range %s%s'):format(fmtDist(dist), fmtDist(t.range), t.edited and (' (config.lua %s)'):format(fmtDist(t.configRange)) or ''),
        icon = 'signal', readOnly = true,
    }
    local linked = Radio.linkedTowerKey()
    opts[#opts + 1] = {
        title = linked == t.key and 'Your radio is linked to this tower' or (linked and 'Your radio is linked to another tower' or 'Your radio isn\'t linked to a tower'),
        icon = 'link', readOnly = true,
    }
    local units = lib.callback.await('blaze_radio:towers:linked', false, t.key) or 0
    opts[#opts + 1] = { title = ('Radios linked right now: %d'):format(units), icon = 'users', readOnly = true }
    return opts
end

local function showInfo(t)
    lib.registerContext({ id = 'blaze_radio_tower_info', title = t.label, options = infoOptions(t) })
    lib.showContext('blaze_radio_tower_info')
end

local function bringBack(t, back)
    local done, err = lib.callback.await('blaze_radio:sabotage:repair', false, t.key)
    notify(done and ('"%s" is back online.'):format(t.label) or (err or 'Could not bring it back.'), done and 'success' or 'error')
    if back then back() end
end

---------------------------------------------------------------------
-- Admin menu
---------------------------------------------------------------------
local listMenu, builtinMenu

local function towerMenu(p)
    local t = placedTower(p)
    local options = infoOptions(t)
    options[#options + 1] = { title = 'Teleport here', icon = 'location-arrow', onSelect = function() teleport(t.x, t.y, t.z) end }
    options[#options + 1] = {
        title = 'Edit name and range', icon = 'pen',
        onSelect = function()
            local input = lib.inputDialog('Edit tower', {
                { type = 'input', label = 'Name', default = t.label, required = true, max = 64 },
                { type = 'input', label = 'Short name on the radio screen', default = t.short, max = 12 },
                { type = 'number', label = 'Range (meters)', default = math.floor(t.range), min = 100, max = 10000, required = true },
            })
            if not input then return towerMenu(p) end
            local done, err = lib.callback.await('blaze_radio:towers:edit', false, t.id, { label = input[1], short = input[2], range = input[3] })
            notify(done and 'Tower saved.' or (err or 'Save failed.'), done and 'success' or 'error')
            listMenu()
        end,
    }
    if Radio.towerDownFor(t.key) then
        options[#options + 1] = { title = 'Bring back online now', icon = 'screwdriver-wrench', onSelect = function() bringBack(t, listMenu) end }
    end
    options[#options + 1] = {
        title = 'Delete tower', icon = 'trash', iconColor = '#e05a5a',
        onSelect = function()
            local yes = lib.alertDialog({
                header = 'Delete tower?',
                content = ('"%s" will be removed for everyone.'):format(t.label),
                centered = true, cancel = true,
            })
            if yes ~= 'confirm' then return towerMenu(p) end
            local done, err = lib.callback.await('blaze_radio:towers:delete', false, t.id)
            notify(done and ('Tower "%s" deleted.'):format(t.label) or (err or 'Delete failed.'), done and 'success' or 'error')
            openMenu()
        end,
    }
    lib.registerContext({ id = 'blaze_radio_tower_one', title = t.label, menu = 'blaze_radio_tower_list', options = options })
    lib.showContext('blaze_radio_tower_one')
end

function listMenu()
    local pos = GetEntityCoords(cache.ped)
    local list = {}
    for _, t in ipairs(GlobalState.blazeRadioTowers or {}) do list[#list + 1] = t end
    table.sort(list, function(a, b) return #(pos - vec3(a.x, a.y, a.z)) < #(pos - vec3(b.x, b.y, b.z)) end)
    local options = {}
    for i = 1, #list do
        local t = list[i]
        local downFor = Radio.towerDownFor('pl:' .. t.id)
        options[#options + 1] = {
            title = t.label .. (downFor and ' · OFFLINE' or ''),
            description = ('%s · %s away · range %s'):format(t.short, fmtDist(#(pos - vec3(t.x, t.y, t.z))), fmtDist(t.range)),
            icon = 'tower-broadcast', iconColor = downFor and '#e05a5a' or nil,
            onSelect = function() towerMenu(t) end,
        }
    end
    if #options == 0 then options[1] = { title = 'No placed towers yet', readOnly = true } end
    lib.registerContext({ id = 'blaze_radio_tower_list', title = 'Placed towers', menu = 'blaze_radio_towers', options = options })
    lib.showContext('blaze_radio_tower_list')
end

local function builtinSet(t, data)
    local done, err = lib.callback.await('blaze_radio:towers:builtinSet', false, t.label, data)
    notify(done and ('"%s" saved.'):format(t.label) or (err or 'Save failed.'), done and 'success' or 'error')
end

local function builtinTowerMenu(c)
    local t = Radio.builtinTower(c)
    local options = infoOptions(t)
    options[#options + 1] = { title = 'Teleport to the tower', icon = 'location-arrow', onSelect = function() teleport(t.coords.x, t.coords.y, t.coords.z) end }
    options[#options + 1] = {
        title = 'Change range', description = ('Now %s · config.lua %s'):format(fmtDist(t.range), fmtDist(t.configRange)), icon = 'ruler',
        onSelect = function()
            local input = lib.inputDialog(t.label, {
                { type = 'number', label = 'Range (meters)', description = ('config.lua: %d m'):format(math.floor(t.configRange)), default = math.floor(t.range), min = 100, max = 10000, required = true },
            })
            if input then builtinSet(t, { range = input[1] }) end
            builtinTowerMenu(c)
        end,
    }
    options[#options + 1] = {
        title = t.off and 'Turn on' or 'Turn off', description = t.off and 'Radios can link to it again' or 'Radios stop linking to it until you turn it back on',
        icon = 'power-off', iconColor = t.off and '#3ee07f' or '#e0a85a',
        onSelect = function() builtinSet(t, { off = not t.off }) builtinTowerMenu(c) end,
    }
    options[#options + 1] = {
        title = 'Set access spot here',
        description = t.hasAccess and ('Where people target it (sabotage, repair). Set: %s away'):format(fmtDist(#(GetEntityCoords(cache.ped) - t.access)))
            or 'Where people target it (sabotage, repair). Not set: using the tower position, which may be out of reach',
        icon = 'crosshairs',
        onSelect = function() builtinSet(t, { access = true }) builtinTowerMenu(c) end,
    }
    if t.hasAccess then
        options[#options + 1] = { title = 'Teleport to the access spot', icon = 'person-walking', onSelect = function() teleport(t.access.x, t.access.y, t.access.z - 1.0) end }
    end
    if Radio.towerDownFor(t.key) then
        options[#options + 1] = { title = 'Bring back online now', icon = 'screwdriver-wrench', onSelect = function() bringBack(t, builtinMenu) end }
    end
    if t.edited or t.off or t.hasAccess then
        options[#options + 1] = {
            title = 'Reset to config.lua', description = 'Range, on/off and access spot', icon = 'rotate-left',
            onSelect = function() builtinSet(t, { reset = true }) builtinTowerMenu(c) end,
        }
    end
    lib.registerContext({ id = 'blaze_radio_tower_builtin_one', title = t.label, menu = 'blaze_radio_tower_builtin', options = options })
    lib.showContext('blaze_radio_tower_builtin_one')
end

function builtinMenu()
    local pos = GetEntityCoords(cache.ped)
    local options = {}
    for i = 1, #Config.Towers do
        local c = Config.Towers[i]
        local t = Radio.builtinTower(c)
        local downFor = Radio.towerDownFor(t.key)
        local state = t.off and ' · OFF' or (downFor and ' · OFFLINE' or '')
        options[#options + 1] = {
            title = t.label .. state,
            description = ('%s · range %s%s · %s away'):format(t.short, fmtDist(t.range), t.edited and ' (changed)' or '', fmtDist(#(pos.xy - t.coords.xy))),
            icon = 'building', iconColor = (t.off or downFor) and '#e05a5a' or nil,
            onSelect = function() builtinTowerMenu(c) end,
        }
    end
    lib.registerContext({ id = 'blaze_radio_tower_builtin', title = 'Built-in towers', menu = 'blaze_radio_towers', options = options })
    lib.showContext('blaze_radio_tower_builtin')
end

local function signalMenu()
    local S, C = Config.Signal, Radio.signalConfig()
    local pct = function(v) return math.floor(v * 100 + 0.5) end
    local changed = pct(S.Bars[1]) ~= pct(C.Bars[1]) or pct(S.Bars[2]) ~= pct(C.Bars[2]) or pct(S.Bars[3]) ~= pct(C.Bars[3])
        or pct(S.InteriorPenalty) ~= pct(C.InteriorPenalty) or pct(S.VehicleBoost) ~= pct(C.VehicleBoost) or pct(S.EmergencyBoost) ~= pct(C.EmergencyBoost)
    local options = {
        { title = ('Bars: 4 at %d%% · 3 at %d%% · 2 at %d%% · 1 above 0'):format(pct(S.Bars[1]), pct(S.Bars[2]), pct(S.Bars[3])), description = 'Signal % = how far inside a tower\'s range you are (100% at the tower, 0% at the edge)', icon = 'signal', readOnly = true },
        { title = ('Inside buildings: -%d%%'):format(pct(S.InteriorPenalty)), icon = 'building', readOnly = true },
        { title = ('In a vehicle: range x%.2f · emergency vehicle: x%.2f'):format(S.VehicleBoost, S.EmergencyBoost), icon = 'car', readOnly = true },
        {
            title = 'Change signal strength', icon = 'sliders',
            onSelect = function()
                local input = lib.inputDialog('Signal strength', {
                    { type = 'number', label = '4 bars at (%)', default = pct(S.Bars[1]), min = 2, max = 100, required = true },
                    { type = 'number', label = '3 bars at (%)', default = pct(S.Bars[2]), min = 2, max = 100, required = true },
                    { type = 'number', label = '2 bars at (%)', default = pct(S.Bars[3]), min = 1, max = 100, required = true },
                    { type = 'number', label = 'Inside buildings: minus (%)', default = pct(S.InteriorPenalty), min = 0, max = 100, required = true },
                    { type = 'number', label = 'Vehicle range boost (%)', description = '115 = 15% further', default = pct(S.VehicleBoost), min = 50, max = 300, required = true },
                    { type = 'number', label = 'Emergency vehicle range boost (%)', default = pct(S.EmergencyBoost), min = 50, max = 300, required = true },
                })
                if not input then return signalMenu() end
                local done, err = lib.callback.await('blaze_radio:towers:signalSet', false, {
                    Bars = { input[1] / 100, input[2] / 100, input[3] / 100 },
                    InteriorPenalty = input[4] / 100, VehicleBoost = input[5] / 100, EmergencyBoost = input[6] / 100,
                })
                notify(done and 'Signal strength saved.' or (err or 'Save failed.'), done and 'success' or 'error')
                Wait(300)
                signalMenu()
            end,
        },
    }
    if changed then
        options[#options + 1] = {
            title = 'Reset to config.lua', icon = 'rotate-left',
            onSelect = function()
                lib.callback.await('blaze_radio:towers:signalSet', false, { reset = true })
                notify('Signal strength reset to config.lua.', 'success')
                Wait(300)
                signalMenu()
            end,
        }
    end
    lib.registerContext({ id = 'blaze_radio_tower_signal', title = 'Signal strength' .. (changed and ' (changed in game)' or ''), menu = 'blaze_radio_towers', options = options })
    lib.showContext('blaze_radio_tower_signal')
end

function openMenu()
    local placed = #(GlobalState.blazeRadioTowers or {})
    lib.registerContext({
        id = 'blaze_radio_towers',
        title = 'Radio towers',
        options = {
            { title = 'Place new tower', description = 'Pick a GTA prop and put it on any building', icon = 'plus', onSelect = propMenu },
            { title = ('Placed towers (%d)'):format(placed), description = 'Info, edit, teleport, delete', icon = 'list', onSelect = listMenu },
            { title = ('Built-in towers (%d)'):format(#Config.Towers), description = 'Info, range, on/off, access spot', icon = 'building', onSelect = builtinMenu },
            { title = 'Signal strength', description = 'Bars, buildings and vehicle boosts', icon = 'sliders', onSelect = signalMenu },
            { title = 'Signal finder', description = 'Beeps, meter and coverage circles', icon = 'signal', onSelect = function() ExecuteCommand('radiosignal') end },
        },
    })
    lib.showContext('blaze_radio_towers')
end

---------------------------------------------------------------------
-- ox_target on towers: info for everyone, sabotage (civilians with the item),
-- repair (repair jobs / admins), manage (admins)
---------------------------------------------------------------------
local isAdmin = false
local function refreshAdmin()
    CreateThread(function() isAdmin = lib.callback.await('blaze_radio:towers:isAdmin', false) == true end)
end

local function myJob()
    local pd = exports.qbx_core:GetPlayerData() or {}
    return pd.job or {}
end

local function jobIn(job, list, needDuty)
    if not list then return false end
    if needDuty and Config.RequireOnDuty and not job.onduty then return false end
    for i = 1, #list do
        if job.name == list[i] or (job.type and job.type == list[i]) then return true end
    end
    return false
end

local function hasItem(name)
    return (exports.ox_inventory:Search('count', name) or 0) > 0
end

local WORK = { dict = 'mini@repair', clip = 'fixing_a_ped' }

-- Panel bypass mini-game: the screen plays it, the server checks every answer. Returns true when solved.
local bypass -- { p = promise } while the panel is open
function Radio.panelBypass(t)
    local ok, info = lib.callback.await('blaze_radio:sabotage:start', false, t.key)
    if not ok then notify(info or 'You can\'t do that.', 'error') return false end
    if Radio.state.open then Radio.close() end
    bypass = { p = promise.new() }
    NUI.send('bypass', { on = true, length = info.length, tries = info.tries, time = info.time, label = info.label })
    NUI.focus(true)
    local result = Citizen.Await(bypass.p)
    bypass = nil
    NUI.send('bypass', { on = false })
    NUI.focus(false)
    if result == 'solved' then return true end
    if result == 'abort' then
        lib.callback.await('blaze_radio:sabotage:fail', false, 'abort')
        notify(('You backed off. Lay low for %d min.'):format(math.ceil(((SB.Puzzle or {}).FailCooldown or 300) / 60)), 'inform')
    elseif result == 'timeout' then
        lib.callback.await('blaze_radio:sabotage:fail', false, 'timeout')
        notify('Too slow. The tamper alarm went off.', 'error')
    else
        notify('Locked out. The tamper alarm went off.', 'error')
    end
    return false
end
Radio.bypassGuess = function(guess) return lib.callback.await('blaze_radio:sabotage:guess', false, guess) end
Radio.bypassRoute = function(rots) return lib.callback.await('blaze_radio:sabotage:route', false, rots) end
Radio.bypassEnd = function(result) if bypass then bypass.p:resolve(result) end end

local function sabotage(t)
    local ok, err = lib.callback.await('blaze_radio:sabotage:can', false, t.key)
    if not ok then return notify(err or 'You can\'t do that.', 'error') end
    local ped = cache.ped
    if lib.requestAnimDict(WORK.dict, 1000) then
        TaskPlayAnim(ped, WORK.dict, WORK.clip, 3.0, 3.0, -1, 1, 0.0, false, false, false)
    end
    local passed
    if (SB.Puzzle or {}).Enabled ~= false then
        passed = Radio.panelBypass(t)
    else
        passed = lib.skillCheck(SB.SkillCheck or { 'easy', 'medium', 'hard' }, SB.SkillKeys)
        if not passed then notify('You slipped. The panel is still locked.', 'error') end
    end
    if not passed then
        StopAnimTask(ped, WORK.dict, WORK.clip, -2.0)
        return
    end
    local finished = lib.progressBar({
        duration = SB.Time or 12000, label = 'Cutting the feed lines...', useWhileDead = false, canCancel = true,
        disable = { move = true, car = true, combat = true }, anim = { dict = WORK.dict, clip = WORK.clip },
    })
    StopAnimTask(ped, WORK.dict, WORK.clip, -2.0)
    if not finished then return notify('Stopped.', 'inform') end
    local done, result = lib.callback.await('blaze_radio:sabotage:done', false, t.key)
    if done then
        notify(('"%s" is down for about %d minutes.'):format(t.label, math.floor((tonumber(result) or 600) / 60)), 'success')
    else
        notify(result or 'It didn\'t work.', 'error')
    end
end

local function repair(t)
    local finished = lib.progressBar({
        duration = SB.RepairTime or 15000, label = 'Repairing the tower...', canCancel = true,
        disable = { move = true, car = true, combat = true }, anim = { dict = WORK.dict, clip = WORK.clip },
    })
    if finished then bringBack(t) end
end

-- options for one tower; getTower() returns the tower in its current state
local function targetOptions(name, getTower, manage)
    local opts = {
        {
            name = name .. ':info', label = 'Tower info', icon = 'fa-solid fa-tower-broadcast', distance = SB.TargetDistance or 2.5,
            onSelect = function() showInfo(getTower()) end,
        },
    }
    if SB.Enabled then
        opts[#opts + 1] = {
            name = name .. ':sabotage', label = 'Sabotage tower', icon = 'fa-solid fa-scissors', distance = SB.TargetDistance or 2.5,
            canInteract = function()
                local t = getTower()
                return not t.off and not Radio.towerDownFor(t.key) and not jobIn(myJob(), SB.BlockedJobs) and hasItem(SB.Item)
            end,
            onSelect = function() sabotage(getTower()) end,
        }
        opts[#opts + 1] = {
            name = name .. ':repair', label = 'Repair tower', icon = 'fa-solid fa-screwdriver-wrench', distance = SB.TargetDistance or 2.5,
            canInteract = function()
                return Radio.towerDownFor(getTower().key) ~= nil and (isAdmin or jobIn(myJob(), SB.RepairJobs, true))
            end,
            onSelect = function() repair(getTower()) end,
        }
    end
    opts[#opts + 1] = {
        name = name .. ':manage', label = 'Manage tower', icon = 'fa-solid fa-gear', distance = SB.TargetDistance or 2.5,
        canInteract = function() return isAdmin end,
        onSelect = manage,
    }
    return opts
end

-- placed tower props
function towerTarget(obj, p)
    local function get()
        for _, t in ipairs(GlobalState.blazeRadioTowers or {}) do
            if t.id == p.id then return placedTower(t) end
        end
        return placedTower(p)
    end
    exports.ox_target:addLocalEntity(obj, targetOptions('blaze_radio_tower_' .. p.id, get, function()
        for _, t in ipairs(GlobalState.blazeRadioTowers or {}) do if t.id == p.id then return towerMenu(t) end end
    end))
end

-- built-in towers: a small zone at each access spot (recreated when an admin moves it)
local zones = {}
local function buildZones()
    for _, id in ipairs(zones) do exports.ox_target:removeZone(id) end
    zones = {}
    for i = 1, #Config.Towers do
        local c = Config.Towers[i]
        local t = Radio.builtinTower(c)
        zones[#zones + 1] = exports.ox_target:addSphereZone({
            coords = t.access, radius = 1.5, debug = false,
            options = targetOptions('blaze_radio_btower_' .. i, function() return Radio.builtinTower(c) end, function() builtinTowerMenu(c) end),
        })
    end
end

CreateThread(function()
    Wait(1500)
    refreshAdmin()
    buildZones()
end)
AddStateBagChangeHandler('blazeRadioBuiltin', 'global', function() SetTimeout(100, buildZones) end)
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', refreshAdmin)

-- alert for AlertJobs when a tower goes down
RegisterNetEvent('blaze_radio:client:towerAlert', function(data)
    if type(data) ~= 'table' or not data.coords then return end
    lib.notify({ title = 'Tower alarm', description = data.tamper and ('Tamper alarm: someone tried to break into "%s".'):format(data.label or 'a radio tower')
        or ('Tampering alarm: "%s" just went offline.'):format(data.label or 'a radio tower'), type = 'error', duration = 10000 })
    local b = SB.AlertBlip or {}
    local blip = AddBlipForCoord(data.coords.x, data.coords.y, data.coords.z)
    SetBlipSprite(blip, b.sprite or 459)
    SetBlipColour(blip, b.colour or 1)
    SetBlipScale(blip, b.scale or 1.1)
    SetBlipFlashes(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(('Tower alarm: %s'):format(data.label or 'tower'))
    EndTextCommandSetBlipName(blip)
    SetTimeout((b.seconds or 120) * 1000, function() if DoesBlipExist(blip) then RemoveBlip(blip) end end)
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, id in ipairs(zones) do pcall(function() exports.ox_target:removeZone(id) end) end
end)

RegisterNetEvent('blaze_radio:client:towerMenu', function()
    if GetInvokingResource() then return end
    openMenu()
end)
