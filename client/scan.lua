-- Blaze Radio - scan mode (client)
-- The scan list is your presets. The server adds you (listen-only) to those channels' voice lists and tells
-- you who is talking there; here we make them audible with a radio effect. Your PTT stays on your channel.

local SC = Config.Scan
local state = Radio.state
local KVP_SCAN = 'blaze_radio:scan'

local scan = {
    on = GetResourceKvpInt(KVP_SCAN) == 1,
    live = {},     -- channels the server says are being scanned
    talkers = {},  -- [serverId] = payload
    home = 0,
}

function Radio.isScanning()
    return scan.on
end

local function notify(description, type)
    lib.notify({ title = 'Radio', description = description, type = type or 'inform' })
end

-- Our own radio submix for scanned audio (pma-voice's is internal to it)
local submix
local function getSubmix()
    if submix then return submix end
    submix = CreateAudioSubmix('BlazeRadioScan')
    SetAudioSubmixEffectRadioFx(submix, 0)
    SetAudioSubmixEffectParamInt(submix, 0, `default`, 1)
    AddAudioSubmixOutput(submix, 0)
    return submix
end

local function volume()
    return math.max(0.0, math.min(1.0, (state.volume / 10) * SC.Volume))
end

local function pushNui()
    local labels = {}
    for i = 1, #scan.live do labels[i] = Config.FormatChannel(scan.live[i]) end
    NUI.send('scan', { on = scan.on, channels = labels })
end

local function stopTalker(id)
    local t = scan.talkers[id]
    if not t then return end
    scan.talkers[id] = nil
    MumbleSetVolumeOverrideByServerId(id, -1.0)
    MumbleSetSubmixForServerId(id, -1)
    NUI.send('scanTalk', { id = id, talking = false })
end

local function stopAll()
    for id in pairs(scan.talkers) do stopTalker(id) end
end

-- Tell the server what to scan (empty list = off)
local function sendScan()
    local list = {}
    if scan.on and SC.Enabled then list = Radio.presetChannels() end
    TriggerServerEvent('blaze_radio:server:setScan', list)
    if not scan.on then
        scan.live = {}
        stopAll()
    end
    pushNui()
end
Radio.onPresetsChanged = function()
    if scan.on then sendScan() end
end

function Radio.toggleScan()
    if not SC.Enabled then return notify('Scan is turned off on this server.', 'error') end
    scan.on = not scan.on
    SetResourceKvpInt(KVP_SCAN, scan.on and 1 or 2)
    if scan.on and #Radio.presetChannels() == 0 then
        notify('Scan on. Save channels to presets (hold 1-9) to scan them.', 'inform')
    elseif not scan.on then
        notify('Scan off.', 'inform')
    end
    sendScan()
end

RegisterNetEvent('blaze_radio:client:scanState', function(live)
    local wasEmpty = #scan.live == 0
    scan.live = type(live) == 'table' and live or {}
    if scan.on and wasEmpty and #scan.live > 0 then
        local names = {}
        for i = 1, #scan.live do names[i] = Config.ChannelLabel(scan.live[i]) end
        notify('Scanning: ' .. table.concat(names, ', '), 'inform')
    end
    pushNui()
end)

RegisterNetEvent('blaze_radio:client:scanStop', function(ch)
    local label = Config.FormatChannel(ch)
    for id, t in pairs(scan.talkers) do
        if t.channel == label then stopTalker(id) end
    end
end)

RegisterNetEvent('blaze_radio:client:scanTalk', function(p)
    if type(p) ~= 'table' or not p.id then return end
    if not p.talking then return stopTalker(p.id) end
    if not scan.on or state.channel == 0 or Radio.isCutOff() then return end
    scan.talkers[p.id] = p
    MumbleSetVolumeOverrideByServerId(p.id, volume())
    MumbleSetSubmixForServerId(p.id, getSubmix())
    p.static = Radio.staticFor(p.id)
    NUI.send('scanTalk', p)
end)

-- Slow housekeeping: signal lost, own channel changed, volume changed
CreateThread(function()
    local lastVol = state.volume
    while true do
        Wait(500)
        if next(scan.talkers) then
            if Radio.isCutOff() or state.channel == 0 or state.channel ~= scan.home then
                stopAll()
            elseif state.volume ~= lastVol then
                for id in pairs(scan.talkers) do MumbleSetVolumeOverrideByServerId(id, volume()) end
            end
        end
        scan.home = state.channel
        lastVol = state.volume
    end
end)

RegisterCommand('radioscan', function()
    Radio.toggleScan()
end, false)

local function onLogin()
    SetTimeout(1500, function()
        if scan.on then sendScan() else pushNui() end
    end)
end
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', onLogin)
AddEventHandler('onResourceStart', function(res)
    if res == GetCurrentResourceName() and LocalPlayer.state.isLoggedIn then onLogin() end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    stopAll()
end)

Radio.pushScan = pushNui
