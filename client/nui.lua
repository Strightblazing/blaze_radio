-- Blaze Radio - NUI bridge
NUI = {}
Radio = Radio or {}

function NUI.send(action, data)
    SendNUIMessage({ action = action, data = data })
end

function NUI.focus(state)
    SetNuiFocus(state, state)
    SetNuiFocusKeepInput(false)
end

local function cb(name, handler)
    RegisterNUICallback(name, function(data, respond)
        local ok, result = pcall(handler, data or {})
        if not ok then
            print(('^1[blaze_radio] NUI %s failed: %s^0'):format(name, result))
            result = nil
        end
        respond(result or 'ok')
    end)
end

cb('ready', function() Radio.onNuiReady() end)
cb('close', function() Radio.close() end)
-- knobs: CH = channel selector, VOL = on / off / volume
cb('chUp', function() Radio.channelKnob(1) end)
cb('chDown', function() Radio.channelKnob(-1) end)
cb('volUp', function() Radio.volumeKnob(1) end)
cb('volDown', function() Radio.volumeKnob(-1) end)
cb('toggleList', function() Radio.toggleList() end)
cb('toggleHud', function() Radio.toggleHud() end)
cb('setChannel', function(data) Radio.join(data.channel, true) end)
cb('setNickname', function(data) Radio.setNickname(data.nickname) end)
cb('powerOff', function() Radio.powerOff() end)
cb('powerOn', function() Radio.powerOn() end)
cb('emergency', function() Radio.emergency() end)
cb('layout', function() Radio.layout() end)
cb('channelList', function() Radio.pushChannelList() end)
cb('favToggle', function(data) Radio.toggleFav(data.channel) end)
-- tower sabotage mini-game (client/towers.lua)
cb('bypassGuess', function(data) return Radio.bypassGuess(tostring(data.guess or '')) or { invalid = true } end)
cb('bypassRoute', function(data) return { ok = Radio.bypassRoute(data.rots) == true } end)
cb('bypassEnd', function(data) Radio.bypassEnd(data.result) end)
cb('presetSave', function(data) Radio.savePreset(data.slot) end)
cb('presetRecall', function(data) Radio.recallPreset(data.slot) end)
cb('presetClear', function(data) Radio.clearPreset(data.slot) end)
cb('scanToggle', function() Radio.toggleScan() end)
cb('talkStyle', function()
    if not Radio.openTalkStyleMenu then return end
    Radio.close()
    Radio.openTalkStyleMenu()
end)
cb('signalFinder', function()
    if Radio.toggleFinder then Radio.toggleFinder(true) else Radio.close() Radio.signalReport() end -- the game runs on the radio
end)
cb('finderLocked', function(data) if Radio.finderLocked then Radio.finderLocked(data.ms, data.best) end end)
cb('layoutSave', function(data) Radio.saveLayout(data.layout) end)
cb('display', function(data) Radio.saveDisplay(data) end)
cb('layoutQuiet', function(data) Radio.saveLayout(data.layout, true) end)
