-- Logging: channel joins, nicknames, repeaters, jammers, placed towers, emergencies and batteries.
-- Destinations (config.lua > Config.Logs):
--   ox_lib logger : whatever the server set up for ox_lib (Datadog, Fivemanage, Grafana Loki) via the ox:logger convar
--   Discord       : a webhook; put its URL in server.cfg, not in the config, so it never ends up in a public repo:
--                   set blaze_radio_webhook "https://discord.com/api/webhooks/..."
--   console       : prints to the server console (handy while testing)
-- Same as Blaze Medical's, Blaze Mechanic's and Blaze Pager's logs.
local RES = GetCurrentResourceName()
local cfg = Config.Logs or {}
local events = cfg.events or {}

Logs = {}

local COLOURS = { -- Discord embed colours per kind of event
    channel = 0x5AA9FF, nickname = 0x8F99A5, emergency = 0xE5484D, repeater = 0x3DDC84,
    jammer = 0xF0A93B, tower = 0xB28DFF, battery = 0x2DD4BF, test = 0x8F99A5,
}

--- "Steven Blaze (ABC12345) [12]"
function Logs.who(src)
    if not src or src == 0 then return 'system' end
    local p = GetResourceState('qbx_core') == 'started' and exports.qbx_core:GetPlayer(src) or nil
    if not p then return ('%s [%s]'):format(GetPlayerName(src) or 'id', src) end
    local c = p.PlayerData.charinfo or {}
    return ('%s %s (%s) [%s]'):format(c.firstname or '?', c.lastname or '?', p.PlayerData.citizenid or '?', src)
end

---------------------------------------------------------------------------
-- Discord: batched so a busy server never hits Discord's rate limit
---------------------------------------------------------------------------
local webhook = GetConvar(cfg.discord and cfg.discord.convar or 'blaze_radio_webhook', '')
local discordOn = cfg.discord and (cfg.discord.enabled == true or (cfg.discord.enabled == 'auto' and webhook ~= '')) or false
local queue, sending = {}, false
local function flush()
    if sending or #queue == 0 or webhook == '' then return end
    sending = true
    local batch = {}
    for i = 1, math.min(10, #queue) do batch[i] = table.remove(queue, 1) end -- Discord allows 10 embeds per message
    PerformHttpRequest(webhook, function(status)
        sending = false
        if status == 429 then -- rate limited: put them back and wait
            for i = #batch, 1, -1 do table.insert(queue, 1, batch[i]) end
        elseif status and (status < 200 or status >= 300) then
            print(('^3[%s]^7 Discord log failed (HTTP %s). Check the blaze_radio_webhook convar.'):format(RES, status))
        end
    end, 'POST', json.encode({ username = (cfg.discord and cfg.discord.name) or 'Blaze Radio', embeds = batch }),
        { ['Content-Type'] = 'application/json' })
end
CreateThread(function()
    while true do
        Wait(((cfg.discord and cfg.discord.intervalSeconds) or 3) * 1000)
        flush()
        if #queue > 200 then -- something is badly wrong (bad webhook?): don't grow forever
            for _ = 1, #queue - 200 do table.remove(queue, 1) end
        end
    end
end)

---------------------------------------------------------------------------
--- Log one event.
--- @param event string   one of the keys in Config.Logs.events
--- @param src number?    the player who did it (nil = system)
--- @param message string what happened, in plain words
--- @param fields table?  extra details: { Channel = '1 · LEO Dispatch' }
---------------------------------------------------------------------------
function Logs.log(event, src, message, fields)
    if cfg.enabled == false or events[event] == false then return end
    fields = fields or {}
    if src and src ~= 0 and fields.Player == nil then fields.Player = Logs.who(src) end

    if cfg.oxLogger ~= false and lib.logger then
        local tags = {}
        for k, v in pairs(fields) do tags[#tags + 1] = ('%s:%s'):format(tostring(k):lower():gsub('%s+', '_'), tostring(v)) end
        pcall(lib.logger, src or 0, 'blaze_radio:' .. event, message, table.unpack(tags))
    end

    if cfg.console then
        local extra = {}
        for k, v in pairs(fields) do extra[#extra + 1] = ('%s=%s'):format(k, tostring(v)) end
        print(('^5[blaze_radio:%s]^7 %s %s'):format(event, message, #extra > 0 and ('(' .. table.concat(extra, ', ') .. ')') or ''))
    end

    if discordOn and webhook ~= '' then
        local embedFields = {}
        for k, v in pairs(fields) do
            embedFields[#embedFields + 1] = { name = tostring(k), value = tostring(v):sub(1, 1000), inline = true }
        end
        queue[#queue + 1] = {
            -- every Discord log starts with the system's name, e.g. 'Blaze Radio · Jammer'
            title = ('Blaze Radio · %s'):format((event:gsub('^%l', string.upper))), description = message:sub(1, 2000),
            color = COLOURS[event] or 0x8F99A5, fields = embedFields,
            footer = { text = 'Blaze Radio' }, timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ'),
        }
    end
end

-- "3 · Fire Ops 1" for logs
function Logs.channel(ch)
    local c = Config.GetChannel and Config.GetChannel(ch)
    local label = c and c.label
    return label and ('%s · %s'):format(Config.FormatChannel(ch), label) or Config.FormatChannel(ch)
end

-- /radiolog: send a test log (admins)
lib.addCommand('radiolog', { help = 'Send a Blaze Radio test log', restricted = (Config.TowerPlacement and Config.TowerPlacement.Admin) or 'group.admin' }, function(src)
    Logs.log('test', src, 'Test log from /radiolog.', { Discord = discordOn and 'on' or 'off (no blaze_radio_webhook)' })
    TriggerClientEvent('ox_lib:notify', src, { title = 'Radio', description = discordOn and 'Test log sent.' or 'Test log written. Discord is off: set blaze_radio_webhook in server.cfg.', type = 'success' })
end)

if cfg.discord and cfg.discord.enabled == true and webhook == '' then
    print(('^3[%s]^7 Discord logging is on, but no webhook is set. Add to server.cfg: set blaze_radio_webhook "https://discord.com/api/webhooks/..."'):format(RES))
end
