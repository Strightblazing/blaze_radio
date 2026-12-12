fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'blaze_radio'
author 'Blaze'
description 'Blaze Radio - handheld radio with member list HUD for Qbox (pma-voice)'
version '1.2.0'
repository 'Strightblazing/blaze_radio'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
    'shared/channels.lua',
}

client_scripts {
    'client/nui.lua',
    'client/main.lua',
    'client/battery.lua',
    'client/signal.lua',
    'client/repeater.lua',
    'client/jammer.lua',
    'client/towers.lua',
    'client/scan.lua',
    'client/anim.lua',
    'client/hold.lua',
    'client/finder.lua',
    'client/mandown.lua',
    'client/blips.lua',
    'client/stations.lua',
    'client/builder.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/logs.lua',
    'server/main.lua',
    'server/sites.lua',
    'server/listen.lua',
    'server/scan.lua',
    'server/stations.lua',
    'server/builder.lua',
    'server/version.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/script.js',
    'html/sounds/*.wav',
    'html/housings/*.webp',
    'html/housings/*.png',
}

dependencies {
    'qbx_core',
    'ox_lib',
    'ox_inventory',
    'oxmysql',
    'pma-voice',
    'ox_target',
}
