---------------------------------------------------------------------
-- Signal finder (Config.SignalFinder): /radiosignal or MENU > Signal finder.
-- Like a metal detector: the radio beeps faster and higher the stronger
-- the signal, a live meter shows strength and where the tower is, and
-- your character holds the radio out and sweeps it side to side.
---------------------------------------------------------------------
local F = Config.SignalFinder or {}
if not F.Enabled then return end

local active = false
local onRadio = false -- started from the radio: the radio's screen runs the finder game (radio stays up, mouse free)
local talking = false
local anim = nil -- { dict, clip, prop }

local function notify(description, type)
    lib.notify({ title = 'Signal finder', description = description, type = type or 'inform' })
end

local function pazeeeOn()
    return F.Pazeee ~= false and GetResourceState('Pazeee_NewRadioEmotes') == 'started'
end

-- the animation to play: Pazeee "bad signal" (radio held up, searching) or the GTA fallback
local function animStyle()
    if pazeeeOn() then
        for _, s in ipairs(Config.PazeeeStyles or {}) do
            if s.id == (F.PazeeeStyle or 'pradioi') then
                return { dict = s.dict, clip = s.clip, prop = 'prop_cs_hand_radio', bone = s.bone, pos = s.pos, rot = s.rot }
            end
        end
    end
    local f = F.Fallback or {}
    return { dict = f.dict, clip = f.anim, prop = f.prop, bone = f.bone, pos = f.pos, rot = f.rot }
end

local function stopAnim()
    if not anim then return end
    StopAnimTask(cache.ped, anim.dict, anim.clip, -3.0)
    if anim.prop and DoesEntityExist(anim.prop) then DeleteEntity(anim.prop) end
    anim = nil
end

local function canAnim(ped)
    return not (IsEntityDead(ped) or IsPedRagdoll(ped) or IsPedSwimming(ped) or IsPedFalling(ped)
        or IsPedClimbing(ped) or IsPedInAnyVehicle(ped, true) or LocalPlayer.state.isDead)
end

local function startAnim()
    if anim or talking or not F.Sweep then return end
    local ped = cache.ped
    if not canAnim(ped) then return end
    local st = animStyle()
    if not st.dict or not lib.requestAnimDict(st.dict, 1000) then return end
    if anim or not active then return end
    anim = { dict = st.dict, clip = st.clip }
    TaskPlayAnim(ped, st.dict, st.clip, 3.0, 3.0, -1, 49, 0.0, false, false, false)
    RemoveAnimDict(st.dict)
    if st.prop and st.bone then
        local model = lib.requestModel(st.prop, 1000)
        if not model or not anim or not active then return stopAnim() end
        local c = GetEntityCoords(ped)
        local obj = CreateObject(model, c.x, c.y, c.z + 0.2, false, false, false)
        local pos, rot = st.pos or vec3(0, 0, 0), st.rot or vec3(0, 0, 0)
        AttachEntityToEntity(obj, ped, GetPedBoneIndex(ped, st.bone), pos.x, pos.y, pos.z, rot.x, rot.y, rot.z, true, true, false, true, 1, true)
        SetModelAsNoLongerNeeded(model)
        anim.prop = obj
    end
end

---------------------------------------------------------------------
-- Coverage circles on the map (F.MapCircles) while the finder is on
---------------------------------------------------------------------
local MC = F.MapCircles or {}
local circles = { list = nil, linked = nil, blips = {} } -- blips[i] = { radius, marker, tower }

local function clearCircles()
    for _, b in ipairs(circles.blips) do
        if DoesBlipExist(b.radius) then RemoveBlip(b.radius) end
        if DoesBlipExist(b.marker) then RemoveBlip(b.marker) end
    end
    circles.blips, circles.list, circles.linked = {}, nil, nil
end

local function colourCircles(linked)
    for _, b in ipairs(circles.blips) do
        local c = (linked and b.tower == linked) and (MC.LinkedColour or 2) or (MC.Colour or 3)
        SetBlipColour(b.radius, c)
        SetBlipColour(b.marker, c)
    end
    circles.linked = linked
end

-- (re)draw when the tower list changes (a repeater went up, an admin placed a tower), recolour on a new link
local function updateCircles(linked)
    if not MC.Enabled then return end
    local list = Radio.allTowers()
    if list ~= circles.list then
        clearCircles()
        circles.list = list
        for i = 1, #list do
            local t = list[i]
            local r = AddBlipForRadius(t.coords.x, t.coords.y, t.coords.z, t.range + 0.0)
            SetBlipAlpha(r, MC.Alpha or 70)
            SetBlipAsShortRange(r, false)
            local m = AddBlipForCoord(t.coords.x, t.coords.y, t.coords.z)
            SetBlipSprite(m, MC.Sprite or 1)
            SetBlipScale(m, MC.Scale or 0.6)
            SetBlipAsShortRange(m, false)
            BeginTextCommandSetBlipName('STRING')
            AddTextComponentSubstringPlayerName(('Radio: %s'):format(t.label or t.short or 'Tower'))
            EndTextCommandSetBlipName(m)
            circles.blips[#circles.blips + 1] = { radius = r, marker = m, tower = t }
        end
        colourCircles(linked)
    elseif linked ~= circles.linked then
        colourCircles(linked)
    end
end

local COMPASS = { 'N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW' }

-- bearing (degrees clockwise from north) from a to b
local function bearing(a, b)
    return (math.deg(math.atan(b.x - a.x, b.y - a.y)) + 360) % 360
end

local function stop(quiet, keepRadio)
    if not active then return end
    active = false
    stopAnim()
    clearCircles()
    NUI.send('finder', { on = false })
    if onRadio and not Radio.state.open and not keepRadio then NUI.send('close') end -- the radio was only up for the game
    onRadio = false
    if not quiet then notify('Signal finder off.') end
end

local function start(fromRadio)
    if active then return end
    if Radio.hasRadio and not Radio.hasRadio() then return notify('You need a radio.', 'error') end
    onRadio = fromRadio == true
    if Radio.state.open then
        if onRadio then Radio.release() else Radio.close() end
    end
    active = true
    if onRadio then
        notify('Find the nearest tower: follow the arrow, face it with 4 bars to lock on. Backspace: back to the radio · Esc: put it away.', 'inform')
    else
        notify(('Walk around: the faster it beeps, the better the signal. /radiosignal again to stop.'), 'inform')
    end

    -- radio game keys: Backspace = back to the radio screen, Esc = stop and put the radio away
    -- (Esc is held back from the pause menu while the game runs, and for a moment after)
    if onRadio then
        CreateThread(function()
            while active and onRadio do
                DisableControlAction(0, 200, true) -- Esc (pause menu)
                DisableControlAction(0, 199, true) -- P (pause menu)
                if IsDisabledControlJustPressed(0, 200) then
                    stop(true)
                    local untilT = GetGameTimer() + 400
                    while GetGameTimer() < untilT do DisableControlAction(0, 200, true) Wait(0) end
                    break
                elseif IsControlJustPressed(0, 194) then -- Backspace
                    stop(true, true) -- keep the radio up: straight back to its home screen
                    Radio.open()
                    break
                end
                Wait(0)
            end
        end)
    end

    -- reading: measure, push to the meter
    CreateThread(function()
        local endsAt = GetGameTimer() + (F.Timeout or 120) * 1000
        while active do
            if GetGameTimer() > endsAt then stop(true) notify('Signal finder timed out.') break end
            if Radio.hasRadio and not Radio.hasRadio() then stop(true) break end
            local strength, tower, nearest, dist, jam = Radio.measureSignal()
            local pos = GetEntityCoords(cache.ped)
            local target = nearest or tower -- always point at the nearest tower
            updateCircles(jam ~= 'jammed' and tower or nil)
            local data = {
                on = true,
                strength = strength,
                bars = Radio.barsFor(strength),
                jammed = jam == 'jammed',
                fringe = jam == 'fringe',
                tower = tower and (tower.short or tower.label) or nil,
                view = onRadio and 'radio' or nil,
            }
            if target and jam ~= 'jammed' then
                local b = bearing(pos, target.coords)
                local cam = GetGameplayCamRot(2).z -- GTA heading: counter-clockwise from north
                data.target = target.label
                data.dist = math.floor(#(pos.xy - target.coords.xy))
                data.compass = COMPASS[math.floor((b + 22.5) / 45) % 8 + 1]
                data.arrow = (b + cam) % 360 -- direction on screen, relative to where you're looking
                data.linked = tower ~= nil and tower == target
            end
            NUI.send('finder', data)
            Wait(onRadio and math.min(F.Interval or 250, 100) or (F.Interval or 250)) -- radio game: smooth arrow
        end
    end)

    -- sweep: hold the radio out and turn slowly side to side while you stand still
    CreateThread(function()
        local base, side, nextTurn = nil, 1, 0
        while active do
            local ped = cache.ped
            if talking or not canAnim(ped) then
                stopAnim()
                base = nil
            else
                if not anim then startAnim()
                elseif not IsEntityPlayingAnim(ped, anim.dict, anim.clip, 3) then
                    TaskPlayAnim(ped, anim.dict, anim.clip, 3.0, 3.0, -1, 49, 0.0, false, false, false)
                end
                local still = GetEntitySpeed(ped) < 0.2
                    and not IsControlPressed(0, 30) and not IsControlPressed(0, 31)
                if F.Sweep and still and (F.SweepAngle or 30) > 0 then
                    base = base or GetEntityHeading(ped)
                    if GetGameTimer() >= nextTurn then
                        side = -side
                        TaskAchieveHeading(ped, (base + side * (F.SweepAngle or 30)) % 360, F.SweepTime or 1400)
                        nextTurn = GetGameTimer() + (F.SweepTime or 1400) + 250
                    end
                else
                    base = nil -- walking: sweep again around the new facing once you stop
                end
            end
            Wait(200)
        end
        stopAnim()
    end)
end

function Radio.toggleFinder(fromRadio)
    if active then stop() else start(fromRadio) end
end
Radio.finderActive = function() return active end
Radio.finderOnRadio = function() return active and onRadio end
Radio.stopFinder = function(quiet) stop(quiet) end

-- the radio game locked on: show the result for a moment, then put the radio away
function Radio.finderLocked(ms, best)
    if not (active and onRadio) then return end
    local t = math.floor((tonumber(ms) or 0) / 1000)
    local text = ('Signal locked in %d:%02d.'):format(t // 60, t % 60)
    if best then text = text .. ' New best!' end
    notify(text, 'success')
    SetTimeout(4000, function() if active and onRadio then stop(true) end end)
end

-- talking: the talk animation takes over, the finder's comes back after
AddEventHandler('pma-voice:radioActive', function(on) talking = on == true end)

-- lost the radio, died, logged out
AddEventHandler('ox_inventory:updateInventory', function()
    if active and Radio.hasRadio and not Radio.hasRadio() then stop(true) end
end)
RegisterNetEvent('qbx_core:client:playerLoggedOut', function() stop(true) end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() then stop(true) end
end)
