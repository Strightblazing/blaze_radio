Config = {}

-- ox_inventory item that powers the radio
Config.Item = 'radio'

-- Default key to open the handheld (players can rebind it in GTA settings > Key Bindings > FiveM)
Config.OpenKey = 'F10'

-- Channel range. Decimals are allowed (3.5). Channels are rounded to this many decimal places.
Config.MinChannel = 1
Config.MaxChannel = 500
Config.ChannelDecimals = 2

-- Locked channels need the player to be on duty (true) or only have the job (false)
Config.RequireOnDuty = true

-- Default volume (0-10) for players who never changed it
Config.DefaultVolume = 7

-- Nicknames
Config.NicknameMaxLength = 24
Config.NicknameCooldown = 5 -- seconds between changes
-- Words that are not allowed anywhere in a nickname (case-insensitive)
Config.BlockedWords = {
    'nigger', 'nigga', 'faggot', 'retard', 'admin', 'staff',
}

-- HUD: most member rows before "+N more"
Config.MaxHudRows = 10

-- Click sound volume for the handheld keys (0.0 - 1.0)
Config.ClickVolume = 0.15

-- Handheld size on screen at 1080p (1.0 = 372 x 1170 px design size). It scales with screen height.
Config.RadioScale = 0.5

-- Agency printed on the radio's asset tag, by job name (or Qbox job type). Anyone else gets a personal radio tag.
Config.AgencyTags = {
    police = 'LSPD',
    bcso = 'BCSO',
    sasp = 'SASP',
    ambulance = 'LSMD',
    firefighter = 'LSFD',
}

--[[
    Signal coverage. Your radio links through the nearest repeater tower.
    Far from every tower = weak signal (static, choppy audio). Out of range = no signal (can't talk or hear).
]]
Config.Signal = {
    Enabled = true,
    Interval = 1000,          -- ms between signal checks while the radio is on (not a fast loop)
    DisableBit = 64,          -- pma-voice disableRadio bit we use for "no signal" (change if another script uses 64)
    InteriorPenalty = 0.30,   -- inside buildings / tunnels / basements (GTA interiors)
    VehicleBoost = 1.15,      -- range multiplier in any vehicle (roof antenna)
    EmergencyBoost = 1.40,    -- range multiplier in emergency vehicles (vehicle-mounted radio)
    -- Strength (0-1) needed for 4, 3 and 2 bars. Anything above 0 is 1 bar, 0 is no signal.
    Bars = { 0.55, 0.30, 0.12 },
    -- Static loudness by the weaker of your bars and the talker's bars (0 = none)
    Static = { [1] = 1.0, [2] = 0.45, [3] = 0.0, [4] = 0.0 },
    StaticVolume = 0.30,      -- overall static volume (0.0 - 1.0), also follows radio volume
    Notify = true,            -- lib.notify on "No signal" / "Signal restored"
}

--[[
    Repeater towers at lore spots on the GTA V map. range is in meters (flat distance).
    Coordinates are close but not exact: stand at a spot and use /radiosignal to check or fine-tune.
]]
Config.Towers = {
    { label = 'Maze Bank Tower',               short = 'MAZE BANK',  coords = vec3(-75.0, -818.0, 326.0),   range = 3200.0 },
    { label = 'LSIA Control Tower',            short = 'LSIA',       coords = vec3(-1000.0, -2410.0, 14.0), range = 2000.0 },
    { label = 'Galileo Observatory',           short = 'GALILEO',    coords = vec3(-438.0, 1076.0, 352.0),  range = 2700.0 },
    { label = 'Palmer-Taylor Power Station',   short = 'PALMER-TAY', coords = vec3(2700.0, 1600.0, 24.0),   range = 2800.0 },
    { label = 'Senora Desert Satellite Array', short = 'SAT ARRAY',  coords = vec3(2050.0, 2950.0, 47.0),   range = 3500.0 },
    { label = 'Fort Zancudo',                  short = 'ZANCUDO',    coords = vec3(-2360.0, 3250.0, 92.0),  range = 2600.0 },
    { label = 'Mount Chiliad',                 short = 'CHILIAD',    coords = vec3(501.0, 5604.0, 797.0),   range = 4500.0 },
    { label = 'Mount Gordo',                   short = 'MT GORDO',   coords = vec3(2877.0, 5911.0, 369.0),  range = 3000.0 },
}

--[[
    Listed channels. Anything not listed is open to everyone and shows as "CH <number>".
      label     = name on the HUD and screen
      jobs      = job names (or Qbox job types, e.g. 'leo', 'ems') allowed on it. Leave out for an open channel.
      encrypted = shows "Encrypted" and a lock icon on the HUD
      ignoreTowers = true makes a channel work anywhere (no signal checks, no static)
]]
Config.Channels = {
    [1]   = { label = 'LEO Dispatch',  jobs = { 'police', 'bcso', 'sasp' },      encrypted = true },
    [2]   = { label = 'LEO Tac 1',     jobs = { 'police', 'bcso', 'sasp' },      encrypted = true },
    [3]   = { label = 'Fire Ops 1',    jobs = { 'firefighter', 'ambulance' },    encrypted = true },
    [3.5] = { label = 'Fire Ops 2',    jobs = { 'firefighter', 'ambulance' },    encrypted = true },
    [4]   = { label = 'EMS Dispatch',  jobs = { 'ambulance', 'firefighter' },    encrypted = true },
    [5]   = { label = 'Interop',       jobs = { 'leo', 'ems' },                  encrypted = true },
    [10]  = { label = 'Tow / Mech',    jobs = { 'mechanic', 'tow' } },
    [20]  = { label = 'Public Simplex' },
}

-- Rounds a raw channel to a valid channel number, or nil if it is out of range
function Config.NormalizeChannel(value)
    local n = tonumber(value)
    if not n or n ~= n then return nil end
    local mult = 10 ^ Config.ChannelDecimals
    n = math.floor(n * mult + 0.5) / mult
    if n < Config.MinChannel or n > Config.MaxChannel then return nil end
    if n == math.floor(n) then n = math.tointeger(n) or n end
    return n
end

function Config.FormatChannel(ch)
    if not ch then return '' end
    if ch == math.floor(ch) then return ('%d'):format(ch) end
    return (('%.' .. Config.ChannelDecimals .. 'f'):format(ch):gsub('0+$', ''))
end

function Config.GetChannel(ch)
    return Config.Channels[ch]
end

function Config.ChannelLabel(ch)
    local cfg = Config.Channels[ch]
    return cfg and cfg.label or ('CH ' .. Config.FormatChannel(ch))
end

function Config.IsLocked(ch)
    local cfg = Config.Channels[ch]
    return cfg ~= nil and cfg.jobs ~= nil and #cfg.jobs > 0
end

-- job = Qbox PlayerData.job
function Config.JobAllowed(ch, job)
    local cfg = Config.Channels[ch]
    if not cfg or not cfg.jobs or #cfg.jobs == 0 then return true end
    if not job then return false end
    if Config.RequireOnDuty and not job.onduty then return false end
    for i = 1, #cfg.jobs do
        local allowed = cfg.jobs[i]
        if job.name == allowed or (job.type and job.type == allowed) then
            return true
        end
    end
    return false
end
