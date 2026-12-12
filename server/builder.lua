---------------------------------------------------------------------
-- In-game channel builder (/radiochannels): channels, default presets
-- per job, radio model per job. Saved in blaze_radio_settings (key
-- 'builder'); config.lua is never changed. Synced with GlobalState.
---------------------------------------------------------------------
local B = Config.Builder or {}
local builder = { channels = {}, jobPresets = {}, models = { Jobs = {} } }

local function isAdmin(src)
    return IsPlayerAceAllowed(src, 'command.radiochannels')
end

local function publish()
    GlobalState.blazeRadioBuilder = builder
    Config.ApplyBuilder(builder) -- the server's own copy right away
    TriggerEvent('blaze_radio:channelsChanged')
end

local function save()
    MySQL.query.await('INSERT INTO blaze_radio_settings (`key`, `value`) VALUES (?, ?) ON DUPLICATE KEY UPDATE `value` = VALUES(`value`)',
        { 'builder', json.encode(builder) })
end

MySQL.ready(function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `blaze_radio_settings` (
            `key` VARCHAR(64) NOT NULL,
            `value` LONGTEXT NOT NULL,
            PRIMARY KEY (`key`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]])
    local raw = MySQL.scalar.await('SELECT `value` FROM blaze_radio_settings WHERE `key` = ?', { 'builder' })
    local ok, v = pcall(json.decode, raw or '')
    if ok and type(v) == 'table' then
        builder.channels = type(v.channels) == 'table' and v.channels or {}
        builder.jobPresets = type(v.jobPresets) == 'table' and v.jobPresets or {}
        builder.models = type(v.models) == 'table' and v.models or { Jobs = {} }
        builder.models.Jobs = type(builder.models.Jobs) == 'table' and builder.models.Jobs or {}
    end
    publish()
end)

---------------------------------------------------------------------
-- Validation helpers
---------------------------------------------------------------------
local function cleanText(s, max)
    if type(s) ~= 'string' then return nil end
    s = s:gsub('[%c<>]', ''):match('^%s*(.-)%s*$')
    if s == '' then return nil end
    return s:sub(1, max)
end

local function cleanJobs(v)
    if type(v) ~= 'table' then return nil end
    local out, seen = {}, {}
    for _, j in ipairs(v) do
        j = cleanText(j, 32)
        if j then
            j = j:lower()
            if not seen[j] then seen[j] = true; out[#out + 1] = j end
        end
        if #out >= 30 then break end
    end
    return #out > 0 and out or nil
end

local MODELS = { px6 = true, xg200 = true, px8 = true }

---------------------------------------------------------------------
-- Callbacks
---------------------------------------------------------------------
-- How many radios are on each channel right now: { ['<ch>'] = n }
lib.callback.register('blaze_radio:builder:isAdmin', function(src) return isAdmin(src) end)

lib.callback.register('blaze_radio:builder:counts', function(src)
    if not isAdmin(src) then return {} end
    local out = {}
    for _, p in ipairs(GetPlayers()) do
        local ch = tonumber(Player(tonumber(p)).state.radioChannel)
        if ch and ch ~= 0 then
            local key = Config.ChannelKey(ch)
            out[key] = (out[key] or 0) + 1
        end
    end
    return out
end)

-- what: 'channel' | 'delete' | 'reset' | 'presets' | 'presetsReset' | 'presetsPush' | 'model'
lib.callback.register('blaze_radio:builder:save', function(src, what, data)
    if not isAdmin(src) or type(data) ~= 'table' then return false, 'Not allowed.' end
    local logLine, fields

    if what == 'channel' then
        local ch = Config.NormalizeChannel(data.channel)
        if not ch then return false, ('Channel must be %s to %s.'):format(Config.FormatChannel(Config.MinChannel), Config.FormatChannel(Config.MaxChannel)) end
        local old = data.oldChannel and Config.NormalizeChannel(data.oldChannel)
        local key = Config.ChannelKey(ch)
        if old and old ~= ch then
            -- moved to a new number: the old number goes back to config (or open)
            if Config.ChannelsFromConfig[old] then
                builder.channels[Config.ChannelKey(old)] = { deleted = true }
            else
                builder.channels[Config.ChannelKey(old)] = nil
            end
        end
        local entry = {
            label = cleanText(data.label, 24),
            jobs = cleanJobs(data.jobs),
            scan = cleanJobs(data.scan),
            encrypted = data.encrypted == true or nil,
            blips = data.blips == true or nil,
            ignoreTowers = data.ignoreTowers == true or nil,
        }
        builder.channels[key] = entry
        logLine = ('Saved channel %s "%s".'):format(key, entry.label or ('CH ' .. key))
        fields = {
            Channel = key,
            Jobs = entry.jobs and table.concat(entry.jobs, ', ') or 'open to everyone',
            Scan = entry.scan and table.concat(entry.scan, ', ') or 'none',
            Options = table.concat({ entry.encrypted and 'encrypted' or nil, entry.blips and 'unit blips' or nil, entry.ignoreTowers and 'no towers needed' or nil }, ', '),
        }
    elseif what == 'delete' then
        local ch = Config.NormalizeChannel(data.channel)
        if not ch then return false, 'Unknown channel.' end
        local key = Config.ChannelKey(ch)
        if Config.ChannelsFromConfig[ch] then builder.channels[key] = { deleted = true } else builder.channels[key] = nil end
        logLine = ('Removed channel %s (it is now an open, unnamed channel).'):format(key)
    elseif what == 'reset' then
        local ch = Config.NormalizeChannel(data.channel)
        if not ch then return false, 'Unknown channel.' end
        builder.channels[Config.ChannelKey(ch)] = nil
        logLine = ('Reset channel %s to config.lua.'):format(Config.ChannelKey(ch))
    elseif what == 'presets' or what == 'presetsReset' then
        local job = cleanText(data.job, 32)
        if not job then return false, 'Pick a job.' end
        job = job:lower()
        if what == 'presetsReset' then
            builder.jobPresets[job] = nil
            logLine = ('Reset default presets for %s.'):format(job)
        else
            local p = {}
            for slot = 1, 9 do
                local ch = data.presets and Config.NormalizeChannel(data.presets[slot] or data.presets[tostring(slot)])
                if ch then p[tostring(slot)] = ch end
            end
            builder.jobPresets[job] = next(p) and p or {}
            local parts = {}
            for slot = 1, 9 do if p[tostring(slot)] then parts[#parts + 1] = ('%d: %s'):format(slot, Config.FormatChannel(p[tostring(slot)])) end end
            logLine = ('Set default presets for %s.'):format(job)
            fields = { Presets = #parts > 0 and table.concat(parts, ' · ') or 'none' }
        end
    elseif what == 'presetsPush' then
        local job = cleanText(data.job, 32)
        if not job then return false, 'Pick a job.' end
        job = job:lower()
        local n = 0
        for _, p in pairs(exports.qbx_core:GetQBPlayers()) do
            local j = p.PlayerData.job or {}
            if j.name == job or j.type == job then
                TriggerClientEvent('blaze_radio:client:applyJobPresets', p.PlayerData.source)
                n = n + 1
            end
        end
        Logs.log('channel', src, ('Pushed default presets to %d %s player(s).'):format(n, job))
        return true, n
    elseif what == 'model' then
        local job = cleanText(data.job, 32)
        if not job then return false, 'Pick a job.' end
        local model = data.model
        if model ~= 'config' and not MODELS[model] then return false, 'Unknown radio.' end
        if job == 'Default' then
            builder.models.Default = model ~= 'config' and model or nil
        else
            job = job:lower()
            builder.models.Jobs[job] = model ~= 'config' and model or nil
        end
        logLine = ('Radio for %s: %s.'):format(job, model == 'config' and 'config.lua' or (Config.ModelNames[model] or model))
    else
        return false, 'Unknown change.'
    end

    save()
    publish()
    if logLine then Logs.log('channel', src, logLine, fields) end
    return true
end)

lib.addCommand('radiochannels', {
    help = 'Channel builder: channels, who can use them, default presets and radios per job',
    restricted = B.Admin or 'group.admin',
}, function(src)
    TriggerClientEvent('blaze_radio:client:builderMenu', src)
end)
