---------------------------------------------------------------------
-- Battery (Config.Battery): drains while on a channel, faster while
-- transmitting. At 0 the radio leaves its channel and won't join one
-- until a spare is swapped in or it charges in a vehicle.
-- Saved per character in KVP.
---------------------------------------------------------------------
local B = Config.Battery or {}
local state = Radio.state

local level, levelCid = 100.0, nil
local talking, charging = false, false
local lastSent, lastSave = -1, 0
local warnedLow, warnedCritical, lastCriticalBeep = false, false, 0

local function notify(description, type)
    lib.notify({ title = 'Radio', description = description, type = type or 'inform' })
end

local function cid()
    local pd = exports.qbx_core:GetPlayerData()
    return pd and pd.citizenid or nil
end

local function kvpKey(c) return 'blaze_radio:battery:' .. c end

-- load this character's battery (on login or character switch)
local function ensureLoaded()
    local c = cid()
    if not c or c == levelCid then return end
    levelCid = c
    local v = GetResourceKvpFloat(kvpKey(c))
    -- a never-saved key reads 0.0: treat as a fresh battery
    level = (GetResourceKvpString(kvpKey(c) .. ':set') == '1') and v or 100.0
    lastSent = -1
    warnedLow, warnedCritical = level <= (B.Low or 15), level <= (B.Critical or 5)
end

local function save()
    if not levelCid then return end
    SetResourceKvpFloat(kvpKey(levelCid), level)
    SetResourceKvp(kvpKey(levelCid) .. ':set', '1')
end

local function push(force)
    local shown = math.floor(level + 0.5)
    if not force and shown == lastSent then return end
    lastSent = shown
    NUI.send('battery', { level = shown, charging = charging, enabled = true })
end

function Radio.batteryLevel()
    if not B.Enabled then return nil end
    ensureLoaded()
    return math.floor(level + 0.5)
end

function Radio.batteryDead()
    if not B.Enabled then return false end
    ensureLoaded()
    return level <= 0
end

local function die()
    level = 0
    save()
    push(true)
    if state.channel ~= 0 then Radio.leave(true) end
    NUI.send('tone', { kind = 'lowbatt' })
    notify('Radio battery is dead. Swap in a spare or charge it in a vehicle.', 'error')
    TriggerServerEvent('blaze_radio:server:batteryLog', 'dead')
end

local function chargerHere()
    if Radio.nearStationCharger and Radio.nearStationCharger() then return true end
    local C = B.Charge or {}
    if not C.Enabled then return false end
    local ped = cache.ped
    if not IsPedInAnyVehicle(ped, false) then return false end
    local veh = GetVehiclePedIsIn(ped, false)
    if veh == 0 or not GetIsVehicleEngineRunning(veh) then return false end
    if C.AnyVehicle then return true end
    local class = GetVehicleClass(veh)
    for _, c in ipairs(C.Classes or {}) do if c == class then return true end end
    local model = GetEntityModel(veh)
    for _, m in ipairs(C.Models or {}) do if joaat(m) == model then return true end end
    return false
end

AddEventHandler('pma-voice:radioActive', function(on) talking = on == true end)

-- 5 s tick: drain / charge, warnings
CreateThread(function()
    if not B.Enabled then return end
    local TICK = 5000
    while true do
        Wait(TICK)
        if LocalPlayer.state.isLoggedIn then
            ensureLoaded()
            local mins = TICK / 60000
            local was = level
            local wasCharging = charging
            charging = level < 100 and chargerHere() and Radio.hasRadio and Radio.hasRadio() or false

            if charging then
                level = math.min(100, level + (B.Charge.Rate or 4.0) * mins)
                if not wasCharging then notify('Radio charging.', 'success') end
            elseif state.channel ~= 0 and not (Radio.atStation and Radio.atStation()) then
                level = math.max(0, level - ((B.DrainOn or 0.6) + (talking and (B.DrainTalk or 3.0) or 0)) * mins)
            end
            if wasCharging ~= charging then push(true) end

            -- warnings when crossing down
            if level < was then
                if not warnedLow and level <= (B.Low or 15) then
                    warnedLow = true
                    NUI.send('tone', { kind = 'lowbatt', flash = 'LOW BATTERY' })
                    notify(('Radio battery low (%d%%).'):format(math.floor(level + 0.5)), 'warning')
                end
                if not warnedCritical and level <= (B.Critical or 5) then
                    warnedCritical = true
                    lastCriticalBeep = GetGameTimer()
                    NUI.send('tone', { kind = 'lowbatt', flash = 'BATTERY CRITICAL' })
                    notify('Radio battery almost dead.', 'error')
                elseif warnedCritical and state.channel ~= 0 and GetGameTimer() - lastCriticalBeep > 60000 then
                    lastCriticalBeep = GetGameTimer()
                    NUI.send('tone', { kind = 'lowbatt', flash = 'BATTERY CRITICAL' })
                end
                if level <= 0 and was > 0 then die() end
            end
            if level > (B.Low or 15) then warnedLow = false end
            if level > (B.Critical or 5) then warnedCritical = false end

            push(false)
            if GetGameTimer() - lastSave > 30000 or (level == 0) ~= (was == 0) then
                lastSave = GetGameTimer()
                save()
            end
        end
    end
end)

-- Spare battery item (ox_inventory: client = { export = 'blaze_radio.useBattery' })
exports('useBattery', function()
    if not B.Enabled then return end
    exports.ox_inventory:closeInventory()
    ensureLoaded()
    if level >= 99 then return notify('The radio battery is already full.', 'inform') end
    if not lib.progressBar({
        duration = B.SwapTime or 4000,
        label = 'Swapping radio battery',
        useWhileDead = false,
        canCancel = true,
        disable = { combat = true },
        anim = { dict = 'cellphone@', clip = 'cellphone_text_read_base' },
        prop = { model = 'prop_cs_hand_radio', bone = 28422, pos = vec3(0.0, 0.0, 0.0), rot = vec3(0.0, 0.0, 0.0) },
    }) then return end
    local ok, err = lib.callback.await('blaze_radio:battery:swap', false, math.floor(level + 0.5))
    if not ok then return notify(err or 'You don\'t have a spare battery.', 'error') end
    level = 100.0
    warnedLow, warnedCritical = false, false
    save()
    push(true)
    notify('Fresh battery in.', 'success')
    if Radio.onBatteryChanged then Radio.onBatteryChanged() end
end)

-- after a character switch, show that character's battery
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    levelCid = nil
    ensureLoaded()
    push(true)
end)

function Radio.pushBattery()
    if not B.Enabled then
        NUI.send('battery', { enabled = false })
        return
    end
    ensureLoaded()
    push(true)
end

RegisterCommand('radiobattery', function()
    if not B.Enabled then return notify('Radio batteries are turned off on this server.', 'inform') end
    ensureLoaded()
    notify(('Battery %d%%%s'):format(math.floor(level + 0.5), charging and ' (charging)' or ''), 'inform')
end, false)
