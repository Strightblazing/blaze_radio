---------------------------------------------------------------------
-- Man down (Config.ManDown): when you go down while on a channel,
-- the radio counts down and then sends a MAN DOWN emergency.
-- Works with Blaze Medical / qbx_medical (isDead state) or plain GTA death.
---------------------------------------------------------------------
local M = Config.ManDown or {}
if not M.Enabled then return end
local state = Radio.state

local function isDown()
    if LocalPlayer.state.isDead then return true end
    return IsEntityDead(cache.ped) or IsPedDeadOrDying(cache.ped, true)
end

local function jobAllowed()
    if not M.Jobs then return true end
    local pd = exports.qbx_core:GetPlayerData() or {}
    local job = pd.job or {}
    for _, j in ipairs(M.Jobs) do
        if j == job.name or j == job.type then return true end
    end
    return false
end

local sentThisDown = false

CreateThread(function()
    while true do
        Wait(1000)
        if not isDown() then
            sentThisDown = false
        elseif not sentThisDown and state.channel ~= 0 and jobAllowed() then
            -- countdown, cancel with the key
            local left, cancelled = M.Delay or 15, false
            local key = M.CancelKey or 38
            local endsAt = GetGameTimer() + left * 1000
            NUI.send('tone', { kind = 'lowbatt', flash = 'MAN DOWN IN ' .. left })
            local shown = nil
            while GetGameTimer() < endsAt do
                if not isDown() or state.channel == 0 then cancelled = true break end
                local secs = math.ceil((endsAt - GetGameTimer()) / 1000)
                if secs ~= left then
                    left = secs
                    if left <= 5 then NUI.send('tone', { kind = 'tpt' }) end
                end
                if shown ~= left then -- redraw the prompt once a second, not every frame
                    shown = left
                    lib.showTextUI(('[E] Cancel man-down alert (%d)'):format(left), { position = 'left-center', icon = 'triangle-exclamation' })
                end
                if IsControlJustPressed(0, key) or IsDisabledControlJustPressed(0, key) then cancelled = true break end
                Wait(0)
            end
            lib.hideTextUI()
            sentThisDown = true -- one alert (or one cancel) per time down
            if cancelled then
                if isDown() then lib.notify({ title = 'Radio', description = 'Man-down alert cancelled.', type = 'inform' }) end
            else
                TriggerServerEvent('blaze_radio:server:emergency', 'mandown')
            end
        end
    end
end)
