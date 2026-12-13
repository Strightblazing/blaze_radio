---------------------------------------------------------------------
-- Talking animation while push-to-talk is held (Config.TalkAnim)
-- Pazeee_NewRadioEmotes styles when that resource is running,
-- otherwise the GTA handheld radio prop. Each player picks a style
-- with /radioanim or MENU > Talk style (saved in KVP).
---------------------------------------------------------------------
local TA = Config.TalkAnim or {}
if not TA.Enabled then return end

local KVP = 'blaze_radio:talkanim'
local PAZEEE = 'Pazeee_NewRadioEmotes'
local active = nil -- { dict, clip, prop }

local function pazeeeOn()
    return TA.Pazeee ~= false and GetResourceState(PAZEEE) == 'started'
end

-- a free style can play when its animation exists (GTA's own, or streamed by any running resource)
local function freeOk(s)
    return s.dict and DoesAnimDictExist(s.dict)
end

-- the style with this id if it can play right now (paid pack running / animation present), else nil
local function styleById(id)
    if not id or id == false then return nil end
    if id == 'gta' then id = 'gta_mouth' end -- saved by older versions
    for _, s in ipairs(Config.PazeeeStyles or {}) do
        if s.id == id then return pazeeeOn() and s or nil end
    end
    for _, s in ipairs(Config.FreeStyles or {}) do
        if s.id == id then return freeOk(s) and s or nil end
    end
end

-- default for players who never picked (or picked a style that can't play now): paid > free > GTA
local function defaultStyle()
    return (pazeeeOn() and styleById(TA.Default or 'pradioa')) or styleById(TA.FreeDefault or 'walkie') or styleById('gta_mouth')
end

-- The style to play right now: { dict, clip, prop?, bone?, pos?, rot? } or nil for none
local function currentStyle()
    local pick = GetResourceKvpString(KVP)
    if pick == 'none' then return nil end
    local s = styleById(pick) or defaultStyle()
    -- weak signal: hold the radio up, searching for a better link (handheld styles only)
    if s and s.bone and Radio.signalBars and Radio.signalBars() <= 1 then
        local w = (pazeeeOn() and styleById(TA.WeakSignal)) or styleById(TA.FreeWeakSignal)
        if w then s = w end
    end
    if s then
        return { dict = s.dict, clip = s.clip, prop = s.bone and (s.prop or 'prop_cs_hand_radio') or nil, bone = s.bone, pos = s.pos, rot = s.rot }
    end
    local f = TA.Fallback or {}
    return { dict = f.dict, clip = f.anim, prop = f.prop, bone = f.bone, pos = f.pos, rot = f.rot }
end

local function stop()
    if not active then return end
    local ped = PlayerPedId()
    StopAnimTask(ped, active.dict, active.clip, -4.0)
    if active.prop and DoesEntityExist(active.prop) then DeleteEntity(active.prop) end
    active = nil
end

local function start()
    stop()
    local ped = PlayerPedId()
    if IsEntityDead(ped) or IsPedRagdoll(ped) or IsPedSwimming(ped) then return end
    local st = currentStyle()
    if not st or not st.dict then return end
    if not lib.requestAnimDict(st.dict, 1000) then return end
    active = { dict = st.dict, clip = st.clip }
    -- 49 = upper body only, loop, keep moving
    TaskPlayAnim(ped, st.dict, st.clip, 4.0, 4.0, -1, 49, 0.0, false, false, false)
    RemoveAnimDict(st.dict)
    if st.prop and st.bone then
        local model = lib.requestModel(st.prop, 1000)
        if not model or not active then return end
        local c = GetEntityCoords(ped)
        local obj = CreateObject(model, c.x, c.y, c.z + 0.2, false, false, false)
        local pos, rot = st.pos or vec3(0, 0, 0), st.rot or vec3(0, 0, 0)
        AttachEntityToEntity(obj, ped, GetPedBoneIndex(ped, st.bone), pos.x, pos.y, pos.z, rot.x, rot.y, rot.z, true, true, false, true, 1, true)
        SetModelAsNoLongerNeeded(model)
        active.prop = obj
    end
end

-- pma-voice plays its own shoulder animation; turn it off while this one is on
CreateThread(function()
    Wait(1000)
    pcall(function() exports['pma-voice']:setDisableRadioAnim(true) end)
end)

AddEventHandler('pma-voice:radioActive', function(talking)
    if talking then start() else stop() end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    stop()
    pcall(function() exports['pma-voice']:setDisableRadioAnim(false) end)
end)

-- Style picker
function Radio.openTalkStyleMenu()
    local pick = GetResourceKvpString(KVP)
    if pick == 'gta' then pick = 'gta_mouth' end
    if pick ~= 'none' and not styleById(pick) then pick = (defaultStyle() or {}).id end -- show what actually plays
    local options = {}
    local function add(id, title, desc)
        options[#options + 1] = {
            title = title,
            description = desc,
            icon = pick == id and 'circle-check' or 'circle',
            onSelect = function()
                SetResourceKvp(KVP, id)
                lib.notify({ title = 'Radio', description = ('Talk style: %s'):format(title), type = 'success' })
            end,
        }
    end
    if pazeeeOn() then
        for _, s in ipairs(Config.PazeeeStyles or {}) do
            if not s.hidden then add(s.id, s.label, (s.bone and 'Holds the radio' or 'No prop') .. ' · New Radio Emote Pack') end
        end
    end
    for _, s in ipairs(Config.FreeStyles or {}) do
        if not s.hidden and freeOk(s) then add(s.id, s.label, s.bone and 'Holds the radio' or 'No prop') end
    end
    add('none', 'No animation', nil)
    lib.registerContext({ id = 'blaze_radio_talkstyle', title = 'Radio talk style', options = options })
    lib.showContext('blaze_radio_talkstyle')
end

RegisterCommand('radioanim', function() Radio.openTalkStyleMenu() end, false)
TriggerEvent('chat:addSuggestion', '/radioanim', 'Pick how your character holds the radio while talking')
