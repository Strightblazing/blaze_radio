-- Blaze Radio - radio jammers
-- ox_inventory: ['radio_jammer'] = { ..., client = { export = 'blaze_radio.useJammer' } }

local J = Config.Jammers

local function notify(description, type)
    lib.notify({ title = 'Radio jammer', description = description, type = type or 'inform' })
end

local busy = false

-- Spot on the ground just in front of you
local function groundSpot()
    local ped = cache.ped
    local pos = GetOffsetFromEntityInWorldCoords(ped, 0.0, 0.9, 0.0)
    local found, z = GetGroundZFor_3dCoord(pos.x, pos.y, pos.z + 1.0, false)
    if not found then z = pos.z - 0.95 end
    return vec3(pos.x, pos.y, z), GetEntityHeading(ped)
end

exports('useJammer', function()
    if not J.Enabled then return notify('Jammers are turned off on this server.', 'error') end
    if busy then return end
    if cache.vehicle then return notify('Get out of the vehicle first.', 'error') end
    if IsPedSwimming(cache.ped) or IsPedFalling(cache.ped) then return end
    busy = true
    exports.ox_inventory:closeInventory()
    local ok = lib.progressBar({
        duration = J.PlaceTime,
        label = 'Setting up jammer',
        canCancel = true,
        disable = { move = true, car = true, combat = true },
        anim = { dict = 'anim@amb@clubhouse@tutorial@bkr_tut_ig3@', clip = 'machinic_loop_mechandplayer' },
    })
    if ok then
        local coords, heading = groundSpot()
        local done, err = lib.callback.await('blaze_radio:jammer:place', false, coords, heading)
        if done then
            notify(('Jammer running. Radios within %d m are cut off.'):format(math.floor(J.Radius)), 'success')
        elseif err then
            notify(err, 'error')
        end
    end
    busy = false
end)

local function jammerState(entity)
    local st = Entity(entity).state.blazeJammer
    return type(st) == 'table' and st or nil
end

local function canDisable()
    local pd = exports.qbx_core:GetPlayerData()
    return pd and Config.JobInList(pd.job, J.DisableJobs)
end

if J.Enabled then
    exports.ox_target:addModel(J.Model, {
        {
            name = 'blaze_radio_jammer_pickup',
            icon = 'fa-solid fa-hand',
            label = 'Pick up jammer',
            distance = 2.0,
            canInteract = function(entity)
                local st = jammerState(entity)
                local pd = exports.qbx_core:GetPlayerData()
                return st and pd and st.owner == pd.citizenid
            end,
            onSelect = function(data)
                local st = jammerState(data.entity)
                if not st then return end
                local done, err = lib.callback.await('blaze_radio:jammer:pickup', false, st.id)
                if done then notify('Jammer packed up.', 'success') elseif err then notify(err, 'error') end
            end,
        },
        {
            name = 'blaze_radio_jammer_disable',
            icon = 'fa-solid fa-screwdriver-wrench',
            label = 'Disable jammer',
            distance = 2.0,
            canInteract = function(entity)
                return jammerState(entity) ~= nil and canDisable()
            end,
            onSelect = function(data)
                local st = jammerState(data.entity)
                if not st then return end
                if not lib.progressBar({
                    duration = J.DisableTime,
                    label = 'Disabling jammer',
                    canCancel = true,
                    disable = { move = true, car = true, combat = true },
                    anim = { dict = 'anim@amb@clubhouse@tutorial@bkr_tut_ig3@', clip = 'machinic_loop_mechandplayer' },
                }) then return end
                local done, err = lib.callback.await('blaze_radio:jammer:disable', false, st.id)
                if done then notify('Jammer disabled.', 'success') elseif err then notify(err, 'error') end
            end,
        },
    })

    AddEventHandler('onResourceStop', function(res)
        if res ~= GetCurrentResourceName() then return end
        exports.ox_target:removeModel(J.Model, { 'blaze_radio_jammer_pickup', 'blaze_radio_jammer_disable' })
    end)
end
