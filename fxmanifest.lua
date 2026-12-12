fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'blaze_radio'
author 'Blaze'
description 'Blaze Radio - handheld radio with member list HUD for Qbox (pma-voice)'
version '1.0.0'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
}

client_scripts {
    'client/nui.lua',
    'client/main.lua',
    'client/signal.lua',
    'client/repeater.lua',
    'client/jammer.lua',
    'client/towers.lua',
    'client/scan.lua',
    'client/anim.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
    'server/sites.lua',
    'server/scan.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/script.js',
    'html/sounds/*.wav',
    'html/housings/*.svg',
}

dependencies {
    'qbx_core',
    'ox_lib',
    'ox_inventory',
    'oxmysql',
    'pma-voice',
    'ox_target',
}
