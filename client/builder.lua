---------------------------------------------------------------------
-- /radiochannels: in-game channel builder (admins)
--   Channels: add, edit, move, remove, reset to config.lua
--   Default presets per job, radio model per job
---------------------------------------------------------------------
local function notify(description, type)
    lib.notify({ title = 'Radio channels', description = description, type = type or 'inform' })
end

local function save(what, data)
    local ok, result = lib.callback.await('blaze_radio:builder:save', false, what, data)
    if not ok then notify(result or 'Save failed.', 'error') end
    Wait(250) -- let the new list arrive before the menu redraws
    return ok, result
end

local openMenu

---------------------------------------------------------------------
-- Jobs and job types for pickers
---------------------------------------------------------------------
local function jobOptions(extra)
    local out, seen, types = {}, {}, {}
    local jobs = exports.qbx_core:GetJobs() or {}
    for name, j in pairs(jobs) do
        if j.type and j.type ~= '' then types[j.type] = true end
    end
    local typeNames = {}
    for t in pairs(types) do typeNames[#typeNames + 1] = t end
    table.sort(typeNames)
    for _, t in ipairs(typeNames) do
        out[#out + 1] = { value = t, label = ('All %s jobs (type)'):format(t:upper()) }
        seen[t] = true
    end
    local names = {}
    for name in pairs(jobs) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
        if not seen[name] and name ~= 'unemployed' then
            out[#out + 1] = { value = name, label = ('%s (%s)'):format(jobs[name].label or name, name) }
            seen[name] = true
        end
    end
    for _, v in ipairs(extra or {}) do -- values saved earlier that aren't jobs on this server
        if not seen[v] then out[#out + 1] = { value = v, label = v }; seen[v] = true end
    end
    return out
end

local function jobLabel(v)
    local j = (exports.qbx_core:GetJobs() or {})[v]
    return j and j.label or v:upper()
end

local function joinList(t, empty)
    if not t or #t == 0 then return empty end
    local out = {}
    for i = 1, #t do out[i] = t[i] end
    return table.concat(out, ', ')
end

---------------------------------------------------------------------
-- Channels
---------------------------------------------------------------------
local function counts()
    return lib.callback.await('blaze_radio:builder:counts', false) or {}
end

local function sortedChannels()
    local list = {}
    for ch in pairs(Config.Channels) do list[#list + 1] = ch end
    table.sort(list)
    return list
end

local function removedChannels()
    local out = {}
    local b = GlobalState.blazeRadioBuilder or {}
    for key, e in pairs(b.channels or {}) do
        local ch = Config.NormalizeChannel(tonumber(key))
        if ch and type(e) == 'table' and e.deleted and Config.ChannelsFromConfig[ch] then out[#out + 1] = ch end
    end
    table.sort(out)
    return out
end

local channelsMenu, channelMenu

local function editChannel(ch)
    local c = ch and Config.Channels[ch] or {}
    local input = lib.inputDialog(ch and ('Edit channel %s'):format(Config.FormatChannel(ch)) or 'New channel', {
        { type = 'number', label = 'Channel number', default = ch, required = true,
            min = Config.MinChannel, max = Config.MaxChannel, precision = Config.ChannelDecimals,
            description = ('%s to %s'):format(Config.FormatChannel(Config.MinChannel), Config.FormatChannel(Config.MaxChannel)) },
        { type = 'input', label = 'Name on the radio', default = c.label, max = 24, placeholder = 'LEO Tac 2' },
        { type = 'multi-select', label = 'Who can join', description = 'Leave empty = open to everyone', options = jobOptions(c.jobs), default = c.jobs, searchable = true, clearable = true },
        { type = 'multi-select', label = 'Who can listen with scan (not join)', options = jobOptions(c.scan), default = c.scan, searchable = true, clearable = true },
        { type = 'checkbox', label = 'Encrypted (lock icon on the HUD)', checked = c.encrypted == true },
        { type = 'checkbox', label = 'Unit locations on the map', checked = c.blips == true },
        { type = 'checkbox', label = 'Works anywhere (no tower needed)', checked = c.ignoreTowers == true },
    })
    if not input then
        if ch then return channelMenu(ch) end
        return channelsMenu()
    end
    local newCh = Config.NormalizeChannel(input[1])
    if not newCh then
        notify('That channel number is out of range.', 'error')
        return editChannel(ch)
    end
    if newCh ~= ch and Config.Channels[newCh] then
        local yes = lib.alertDialog({
            header = ('Channel %s is already set up'):format(Config.FormatChannel(newCh)),
            content = ('"%s" is on that number. Replace it?'):format(Config.ChannelLabel(newCh)),
            centered = true, cancel = true,
        })
        if yes ~= 'confirm' then return editChannel(ch) end
    end
    local ok = save('channel', {
        channel = newCh, oldChannel = ch,
        label = input[2], jobs = input[3], scan = input[4],
        encrypted = input[5], blips = input[6], ignoreTowers = input[7],
    })
    if ok then notify(('Channel %s saved.'):format(Config.FormatChannel(newCh)), 'success') end
    channelMenu(newCh)
end

function channelMenu(ch)
    local c = Config.Channels[ch]
    if not c then return channelsMenu() end
    local n = counts()[Config.ChannelKey(ch)] or 0
    local fromConfig = Config.ChannelsFromConfig[ch] ~= nil
    local opts = {
        { title = c.jobs and ('Locked: %s'):format(joinList(c.jobs)) or 'Open to everyone', icon = c.jobs and 'lock' or 'lock-open', readOnly = true },
        { title = ('Scan: %s'):format(joinList(c.scan, 'members only')), icon = 'satellite-dish', readOnly = true },
        { title = table.concat({
            c.encrypted and 'Encrypted' or 'Not encrypted',
            c.blips and 'unit blips' or 'no blips',
            c.ignoreTowers and 'works anywhere' or 'needs towers',
        }, ' · '), icon = 'sliders', readOnly = true },
        { title = ('On it right now: %d'):format(n), icon = 'users', readOnly = true },
        { title = fromConfig and (c.edited and 'From config.lua, changed in game' or 'From config.lua') or 'Added in game', icon = 'circle-info', readOnly = true },
        { title = 'Edit', description = 'Name, number, who can join or scan, options', icon = 'pen', onSelect = function() editChannel(ch) end },
    }
    if fromConfig and c.edited then
        opts[#opts + 1] = {
            title = 'Reset to config.lua', icon = 'rotate-left',
            onSelect = function()
                if save('reset', { channel = ch }) then notify('Reset to config.lua.', 'success') end
                channelMenu(ch)
            end,
        }
    end
    opts[#opts + 1] = {
        title = 'Remove channel', description = 'It becomes an open, unnamed channel. Anyone on it stays on.', icon = 'trash', iconColor = '#e05a5a',
        onSelect = function()
            local yes = lib.alertDialog({
                header = ('Remove "%s"?'):format(c.label or ('CH ' .. Config.FormatChannel(ch))),
                content = fromConfig and 'You can bring it back with Reset under Removed channels.' or 'This channel was added in game and will be gone.',
                centered = true, cancel = true,
            })
            if yes ~= 'confirm' then return channelMenu(ch) end
            if save('delete', { channel = ch }) then notify('Channel removed.', 'success') end
            channelsMenu()
        end,
    }
    lib.registerContext({
        id = 'blaze_radio_builder_channel',
        title = ('CH %s · %s'):format(Config.FormatChannel(ch), c.label or 'unnamed'),
        menu = 'blaze_radio_builder_channels',
        options = opts,
    })
    lib.showContext('blaze_radio_builder_channel')
end

function channelsMenu()
    local n = counts()
    local opts = {
        { title = 'Add channel', icon = 'plus', onSelect = function() editChannel(nil) end },
    }
    for _, ch in ipairs(sortedChannels()) do
        local c = Config.Channels[ch]
        local on = n[Config.ChannelKey(ch)] or 0
        local tag = not Config.ChannelsFromConfig[ch] and ' · new' or (c.edited and ' · changed' or '')
        opts[#opts + 1] = {
            title = ('CH %s · %s'):format(Config.FormatChannel(ch), c.label or 'unnamed'),
            description = ('%s%s · %d on now%s'):format(c.jobs and ('Locked: ' .. joinList(c.jobs)) or 'Open', c.scan and (' · scan: ' .. joinList(c.scan)) or '', on, tag),
            icon = c.jobs and 'lock' or 'tower-broadcast',
            onSelect = function() channelMenu(ch) end,
        }
    end
    for _, ch in ipairs(removedChannels()) do
        local c = Config.ChannelsFromConfig[ch]
        opts[#opts + 1] = {
            title = ('CH %s · %s · removed'):format(Config.FormatChannel(ch), c.label or 'unnamed'),
            description = 'From config.lua. Select to bring it back.', icon = 'trash-arrow-up', iconColor = '#8a93a0',
            onSelect = function()
                if save('reset', { channel = ch }) then notify('Channel restored from config.lua.', 'success') end
                channelsMenu()
            end,
        }
    end
    lib.registerContext({ id = 'blaze_radio_builder_channels', title = 'Channels', menu = 'blaze_radio_builder', options = opts })
    lib.showContext('blaze_radio_builder_channels')
end

---------------------------------------------------------------------
-- Default presets per job
---------------------------------------------------------------------
local presetsMenu

local function presetText(p)
    if not p or not next(p) then return 'none' end
    local parts = {}
    for slot = 1, 9 do
        if p[slot] then parts[#parts + 1] = ('%d: %s'):format(slot, Config.FormatChannel(p[slot])) end
    end
    return table.concat(parts, ' · ')
end

local function editPresets(job)
    local p = Config.JobPresets[job] or {}
    local fields = {}
    for slot = 1, 9 do
        local ch = p[slot]
        fields[slot] = {
            type = 'number', label = ('Key %d'):format(slot), default = ch, precision = Config.ChannelDecimals,
            min = Config.MinChannel, max = Config.MaxChannel,
            description = ch and Config.ChannelLabel(ch) or 'empty',
        }
    end
    local input = lib.inputDialog(('Default presets: %s'):format(jobLabel(job)), fields)
    if not input then return presetsMenu() end
    local out = {}
    for slot = 1, 9 do out[slot] = input[slot] end
    if save('presets', { job = job, presets = out }) then notify('Default presets saved.', 'success') end
    presetsMenu(job)
end

function presetsMenu(job)
    if job then
        local p = Config.JobPresets[job]
        local opts = {
            { title = ('Keys: %s'):format(presetText(p)), description = 'For players who haven\'t saved their own presets yet', icon = 'table-cells', readOnly = true },
            { title = 'Edit keys 1-9', icon = 'pen', onSelect = function() editPresets(job) end },
            {
                title = 'Send to players with this job now', description = 'Replaces the presets of everyone online with this job', icon = 'paper-plane',
                onSelect = function()
                    local ok, n = save('presetsPush', { job = job })
                    if ok then notify(('Sent to %d player(s).'):format(n or 0), 'success') end
                    presetsMenu(job)
                end,
            },
        }
        if Config.JobPresetsFromConfig[job] or p then
            opts[#opts + 1] = {
                title = 'Reset to config.lua', icon = 'rotate-left',
                onSelect = function()
                    if save('presetsReset', { job = job }) then notify('Reset.', 'success') end
                    presetsMenu(job)
                end,
            }
        end
        lib.registerContext({ id = 'blaze_radio_builder_presets_job', title = ('Default presets: %s'):format(jobLabel(job)), menu = 'blaze_radio_builder_presets', options = opts })
        return lib.showContext('blaze_radio_builder_presets_job')
    end
    local opts = {}
    for _, o in ipairs(jobOptions()) do
        local p = Config.JobPresets[o.value]
        opts[#opts + 1] = {
            title = o.label, description = p and presetText(p) or 'No defaults',
            icon = p and 'table-cells' or 'circle', onSelect = function() presetsMenu(o.value) end,
        }
    end
    lib.registerContext({ id = 'blaze_radio_builder_presets', title = 'Default presets per job', menu = 'blaze_radio_builder', options = opts })
    lib.showContext('blaze_radio_builder_presets')
end

---------------------------------------------------------------------
-- Radio model per job
---------------------------------------------------------------------
local modelsMenu

local function pickModel(job)
    local current = job == 'Default' and Config.RadioModels.Default or Config.RadioModels.Jobs[job]
    local opts = {}
    for _, id in ipairs({ 'px6', 'xg200', 'px8' }) do
        opts[#opts + 1] = {
            title = Config.ModelNames[id], icon = current == id and 'circle-check' or 'circle',
            onSelect = function()
                if save('model', { job = job, model = id }) then notify('Saved.', 'success') end
                modelsMenu()
            end,
        }
    end
    opts[#opts + 1] = {
        title = 'Use config.lua', description = job == 'Default' and 'config.lua default' or 'Back to the config.lua choice (or the default radio)', icon = 'rotate-left',
        onSelect = function()
            if save('model', { job = job, model = 'config' }) then notify('Saved.', 'success') end
            modelsMenu()
        end,
    }
    lib.registerContext({ id = 'blaze_radio_builder_model', title = ('Radio for %s'):format(job == 'Default' and 'everyone else' or jobLabel(job)), menu = 'blaze_radio_builder_models', options = opts })
    lib.showContext('blaze_radio_builder_model')
end

function modelsMenu()
    local opts = {
        {
            title = ('Everyone else: %s'):format(Config.ModelNames[Config.RadioModels.Default] or Config.RadioModels.Default),
            description = 'Jobs without their own radio', icon = 'walkie-talkie', onSelect = function() pickModel('Default') end,
        },
    }
    for _, o in ipairs(jobOptions()) do
        local m = Config.RadioModels.Jobs[o.value]
        opts[#opts + 1] = {
            title = o.label, description = m and (Config.ModelNames[m] or m) or 'Default radio',
            icon = m and 'walkie-talkie' or 'circle', onSelect = function() pickModel(o.value) end,
        }
    end
    lib.registerContext({ id = 'blaze_radio_builder_models', title = 'Radio per job', menu = 'blaze_radio_builder', options = opts })
    lib.showContext('blaze_radio_builder_models')
end

---------------------------------------------------------------------
-- Base stations
---------------------------------------------------------------------
local ST = Config.Stations or {}
local stationsMenu

local function channelList(chs)
    local out = {}
    for _, c in ipairs(chs or {}) do out[#out + 1] = Config.FormatChannel(c) end
    return table.concat(out, ', ')
end

local function parseChannels(text)
    local out = {}
    for part in tostring(text or ''):gmatch('[^,%s]+') do
        local ch = Config.NormalizeChannel(part)
        if ch then out[#out + 1] = ch end
    end
    return out
end

-- s = existing station or nil; returns the form data or nil when cancelled
local function stationForm(s)
    s = s or {}
    local input = lib.inputDialog(s.id and ('Edit %s'):format(s.label) or 'New base station', {
        { type = 'input', label = 'Name', default = s.label, placeholder = 'Mission Row dispatch desk', required = true, max = 64 },
        { type = 'number', label = 'Home channel', default = s.channel, required = true, min = Config.MinChannel, max = Config.MaxChannel, precision = Config.ChannelDecimals },
        { type = 'input', label = 'Other channels it can switch to', default = channelList(s.channels), placeholder = '2, 3.5, 5', description = 'Comma separated, empty = home channel only' },
        { type = 'multi-select', label = 'Who can use it', description = 'Empty = anyone', options = jobOptions(s.jobs), default = s.id and s.jobs or (not s.id and ST.DefaultJobs or nil), searchable = true, clearable = true },
        { type = 'checkbox', label = 'Room speaker (people nearby hear the channel)', checked = s.id == nil or s.speaker == true },
        { type = 'number', label = 'Antenna range (m), 0 = off', default = s.antenna or ((ST.Antenna or {}).Enabled and (ST.Antenna.Range or 500) or 0), min = 0, max = 3000 },
    })
    if not input then return nil end
    return { label = input[1], channel = input[2], channels = parseChannels(input[3]), jobs = input[4], speaker = input[5], antenna = input[6] or 0 }
end

local function pickStationModel(cb)
    local opts = {}
    for _, p in ipairs(ST.Props or {}) do
        if IsModelInCdimage(joaat(p.model)) then
            opts[#opts + 1] = { title = p.label, description = p.model, icon = 'tower-broadcast', onSelect = function() cb(p.model) end }
        end
    end
    opts[#opts + 1] = {
        title = 'Other GTA model...', icon = 'keyboard',
        onSelect = function()
            local input = lib.inputDialog('Any GTA model', { { type = 'input', label = 'Model name', required = true, max = 64 } })
            if not input then return stationsMenu() end
            local model = input[1]:match('^%s*(.-)%s*$')
            if not IsModelInCdimage(joaat(model)) then
                notify(('"%s" is not a GTA model.'):format(model), 'error')
                return stationsMenu()
            end
            cb(model)
        end,
    }
    lib.registerContext({ id = 'blaze_radio_station_props', title = 'Pick a desk prop', menu = 'blaze_radio_stations', options = opts })
    lib.showContext('blaze_radio_station_props')
end

local function placeStation()
    pickStationModel(function(model)
        local spot = Radio.placeProp(model)
        if not spot then return stationsMenu() end
        local form = stationForm(nil)
        if not form then return stationsMenu() end
        form.model, form.coords, form.heading = model, spot.coords, spot.heading
        local ok, err = lib.callback.await('blaze_radio:stations:add', false, form)
        if ok then notify(('Base station "%s" placed.'):format(form.label), 'success') else notify(err or 'Could not save.', 'error') end
        Wait(250)
        stationsMenu()
    end)
end

function Radio.stationMenu(s)
    local opts = {
        { title = ('Home CH %s · %s'):format(Config.FormatChannel(s.channel), Config.ChannelLabel(s.channel)), description = #(s.channels or {}) > 0 and ('Also: ' .. channelList(s.channels)) or 'Home channel only', icon = 'tower-broadcast', readOnly = true },
        { title = ('For: %s'):format(s.jobs and table.concat(s.jobs, ', ') or 'everyone'), icon = 'users', readOnly = true },
        { title = ('Room speaker %s · antenna %s'):format(s.speaker and 'on' or 'off', (s.antenna or 0) > 0 and ('%d m'):format(math.floor(s.antenna)) or 'off'), icon = 'sliders', readOnly = true },
        {
            title = 'Edit', icon = 'pen',
            onSelect = function()
                local form = stationForm(s)
                if form then
                    local ok, err = lib.callback.await('blaze_radio:stations:edit', false, s.id, form)
                    if ok then notify('Saved.', 'success') else notify(err or 'Could not save.', 'error') end
                    Wait(250)
                end
                stationsMenu()
            end,
        },
        {
            title = 'Move', description = 'Place the same prop again', icon = 'up-down-left-right',
            onSelect = function()
                local spot = Radio.placeProp(s.model)
                if spot then
                    local ok, err = lib.callback.await('blaze_radio:stations:move', false, s.id, spot.coords, spot.heading)
                    if ok then notify('Moved.', 'success') else notify(err or 'Could not move.', 'error') end
                    Wait(250)
                end
                stationsMenu()
            end,
        },
        {
            title = 'Teleport here', icon = 'location-arrow',
            onSelect = function() SetEntityCoords(cache.ped, s.x, s.y, s.z + 1.0, false, false, false, false) end,
        },
        {
            title = 'Delete', icon = 'trash', iconColor = '#e05a5a',
            onSelect = function()
                if lib.alertDialog({ header = ('Delete "%s"?'):format(s.label), content = 'The desk prop and its settings are removed.', centered = true, cancel = true }) ~= 'confirm' then
                    return Radio.stationMenu(s)
                end
                local ok, err = lib.callback.await('blaze_radio:stations:delete', false, s.id)
                if ok then notify('Deleted.', 'success') else notify(err or 'Could not delete.', 'error') end
                Wait(250)
                stationsMenu()
            end,
        },
    }
    lib.registerContext({ id = 'blaze_radio_station', title = s.label, menu = 'blaze_radio_stations', options = opts })
    lib.showContext('blaze_radio_station')
end

function stationsMenu()
    local opts = {
        { title = 'Place a base station', description = 'Aim where the desk radio goes', icon = 'plus', onSelect = placeStation },
    }
    local pos = GetEntityCoords(cache.ped)
    local all = Radio.stations and Radio.stations() or {}
    for _, s in ipairs(all) do
        local d = #(pos - vec3(s.x, s.y, s.z))
        opts[#opts + 1] = {
            title = s.label,
            description = ('CH %s · %s · %s away'):format(Config.FormatChannel(s.live or s.channel), s.jobs and table.concat(s.jobs, ', ') or 'everyone',
                d < 1000 and ('%d m'):format(math.floor(d)) or ('%.1f km'):format(d / 1000)),
            icon = 'tower-broadcast',
            onSelect = function() Radio.stationMenu(s) end,
        }
    end
    lib.registerContext({ id = 'blaze_radio_stations', title = ('Base stations (%d)'):format(#all), menu = 'blaze_radio_builder', options = opts })
    lib.showContext('blaze_radio_stations')
end

local channelAdmin = false
function Radio.isChannelAdmin() return channelAdmin end
CreateThread(function()
    Wait(2000)
    channelAdmin = lib.callback.await('blaze_radio:builder:isAdmin', false) == true
end)
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    SetTimeout(2000, function() channelAdmin = lib.callback.await('blaze_radio:builder:isAdmin', false) == true end)
end)

---------------------------------------------------------------------
-- Main menu
---------------------------------------------------------------------
function openMenu()
    local nCh, nLocked = 0, 0
    for _, c in pairs(Config.Channels) do
        nCh = nCh + 1
        if c.jobs then nLocked = nLocked + 1 end
    end
    local nPresets = 0
    for _ in pairs(Config.JobPresets) do nPresets = nPresets + 1 end
    local menu = {
        id = 'blaze_radio_builder',
        title = 'Radio channels',
        options = {
            { title = ('Channels (%d, %d locked)'):format(nCh, nLocked), description = 'Add, edit, move or remove channels and who can use them', icon = 'list', onSelect = channelsMenu },
            { title = 'Default presets per job', description = ('Keypad 1-9 for new radios · %d job(s) set'):format(nPresets), icon = 'table-cells', onSelect = function() presetsMenu() end },
            { title = 'Radio per job', description = 'PX-6, XG-200 or PX-8 XE', icon = 'walkie-talkie', onSelect = modelsMenu },
            { title = 'Towers and signal', description = '/radiotowers', icon = 'tower-broadcast', onSelect = function() ExecuteCommand('radiotowers') end },
        },
    }
    if ST.Enabled then
        table.insert(menu.options, 4, { title = 'Base stations', description = 'Desk radios in stations: place, edit, move', icon = 'building', onSelect = stationsMenu })
    end
    lib.registerContext(menu)
    lib.showContext('blaze_radio_builder')
end

RegisterNetEvent('blaze_radio:client:builderMenu', function()
    if GetInvokingResource() then return end
    openMenu()
end)
