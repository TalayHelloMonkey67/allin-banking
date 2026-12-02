fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'allin_banking'
author 'ALLIN'
description 'ALLIN Modern Banking System with allin_phone, allin_notify & allin_textui integration'
version '1.0.0'

shared_scripts {
    'config.lua'
}

client_scripts {
    'client/main.lua'
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua'
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js'
}

dependencies {
    'es_extended',
    'oxmysql',
    'allin_notify',
    'allin_textui',
    'allin_phone'
}
