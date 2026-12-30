Config = {}

-- Check GitHub for a newer release when the server starts (needs 'repository' in fxmanifest.lua)
Config.VersionCheck = true

-- Logs: ox_lib logger, Discord and/or console. Discord needs the webhook in server.cfg (never in this file):
--   set blaze_radio_webhook "https://discord.com/api/webhooks/..."
Config.Logs = {
    enabled = true,
    oxLogger = true,
    console = false,
    -- 'auto' = on as soon as the webhook convar is set in server.cfg (true = always on, false = off)
    discord = { enabled = 'auto', convar = 'blaze_radio_webhook', name = 'Blaze Radio', intervalSeconds = 3 },
    -- turn single events off with false. channel = every channel join (busy on big servers)
    events = { channel = true, nickname = true, emergency = true, repeater = true, jammer = true, tower = true, battery = true, test = true },
}

-- ox_inventory item that powers the radio
Config.Item = 'radio'

-- Default key to open the handheld (players can rebind it in GTA settings > Key Bindings > FiveM)
Config.OpenKey = 'F10'

-- Channel range. Decimals are allowed (3.5). Channels are rounded to this many decimal places.
Config.MinChannel = 1
Config.MaxChannel = 999 -- keep it above your highest channel (the default plan uses 911-921)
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

-- Radio list: the member box outside the radio (channel, who is on it, who is talking).
-- false = nobody sees it, and MENU > Radio list and /radiohud are turned off with it.
-- true = shown, and each player can still hide theirs with MENU > Settings > Radio list or /radiohud.
Config.RadioList = true

-- Radio list: most member rows before "+N more"
Config.MaxHudRows = 10

-- Click sound volume for the handheld keys (0.0 - 1.0)
Config.ClickVolume = 0.15

-- Handheld size on screen at 1080p (1.0 = about 480 x 1260 px). It scales with screen height.
Config.RadioScale = 0.62 -- players can still resize it with MENU > Move / resize


-- Power-on screen (logo, loading bar, self test) when the radio joins a channel from off
Config.Boot = {
    Enabled = true,
    Sound = true, -- short two-tone chirp, at twice Config.ClickVolume
}

-- Battery: drains while the radio is on a channel (faster while you talk). At 0 the radio shuts off until you swap
-- in a spare (Item) or charge it in a vehicle. Saved per character on the player's PC. Enabled = false turns it all off.
Config.Battery = {
    Enabled = true,
    Item = 'radio_battery',  -- spare battery (ox_inventory item, used from the inventory)
    DrainOn = 0.6,           -- % per minute while on a channel (about 2 h 45 min from full)
    DrainTalk = 3.0,         -- extra % per minute while transmitting
    Low = 15,                -- low-battery warning at this %
    Critical = 5,            -- warning beep every minute below this %
    SwapTime = 4000,         -- ms to swap the battery
    Charge = {
        Enabled = true,
        Rate = 4.0,          -- % per minute
        Classes = { 18 },    -- vehicle classes with a charger (18 = emergency). Engine must be running
        Models = {},         -- extra spawn codes with a charger, e.g. { 'polterm', 'fdcmd' }
        AnyVehicle = false,  -- true = every vehicle charges
    },
}

-- Emergency button (the orange key on top): alerts everyone on your channel with your call sign and location
Config.Emergency = {
    Enabled = true,
    Cooldown = 30,  -- seconds between presses per player
    Duration = 60,  -- seconds the alert stays on screens and the map
    Tone = true,    -- alert tone on the radios that get it
    Blip = { sprite = 161, colour = 1, scale = 1.3 },
}

-- Man down: when a player on a channel goes down (dead or last stand: Blaze Medical, qbx_medical or plain GTA),
-- the radio counts down and then sends an emergency by itself. The player can cancel during the countdown.
Config.ManDown = {
    Enabled = true,
    Jobs = { 'leo', 'ems', 'firefighter' }, -- job names or Qbox types; nil = everyone
    Delay = 15,        -- seconds of countdown before the alert goes out
    CancelKey = 38,    -- E (GTA control id)
}

-- Talkaround: with no tower signal (not jammed), radios still reach each other directly within Range metres
-- on the same channel, with static. Off = no signal means no radio, as before.
Config.Talkaround = {
    Enabled = true,
    Range = 400,
}

-- Unit locations: members of a channel with blips = true (Config.Channels) see each other on the map
Config.UnitBlips = {
    Enabled = true,
    Interval = 3,      -- seconds between updates
    Sprite = 1,
    Colour = 3,        -- light blue
    Scale = 0.8,
}

-- Radio tones (played by the handheld only, at Volume)
Config.Tones = {
    TalkPermit = true, -- short beep when you key up
    Busy = true,       -- "bonk" when you key up while someone else is talking
    EndOfTransmission = true, -- short chirp when someone else lets go of push-to-talk
    Volume = 0.25,
    -- pma-voice plays its own mic clicks on push-to-talk, on top of the tones above (you hear two sounds).
    -- false = mute pma-voice's clicks (sets voice_onClickVolume and voice_offClickVolume to 0), true = leave them alone.
    -- Restart the server after changing this.
    PmaVoiceClicks = false,
}

-- Talking animation while you hold push-to-talk (replaces pma-voice's own animation).
-- Which styles a player can pick (/radioanim or MENU > Talk style), best first:
--   1. Paid: Pazeee's New Radio Emote Pack (resource Pazeee_NewRadioEmotes) when it is started  -> Config.PazeeeStyles
--   2. Free: any free pack that streams its animation (e.g. ultra@walkie_talkie, which scully_emotemenu
--      and rpemotes include) -> Config.FreeStyles entries with a dict that exists
--   3. Always: GTA's own animations (Config.FreeStyles 'gta_*'), nothing to install
-- A style whose pack is not running is hidden, and players who picked it get the best default instead.
-- Signal finder (/radiosignal or MENU > Signal finder): like a metal detector. The radio beeps faster and
-- higher the stronger the signal, a meter shows strength and which way the tower is, and your character
-- holds the radio out and sweeps it side to side while standing still. Off = /radiosignal shows a text report.
Config.SignalFinder = {
    Enabled = true,
    Beeps = true,
    Sweep = true,            -- hold the radio out and sweep side to side
    SweepAngle = 30,         -- degrees each way
    SweepTime = 1400,        -- ms per sweep
    Interval = 250,          -- ms between readings
    Timeout = 120,           -- seconds before it turns itself off
    Pazeee = true,           -- use Pazeee's "bad signal" style (radio held up) when it's running
    PazeeeStyle = 'pradioi',
    -- Coverage circles on the map while the finder is on (every tower, repeater and placed tower; jammers stay hidden)
    MapCircles = {
        Enabled = true,
        Colour = 3,          -- light blue: towers in range of nothing special
        LinkedColour = 2,    -- green: the tower you're linked to
        Alpha = 70,          -- circle fill (0-255)
        Sprite = 1, Scale = 0.6, -- small marker at each tower, named on the map
    },
    -- GTA fallback: arm out, holding the radio up in front
    Fallback = {
        dict = 'amb@world_human_tourist_mobile@male@base', anim = 'base',
        prop = 'prop_cs_hand_radio', bone = 28422,
        pos = vec3(0.0, 0.0, 0.0), rot = vec3(0.0, 0.0, 0.0),
    },
}

-- Holding the radio: while the handheld is open, your character holds the GTA radio prop and looks at it,
-- so other players can see you're using or setting up your radio. It pauses while you talk.
Config.HoldAnim = {
    Enabled = true,
    dict = 'cellphone@', anim = 'cellphone_text_read_base', -- hold in front and look down at it
    prop = 'prop_cs_hand_radio', bone = 28422,               -- right hand
    pos = vec3(0.0, 0.0, 0.0), rot = vec3(0.0, 0.0, 0.0),   -- nudge the prop in the hand if needed
}

Config.TalkAnim = {
    Enabled = true,
    Pazeee = true,           -- use Pazeee_NewRadioEmotes if it is running
    Default = 'pradioa',     -- default with the paid pack running (players who never picked a style)
    FreeDefault = 'walkie',  -- default without it (falls back to 'gta_mouth' if the free walkie animation is missing)
    WeakSignal = 'pradioi',  -- Pazeee style played instead while your signal is weak (1 bar or less). false = off
    FreeWeakSignal = 'gta_up', -- the same without the paid pack. false = off
    -- Last resort if no style above can play: hold the GTA radio prop up to the mouth
    Fallback = {
        dict = 'cellphone@', anim = 'cellphone_text_read_base',
        prop = 'prop_cs_hand_radio', bone = 28422,
        pos = vec3(0.0, 0.0, 0.0), rot = vec3(0.0, 0.0, 0.0),
    },
}

-- Free talk styles (dict, clip, label, prop bone + placement or nil for no prop). Shown only when the
-- animation exists in the game, so a pack style appears by itself once a resource streams it.
Config.FreeStyles = {
    { id = 'walkie',       label = 'Walkie-talkie (free pack)', dict = 'ultra@walkie_talkie', clip = 'walkie_talkie', bone = 18905, pos = vec3(0.14, 0.03, 0.03), rot = vec3(-105.877, -10.9432, -33.7212) },
    { id = 'gta_mouth',    label = 'GTA: handheld to mouth',    dict = 'cellphone@', clip = 'cellphone_text_read_base', bone = 28422, pos = vec3(0.0, 0.0, 0.0), rot = vec3(0.0, 0.0, 0.0) },
    { id = 'gta_ear',      label = 'GTA: handheld to ear',      dict = 'cellphone@', clip = 'cellphone_call_listen_base', bone = 28422, pos = vec3(0.0, 0.0, 0.0), rot = vec3(0.0, 0.0, 0.0) },
    { id = 'gta_shoulder', label = 'GTA: shoulder radio',       dict = 'random@arrests', clip = 'generic_radio_chatter' },
    -- not in the picker: played automatically (TalkAnim.FreeWeakSignal)
    { id = 'gta_up',       label = 'GTA: radio held up',        hidden = true, dict = 'amb@world_human_tourist_mobile@male@base', clip = 'base', bone = 28422, pos = vec3(0.0, 0.0, 0.0), rot = vec3(0.0, 0.0, 0.0) },
}

-- Pazeee_NewRadioEmotes styles, the paid pack (dict, clip, label, prop bone + placement or nil for no prop)
Config.PazeeeStyles = {
    { id = 'pradioa', label = 'Handheld, right front', dict = 'pazeee@radioa@animations', clip = 'pazeee@radioa@clip', bone = 57005, pos = vec3(0.160, 0.060, -0.010), rot = vec3(-119.52, -157.824, 46.041) },
    { id = 'pradiob', label = 'Handheld, left front', dict = 'pazeee@radiob@animations', clip = 'pazeee@radiob@clip', bone = 18905, pos = vec3(0.141, 0.066, 0.0110), rot = vec3(-120.8, -33.752, -32.259) },
    { id = 'pradioc', label = 'Handheld, right side', dict = 'pazeee@radioc@animations', clip = 'pazeee@radioc@clip', bone = 57005, pos = vec3(0.160, 0.060, 0.0), rot = vec3(-119.52, -157.824, 46.041) },
    { id = 'pradiod', label = 'Handheld, left side', dict = 'pazeee@radiod@animations', clip = 'pazeee@radiod@clip', bone = 18905, pos = vec3(0.154, 0.067, 0.010), rot = vec3(-120.8, -33.752, -32.259) },
    { id = 'pradioe', label = 'Handheld, right cover', dict = 'pazeee@radioe@animations', clip = 'pazeee@radioe@clip', bone = 57005, pos = vec3(0.160, 0.060, 0.0), rot = vec3(-119.52, -157.824, 46.041) },
    { id = 'pradiof', label = 'Handheld, left cover', dict = 'pazeee@radiof@animations', clip = 'pazeee@radiof@clip', bone = 18905, pos = vec3(0.154, 0.067, 0.010), rot = vec3(-120.8, -33.752, -32.259) },
    { id = 'pradiop', label = 'Handheld, float left', dict = 'pazeee@radiop@animations', clip = 'pazeee@radiop@clip', bone = 60309, pos = vec3(0.120, 0.050, 0.190), rot = vec3(-59.618, -30.381, -72.701) },
    { id = 'pradiog', label = 'Shoulder mic, right', dict = 'pazeee@radiog@animations', clip = 'pazeee@radiog@clip' },
    { id = 'pradioh', label = 'Shoulder mic, left', dict = 'pazeee@radioh@animations', clip = 'pazeee@radioh@clip' },
    { id = 'pradiok', label = 'Chest mic, right', dict = 'pazeee@radiok@animations', clip = 'pazeee@radiok@clip' },
    { id = 'pradiol', label = 'Chest mic, left', dict = 'pazeee@radiol@animations', clip = 'pazeee@radiol@clip' },
    { id = 'pradiom', label = 'Earpiece, right', dict = 'pazeee@radiom@animations', clip = 'pazeee@radiom@clip' },
    { id = 'pradion', label = 'Earpiece, left', dict = 'pazeee@radion@animations', clip = 'pazeee@radion@clip' },
    { id = 'pradioo', label = 'Watch, left', dict = 'pazeee@radioo@animations', clip = 'pazeee@radioo@clip' },
    -- not in the picker: played automatically (TalkAnim.WeakSignal)
    { id = 'pradioi', label = 'Handheld, bad signal', hidden = true, dict = 'pazeee@radioi@animations', clip = 'pazeee@radioi@clip', bone = 57005, pos = vec3(0.160, 0.060, 0.0), rot = vec3(-119.52, -157.824, 46.041) },
    { id = 'pradioj', label = 'Handheld, broken', hidden = true, dict = 'pazeee@radioj@animations', clip = 'pazeee@radioj@clip', bone = 57005, pos = vec3(0.160, 0.060, 0.0), rot = vec3(-119.52, -157.824, 46.041) },
}

-- Agency shown on the radio's screen (zone line), by job name (or Qbox job type).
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
    Coordinates are close but not exact: stand at a spot and use /radiosignal info to check or fine-tune.
    Ranges are kept small on purpose: towns and the city have signal, the roads and wilderness between them
    have weak spots and dead zones (talkaround still works radio to radio).
]]
Config.Towers = {
    { label = 'Maze Bank Tower',               short = 'MAZE BANK',  coords = vec3(-75.0, -818.0, 326.0),   range = 1700.0 },
    { label = 'Port of Los Santos',            short = 'PORT LS',    coords = vec3(900.0, -2950.0, 40.0),   range = 900.0 },
    { label = 'LSIA Control Tower',            short = 'LSIA',       coords = vec3(-1000.0, -2410.0, 14.0), range = 1100.0 },
    { label = 'Galileo Observatory',           short = 'GALILEO',    coords = vec3(-438.0, 1076.0, 352.0),  range = 1100.0 },
    { label = 'Palmer-Taylor Power Station',   short = 'PALMER-TAY', coords = vec3(2700.0, 1600.0, 24.0),   range = 1000.0 },
    { label = 'Senora Desert Satellite Array', short = 'SAT ARRAY',  coords = vec3(2050.0, 2950.0, 47.0),   range = 1300.0 },
    { label = 'Fort Zancudo',                  short = 'ZANCUDO',    coords = vec3(-2360.0, 3250.0, 92.0),  range = 1100.0 },
    { label = 'Mount Chiliad',                 short = 'CHILIAD',    coords = vec3(501.0, 5604.0, 797.0),   range = 1800.0 },
    { label = 'Mount Gordo',                   short = 'MT GORDO',   coords = vec3(2877.0, 5911.0, 369.0),  range = 1100.0 },
}

--[[
    Mobile repeaters: command vehicles that act as a tower while parked.
    Deploy with ox_target on the vehicle or /repeater (driver seat). Shuts off if the vehicle
    moves more than MoveLimit meters, its engine stops, or it's deleted.
    Put your command vehicles' spawn codes in Models.
]]
Config.Repeaters = {
    Enabled = true,
    Models = { 'fdcmd', 'mocpack2', 'polterm', 'polterm2', 'fireterm', 'emstermis' },
    Jobs = { 'leo', 'ems', 'firefighter' }, -- job names or Qbox job types; must be on duty (Config.RequireOnDuty)
    Range = 800.0,        -- meters, like a tower
    DeployTime = 6000,    -- ms progress bar to raise the mast
    MoveLimit = 15.0,     -- meters the vehicle can move before the repeater drops
    MaxPerPlayer = 1,
}

--[[
    Jammers: the ox_inventory item Config.Jammers.Item places a jammer prop on the ground.
    Radios inside Radius get no signal (screen shows JAMMED), even on DIRECT (ignoreTowers) channels
    unless JamDirect = false. Radios just outside it (Radius .. Radius + Fringe) get heavy static.
    The owner can pick it up (item back); the jobs in DisableJobs can disable it (destroyed).
]]
Config.Jammers = {
    Enabled = true,
    Item = 'radio_jammer',
    Model = 'ch_prop_ch_mobile_jammer_01x',
    Radius = 75.0,
    Fringe = 40.0,
    Battery = 600,        -- seconds before it dies (the dead jammer stays until picked up or disabled)
    PlaceTime = 4000,     -- ms progress bar
    MaxPerPlayer = 1,
    JamDirect = true,
    DisableJobs = { 'leo' },
    DisableTime = 5000,
}

--[[
    Placed towers: admins place GTA props as towers with /radiotowers. They're saved in the
    blaze_radio_towers table and work like Config.Towers. Any GTA model name works; these show in the picker.
]]
--[[
    Tower sabotage: civilians with the item use ox_target on a tower (placed tower props, or the access spot of a
    built-in tower), pass a skill check and take it offline for everyone. Radios linked to it lose that tower
    (other towers in range, repeaters and talkaround still work). Admins can set each built-in tower's access spot
    in game (/radiotowers > Built-in towers > a tower > Set access spot here).
]]
Config.Sabotage = {
    Enabled = true,
    Item = 'tower_toolkit',          -- needed to sabotage (add it to ox_inventory)
    RemoveItem = true,               -- used up when the sabotage works
    BlockedJobs = { 'leo', 'ems', 'firefighter' }, -- these can't sabotage (job names or Qbox types)
    Duration = 600,                  -- seconds the tower is down
    Cooldown = 1800,                 -- seconds after it comes back before it can be hit again
    PlayerCooldown = 900,            -- seconds between sabotages by the same player
    Time = 12000,                    -- ms of cutting after the panel is beaten
    -- Panel bypass mini-game (the server makes the puzzle and checks every answer)
    --   1: crack the access code: every digit different, ● = right digit right spot, ○ = right digit wrong spot
    --   2: reroute the feed: turn wire pieces so the tower feed reaches the dummy load
    Puzzle = {
        Enabled = true,              -- false = the old ox_lib skill check (SkillCheck / SkillKeys below)
        CodeLength = 4,              -- digits (3-6)
        CodeTries = 7,
        CodeTime = 90,               -- seconds for the code
        GridSize = 5,                -- 4-7 pieces across
        GridTime = 45,               -- seconds for the wiring
        Decoys = 35,                 -- % of spare pieces that are T-pieces (more = harder)
        FailCooldown = 300,          -- seconds a failed or abandoned attempt locks the player out
        FailAlarm = true,            -- failing (not backing off) trips the tamper alarm for AlertJobs
    },
    SkillCheck = { 'easy', 'medium', 'medium', 'hard' }, -- only when Puzzle.Enabled = false
    SkillKeys = { 'w', 'a', 's', 'd' },
    TargetDistance = 2.5,
    AlertJobs = { 'leo' },           -- get an alert and a blip when a tower goes down (nil = nobody)
    AlertBlip = { sprite = 459, colour = 1, scale = 1.1, seconds = 120 },
    RepairJobs = { 'leo', 'mechanic' }, -- can bring a sabotaged tower back early on the spot (admins always can)
    RepairTime = 15000,
}

-- In-game channel builder (/radiochannels): add, edit and remove channels, who can join or scan them,
-- default presets per job and which radio each job carries. Saved in the database; config.lua stays as is.
Config.Builder = {
    Admin = 'group.admin',   -- ace that may use /radiochannels
}

-- Default presets (keypad 1-9) per job name or Qbox type, for players who haven't saved their own.
-- Easier to set in game with /radiochannels > Default presets.
Config.JobPresets = {
    -- police = { [1] = 911, [2] = 912, [3] = 916 },
}

-- Screen style for players who haven't picked one (MENU > Settings > Style): 'cards' or 'classic'
Config.ScreenStyle = 'cards'

-- Radio case: 'black' or 'lime' (TX-9 touch radio), 'rugged' (RG-4: colour screen, d-pad and call keys)
-- or 'county' (LC-2: green two-line LCD). Each case has its own screen. Players can change theirs in MENU > Settings > Case;
-- until they do, they get their job's colour (job name or Qbox type), otherwise Default.
Config.CaseColor = {
    Default = 'black',
    Jobs = { ems = 'lime' }, -- fire + EMS (ambulance, firefighter)
}

-- Base stations: desk radios placed in stations with /radiochannels > Base stations (admins).
-- Use one with ox_target: no handheld or battery needed, always full signal (wired to the network).
-- Walk away and you drop back to your handheld's channel.
Config.Stations = {
    Enabled = true,
    UseDistance = 2.0,      -- ox_target distance
    StayDistance = 3.5,     -- walk further than this from the desk and you leave the console
    DrawDistance = 150.0,   -- desk props spawn for players within this distance
    DefaultJobs = { 'leo', 'ems', 'firefighter' }, -- preselected when placing a new one
    Speaker = {
        Enabled = true,     -- people near the desk hear its channel quietly, no radio needed
        Range = 8.0,        -- meters
        Volume = 0.35,      -- 0.0 - 1.0 at the desk, fades out toward Range
    },
    Antenna = {
        Enabled = true,     -- each base station is a small tower, so the station and its lot have coverage
        Range = 500.0,      -- default for new base stations (change per station in game)
    },
    Charge = {
        Enabled = true,     -- standing near a base station charges your handheld (like a charging rack)
        Range = 4.0,
        Rate = 6.0,         -- % per minute
    },
    -- Desk props to pick from (missing models are hidden; "Other GTA model..." takes any name)
    Props = {
        { model = 'prop_police_radio_main',    label = 'Police desk radio' },
        { model = 'prop_police_radio_handset', label = 'Desk radio handset' },
        { model = 'prop_cs_hand_radio',        label = 'Handheld on a charger' },
        { model = 'prop_ld_monitor_01',        label = 'Monitor' },
        { model = 'prop_monitor_01a',          label = 'Monitor (old)' },
        { model = 'prop_laptop_lester2',       label = 'Laptop' },
    },
}

Config.TowerPlacement = {
    Enabled = true,
    Admin = 'group.admin',   -- ace that may use /radiotowers
    DefaultRange = 1000.0,   -- for a model typed by hand (not in Props)
    DrawDistance = 600.0,    -- props spawn for players within this distance
    -- range = how far each prop reaches (meters), the starting value when you place it (you can still change it).
    -- Bigger hardware reaches further: big lattice masts and dishes > cell / radio masts > rooftop masts > small aerials.
    -- (The built-in landmark towers in Config.Towers reach 2000-4500 m.)
    Props = {
        { model = 'prop_mast_01',            label = 'Lattice mast',             range = 3000 },
        { model = 'prop_satdish_l_01',       label = 'Satellite dish (large)',   range = 3000 },
        { model = 'prop_satdish_l_02',       label = 'Satellite dish (large) 2', range = 3000 },
        { model = 'prop_mobile_mast_1',      label = 'Cell mast (tall)',         range = 2500 },
        { model = 'prop_radiomast01',        label = 'Radio mast',               range = 2000 },
        { model = 'prop_radiomast02',        label = 'Radio mast 2',             range = 2000 },
        { model = 'prop_air_mast_01',        label = 'Airport mast',             range = 1800 },
        { model = 'prop_air_mast_02',        label = 'Airport mast 2',           range = 1800 },
        { model = 'prop_mobile_mast_2',      label = 'Cell mast (short)',        range = 1500 },
        { model = 'ba_prop_battle_mast_01a', label = 'Rooftop mast',             range = 1200 },
        { model = 'bkr_prop_mast_01a',       label = 'Small mast',               range = 800 },
        { model = 'prop_aerial_01a',         label = 'Rooftop aerial A',         range = 600 },
        { model = 'prop_aerial_01b',         label = 'Rooftop aerial B',         range = 600 },
        { model = 'prop_aerial_01c',         label = 'Rooftop aerial C',         range = 600 },
        { model = 'prop_aerial_01d',         label = 'Rooftop aerial D',         range = 600 },
    },
}

--[[
    Scan: the radio listens to the channels in your presets (keypad 1-9) while you stay on your own channel.
    When someone talks on a scanned channel you hear them with the radio effect; your push-to-talk always
    goes to your own channel. Toggle with MENU > Scan or /radioscan.
    Locked channels can only be scanned by jobs allowed on them, or by jobs in that channel's scan list.
]]
Config.Scan = {
    Enabled = true,
    Volume = 0.8,  -- scanned audio relative to your radio volume (0.0 - 1.0)
}

--[[
    Listed channels. Anything not listed is open to everyone and shows as "CH <number>".
      label     = name on the HUD and screen
      jobs      = job names (or Qbox job types, e.g. 'leo', 'ems') allowed on it. Leave out for an open channel.
      encrypted = shows "Encrypted" and a lock icon on the HUD
      ignoreTowers = true makes a channel work anywhere (no signal checks, no static)
      scan      = extra jobs (names or types) that may LISTEN to this channel with scan mode, but not join it
      blips     = true shows the channel's members to each other on the map (Config.UnitBlips)
]]
Config.Channels = {
    -- 'leo' = police jobs (police, bcso, sasp), 'ems' = EMS and fire (ambulance, firefighter): Qbox job types
    [911] = { label = 'Dispatch',         jobs = { 'leo', 'ems' }, encrypted = true, blips = true },
    [912] = { label = 'Police Ops 1',     jobs = { 'leo' },        encrypted = true, blips = true, scan = { 'ems' } },
    [913] = { label = 'Police Ops 2',     jobs = { 'leo' },        encrypted = true, blips = true },
    [914] = { label = 'EMS Ops 1',        jobs = { 'ems' },        encrypted = true, blips = true, scan = { 'leo' } },
    [915] = { label = 'EMS Ops 2',        jobs = { 'ems' },        encrypted = true, blips = true },
    [916] = { label = 'Joint Operations', jobs = { 'leo', 'ems' }, encrypted = true, blips = true },
    [917] = { label = 'TAC 1',            jobs = { 'leo' },        encrypted = true, blips = true },
    [918] = { label = 'TAC 2',            jobs = { 'leo' },        encrypted = true, blips = true },
    [919] = { label = 'Command',          jobs = { 'leo', 'ems' }, encrypted = true, blips = true },
    [920] = { label = 'Police Training',  jobs = { 'leo' },        encrypted = true },
    [921] = { label = 'EMS Training',     jobs = { 'ems' },        encrypted = true },
    [10]  = { label = 'Tow / Mech',       jobs = { 'mechanic', 'tow' } },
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

-- True if a Qbox job matches any name/type in list (and is on duty when Config.RequireOnDuty)
function Config.JobInList(job, list)
    if not job or not list then return false end
    if Config.RequireOnDuty and not job.onduty then return false end
    for i = 1, #list do
        if job.name == list[i] or (job.type and job.type == list[i]) then return true end
    end
    return false
end

-- Can this job listen to ch with scan mode? (open channels: anyone)
function Config.CanScan(ch, job)
    if Config.JobAllowed(ch, job) then return true end
    local cfg = Config.Channels[ch]
    return cfg ~= nil and cfg.scan ~= nil and Config.JobInList(job, cfg.scan)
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
