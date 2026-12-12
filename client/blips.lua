---------------------------------------------------------------------
-- Unit locations (Config.UnitBlips): blips for the other members of
-- a channel with blips = true. Cleared when you leave the channel.
---------------------------------------------------------------------
local U = Config.UnitBlips or {}
if not U.Enabled then return end
local state = Radio.state

local blips = {} -- [serverId] = blip
local lastUpdate, blipChannel = 0, nil

local function clearAll()
    for id, b in pairs(blips) do
        if DoesBlipExist(b) then RemoveBlip(b) end
        blips[id] = nil
    end
    blipChannel = nil
end

RegisterNetEvent('blaze_radio:client:unitBlips', function(ch, units)
    if state.channel ~= ch or type(units) ~= 'table' then return clearAll() end
    if blipChannel ~= ch then clearAll() end
    blipChannel, lastUpdate = ch, GetGameTimer()
    local seen = {}
    for _, u in ipairs(units) do
        if u.id ~= cache.serverId then
            seen[u.id] = true
            local b = blips[u.id]
            if not b or not DoesBlipExist(b) then
                b = AddBlipForCoord(u.x, u.y, u.z)
                SetBlipSprite(b, U.Sprite or 1)
                SetBlipColour(b, U.Colour or 3)
                SetBlipScale(b, U.Scale or 0.8)
                SetBlipAsShortRange(b, false)
                SetBlipCategory(b, 7)
                ShowHeadingIndicatorOnBlip(b, true)
                blips[u.id] = b
            else
                SetBlipCoords(b, u.x, u.y, u.z)
            end
            SetBlipRotation(b, math.floor(u.h or 0))
            BeginTextCommandSetBlipName('STRING')
            AddTextComponentSubstringPlayerName(u.label or 'Unit')
            EndTextCommandSetBlipName(b)
        end
    end
    for id, b in pairs(blips) do
        if not seen[id] then
            if DoesBlipExist(b) then RemoveBlip(b) end
            blips[id] = nil
        end
    end
end)

-- left the channel, or no updates for a while (you're alone on it): clear
CreateThread(function()
    while true do
        Wait(2000)
        if next(blips) and (state.channel ~= blipChannel or GetGameTimer() - lastUpdate > ((U.Interval or 3) * 1000 * 3)) then
            clearAll()
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() then clearAll() end
end)
