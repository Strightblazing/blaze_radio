---------------------------------------------------------------------
-- Live channel list: config.lua + in-game edits (/radiochannels).
-- Config.Channels is updated in place on the server and every client,
-- so every check that reads it (locks, labels, scan, blips) follows the edits.
--
-- GlobalState.blazeRadioBuilder = {
--   channels   = { ['<ch>'] = { label, jobs, scan, encrypted, blips, ignoreTowers } | { deleted = true } },
--   jobPresets = { ['<job or type>'] = { [1..9] = ch } },
--   models     = { Default = 'px6', Jobs = { ['<job or type>'] = 'px6' | 'xg200' | 'px8' } },
-- }
---------------------------------------------------------------------
local function copy(v)
    if type(v) ~= 'table' then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end

Config.ChannelsFromConfig = copy(Config.Channels)
Config.RadioModelsFromConfig = copy(Config.RadioModels or {})
Config.JobPresets = Config.JobPresets or {}
Config.JobPresetsFromConfig = copy(Config.JobPresets)

Config.ModelNames = { px6 = 'PX-6 (black, full keypad)', xg200 = 'XG-200 (yellow)', px8 = 'PX-8 XE (green)' }

-- channel key in saved edits <-> channel number
function Config.ChannelKey(ch) return Config.FormatChannel(ch) end

local function list(v)
    if type(v) ~= 'table' then return nil end
    local out = {}
    for _, x in ipairs(v) do
        if type(x) == 'string' and x ~= '' then out[#out + 1] = x end
    end
    return #out > 0 and out or nil
end

function Config.ApplyBuilder(b)
    b = type(b) == 'table' and b or {}

    -- channels: rebuild in place
    for k in pairs(Config.Channels) do Config.Channels[k] = nil end
    for ch, c in pairs(Config.ChannelsFromConfig) do Config.Channels[ch] = copy(c) end
    for key, e in pairs(type(b.channels) == 'table' and b.channels or {}) do
        local ch = Config.NormalizeChannel(tonumber(key))
        if ch and type(e) == 'table' then
            if e.deleted then
                Config.Channels[ch] = nil
            else
                Config.Channels[ch] = {
                    label = type(e.label) == 'string' and e.label ~= '' and e.label or nil,
                    jobs = list(e.jobs),
                    scan = list(e.scan),
                    encrypted = e.encrypted == true or nil,
                    blips = e.blips == true or nil,
                    ignoreTowers = e.ignoreTowers == true or nil,
                    edited = true,
                }
            end
        end
    end

    -- radio model per job
    local m = type(b.models) == 'table' and b.models or {}
    Config.RadioModels = {
        Default = m.Default or Config.RadioModelsFromConfig.Default or 'px6',
        Jobs = copy(Config.RadioModelsFromConfig.Jobs or {}),
    }
    for job, model in pairs(type(m.Jobs) == 'table' and m.Jobs or {}) do
        if model ~= 'config' then Config.RadioModels.Jobs[job] = model end -- 'config' keeps the config.lua choice
    end

    -- default presets per job
    Config.JobPresets = copy(Config.JobPresetsFromConfig)
    for job, p in pairs(type(b.jobPresets) == 'table' and b.jobPresets or {}) do
        if type(p) == 'table' and next(p) then
            local out = {}
            for slot, ch in pairs(p) do
                local s, c = tonumber(slot), Config.NormalizeChannel(ch)
                if s and s >= 1 and s <= 9 and c then out[math.tointeger(s)] = c end
            end
            Config.JobPresets[job] = next(out) and out or nil
        else
            Config.JobPresets[job] = nil
        end
    end
end

-- Default presets for a Qbox job (job name first, then its type), or nil
function Config.PresetsForJob(job)
    if not job then return nil end
    return Config.JobPresets[job.name] or (job.type and Config.JobPresets[job.type]) or nil
end

Config.ApplyBuilder(GlobalState.blazeRadioBuilder)
AddStateBagChangeHandler('blazeRadioBuilder', 'global', function(_, _, value)
    Config.ApplyBuilder(value)
    TriggerEvent('blaze_radio:channelsChanged')
end)
