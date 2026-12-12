-- Startup banner + version check (same as Blaze Medical, Blaze Pager, Blaze Fuel, Blaze Mechanic and Blaze Boss Menu).
-- The check reads 'repository' from fxmanifest.lua ('owner/name' on GitHub) and compares this version with
-- the latest GitHub release. Turn it off with Config.VersionCheck = false.
local RES = GetCurrentResourceName()
local VERSION = GetResourceMetadata(RES, 'version', 0) or '0.0.0'
local REPO = GetResourceMetadata(RES, 'repository', 0)

local DISCORD = 'https://discord.gg/u6b6nCDJMa' -- Blaze Scriptworks: support and updates

local TAGLINES = {
    'Radios on channel.', 'Batteries charged.', 'Towers up.', 'Squelch set.', 'Antennas tight.',
    'Keys loaded.', 'Repeaters standing by.', 'Ready for traffic.',
}

-- '1.2.10' vs '1.2.9' -> 1 / 0 / -1 (a leading 'v' is ignored)
local function compare(a, b)
    local function parts(v)
        local t = {}
        for n in tostring(v):gsub('^v', ''):gmatch('%d+') do t[#t + 1] = tonumber(n) end
        return t
    end
    local x, y = parts(a), parts(b)
    for i = 1, math.max(#x, #y) do
        local p, q = x[i] or 0, y[i] or 0
        if p ~= q then return p > q and 1 or -1 end
    end
    return 0
end

local WIDTH = 58
-- one boxed line: pads to WIDTH, ignoring colour codes (^1 etc) and counting characters, not bytes
local function boxed(text)
    local visible = text:gsub('%^%d', '')
    local len = (utf8 and utf8.len(visible)) or #visible
    return '^3|^7' .. text .. (' '):rep(math.max(0, WIDTH - len)) .. '^3|^7'
end

-- Blaze Scriptworks logo as console art (^1 red, ^3 gold, ^7 white). Plain ASCII, so it lines up in any console.
local FLAME = {
    [[^1      (     ]],
    [[^1     ) )    ]],
    [[^1    ( ( (   ]],
    [[^1   ) )/\ )  ]],
    [[^1  ( ^7</>^1 (   ]],
    [[^1   \____/   ]],
}
local WORD = {
    [[                                     ]],
    [[ ____   _         _     _____  _____ ]],
    [[| __ ) | |       / \   |__  / | ____|]],
    [[|  _ \ | |      / _ \    / /  |  _|  ]],
    [[| |_) || |___  / ___ \  / /_  | |___ ]],
    [[|____/ |_____|/_/   \_\/____| |_____|]],
}
local function logo()
    local out = {}
    for i = 1, #FLAME do out[#out + 1] = boxed('  ' .. FLAME[i] .. '^7' .. WORD[i]) end
    out[#out + 1] = boxed((' '):rep(22) .. '^3S C R I P T W O R K S^7')
    out[#out + 1] = boxed((' '):rep(14) .. '^1' .. ('='):rep(37) .. '^7')
    return out
end

--- Print the "fully started" banner once everything has loaded
local function banner()
    local fw = GetResourceState('qbx_core') == 'started' and 'Qbox' or 'no framework'
    local voice = GetResourceState('pma-voice') == 'started' and 'pma-voice' or '^1pma-voice not started^7'
    local towers = #(Config.Towers or {}) + #(GlobalState.blazeRadioTowers or {})
    local anim = (Config.TalkAnim and Config.TalkAnim.Enabled) and (GetResourceState('Pazeee_NewRadioEmotes') == 'started' and 'Pazeee emotes' or 'GTA prop') or 'off'
    local line = '^3+' .. ('-'):rep(WIDTH) .. '+^7'
    print(line)
    for _, l in ipairs(logo()) do print(l) end
    print(boxed(''))
    print(boxed(('  ^7RADIO ^1v%s^7  ·  %s · %s'):format(VERSION, fw, voice)))
    local channels = 0
    for _ in pairs(Config.Channels or {}) do channels = channels + 1 end
    print(boxed(('  %d channels · %d towers · talk anim: %s'):format(channels, towers, anim)))
    print(boxed('  ^2Fully started.^7 ' .. TAGLINES[math.random(#TAGLINES)]))
    print(boxed('  ^3Support & updates:^7 ' .. DISCORD .. ' '))
    print(line)
end

local function check()
    if Config.VersionCheck == false then return end
    if type(REPO) ~= 'string' or not REPO:match('^[%w%-_%.]+/[%w%-_%.]+$') then
        print(('^3[%s]^7 Version check is off: set repository \'owner/name\' in fxmanifest.lua to turn it on.'):format(RES))
        return
    end
    PerformHttpRequest(('https://api.github.com/repos/%s/releases/latest'):format(REPO), function(status, body)
        local latest = status == 200 and body and (json.decode(body) or {}).tag_name
        if not latest then
            print(('^3[%s]^7 Couldn\'t check for updates right now. No worries, everything still works.'):format(RES))
            return
        end
        local c = compare(VERSION, latest)
        if c == 0 then
            print(('^2[%s] Blaze Radio is up to date (v%s). %s^7'):format(RES, VERSION, TAGLINES[math.random(#TAGLINES)]))
        elseif c < 0 then
            print(('^3[%s] Update available: %s (you have v%s). Get it at https://github.com/%s/releases/latest^7'):format(RES, latest, VERSION, REPO))
        else
            print(('^5[%s]^7 Running v%s, newer than the latest release (%s). Dev build?'):format(RES, VERSION, latest))
        end
    end, 'GET', '', { ['User-Agent'] = 'blaze_radio', ['Accept'] = 'application/vnd.github+json' })
end

CreateThread(function()
    Wait(3000) -- after the other startup lines (and the placed towers from the database)
    banner()
    check()
end)
