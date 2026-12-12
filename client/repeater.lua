-- Blaze Radio - mobile repeaters on command vehicles
-- ox_target on the vehicle, or /repeater from the driver seat. The server keeps the live list.

local R = Config.Repeaters
if not R.Enabled then return end

local models = {}
for i = 1, #R.Models do models[joaat(R.Models[i])] = true end

local function notify(description, type)
    lib.notify({ title = 'Radio', description = description, type = type or 'inform' })
end

local function allowed()
    local pd = exports.qbx_core:GetPlayerData()
    return pd and Config.JobInList(pd.job, R.Jobs)
end

local function isCommand(veh)
    return veh and veh ~= 0 and DoesEntityExist(veh) and models[GetEntityModel(veh)] == true
end

local function isDeployed(veh)
    return Entity(veh).state.blazeRepeater == true
end

local busy = false

local function deploy(veh)
    if busy then return end
    if not allowed() then return notify('Only on-duty units can deploy a repeater.', 'error') end
    if GetEntitySpeed(veh) > 1.0 then return notify('Park the vehicle first.', 'error') end
    if not GetIsVehicleEngineRunning(veh) then return notify('Start the engine first.', 'error') end
    busy = true
    local ok = lib.progressBar({
        duration = R.DeployTime,
        label = 'Raising repeater mast',
        useWhileDead = false,
        canCancel = true,
        disable = { move = true, car = true, combat = true },
    })
    if ok then
        local done, err = lib.callback.await('blaze_radio:repeater:deploy', false, NetworkGetNetworkIdFromEntity(veh))
        if done then
            notify(('Mobile repeater up. Radios within %d m link to it.'):format(math.floor(R.Range)), 'success')
            Radio.refreshSignal()
        else
            notify(err or 'The repeater could not be deployed.', 'error')
        end
    end
    busy = false
end

local function stop(veh)
    if busy then return end
    local done, err = lib.callback.await('blaze_radio:repeater:stop', false, NetworkGetNetworkIdFromEntity(veh))
    if done then
        notify('Mobile repeater down.', 'inform')
        Radio.refreshSignal()
    else
        notify(err or 'Could not shut the repeater down.', 'error')
    end
end

exports.ox_target:addGlobalVehicle({
    {
        name = 'blaze_radio_repeater_up',
        icon = 'fa-solid fa-tower-broadcast',
        label = 'Deploy mobile repeater',
        distance = 3.0,
        canInteract = function(entity)
            return isCommand(entity) and not isDeployed(entity) and allowed()
        end,
        onSelect = function(data) deploy(data.entity) end,
    },
    {
        name = 'blaze_radio_repeater_down',
        icon = 'fa-solid fa-tower-broadcast',
        label = 'Take down mobile repeater',
        distance = 3.0,
        canInteract = function(entity)
            return isCommand(entity) and isDeployed(entity) and allowed()
        end,
        onSelect = function(data) stop(data.entity) end,
    },
})

RegisterCommand('repeater', function()
    local veh = cache.vehicle
    if not veh or veh == 0 or GetPedInVehicleSeat(veh, -1) ~= cache.ped then
        return notify('Sit in the driver seat of a command vehicle.', 'error')
    end
    if not isCommand(veh) then return notify('This vehicle has no repeater.', 'error') end
    if isDeployed(veh) then stop(veh) else deploy(veh) end
end, false)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    exports.ox_target:removeGlobalVehicle({ 'blaze_radio_repeater_up', 'blaze_radio_repeater_down' })
end)
