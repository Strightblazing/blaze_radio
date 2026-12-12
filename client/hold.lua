---------------------------------------------------------------------
-- Holding the radio (Config.HoldAnim): while the handheld is open,
-- your character holds the GTA radio prop and looks at it, so others
-- can see you're using or setting up your radio.
-- Pauses while you talk (the talk animation takes over) and comes back after.
---------------------------------------------------------------------
local H = Config.HoldAnim or {}
if not H.Enabled then return end
local state = Radio.state

local holding = nil -- { prop = entity }
local talking = false
local starting = false -- a start is loading the anim / prop

local function canPlay(ped)
    return not (IsEntityDead(ped) or IsPedRagdoll(ped) or IsPedSwimming(ped) or IsPedFalling(ped)
        or IsPedClimbing(ped) or IsPedGettingIntoAVehicle(ped) or LocalPlayer.state.isDead)
end

local function stopHold()
    if not holding then return end
    local ped = cache.ped
    StopAnimTask(ped, H.dict, H.anim, -3.0)
    if holding.prop and DoesEntityExist(holding.prop) then DeleteEntity(holding.prop) end
    holding = nil
end

local function playAnim(ped)
    if not lib.requestAnimDict(H.dict, 1000) then return false end
    -- 49 = upper body only, loop, you can still walk
    TaskPlayAnim(ped, H.dict, H.anim, 3.0, 3.0, -1, 49, 0.0, false, false, false)
    RemoveAnimDict(H.dict)
    return true
end

local function startHold()
    if holding or starting or talking or not state.open then return end
    local ped = cache.ped
    if not canPlay(ped) then return end
    starting = true
    local ok = playAnim(ped)
    starting = false
    if not ok then return end
    holding = {}
    local model = lib.requestModel(H.prop or 'prop_cs_hand_radio', 1000)
    if not model or not holding or not state.open then return stopHold() end
    local c = GetEntityCoords(ped)
    local obj = CreateObject(model, c.x, c.y, c.z + 0.2, false, false, false)
    local pos, rot = H.pos or vec3(0, 0, 0), H.rot or vec3(0, 0, 0)
    AttachEntityToEntity(obj, ped, GetPedBoneIndex(ped, H.bone or 28422), pos.x, pos.y, pos.z, rot.x, rot.y, rot.z, true, true, false, true, 1, true)
    SetModelAsNoLongerNeeded(model)
    holding.prop = obj
end

-- Called by Radio.open / Radio.close
function Radio.setHolding(on)
    if on then CreateThread(startHold) else stopHold() end
end

-- Talking: the talk animation (and its own prop) takes over, then we pick the radio back up
AddEventHandler('pma-voice:radioActive', function(on)
    talking = on == true
    if talking then
        stopHold()
    elseif state.open then
        SetTimeout(250, function() if state.open and not talking then startHold() end end)
    end
end)

-- While open: keep the animation going if something interrupted it (got knocked, entered a car...)
CreateThread(function()
    while true do
        if state.open and not talking then
            local ped = cache.ped
            if holding then
                if not canPlay(ped) then
                    stopHold()
                elseif not IsEntityPlayingAnim(ped, H.dict, H.anim, 3) then
                    playAnim(ped)
                end
            else
                startHold()
            end
            Wait(500)
        else
            if holding and not state.open then stopHold() end
            Wait(1000)
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() then stopHold() end
end)
