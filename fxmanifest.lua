fx_version 'cerulean'
game 'gta5'
lua54 'yes'
use_experimental_fxv2_oal 'yes'

name 'tr_carplay'
author 'TR Scripts'
description 'Vehicle sound system'
version '1.0.1'

shared_scripts {
    '@tr_core/init.lua',
    'config.lua',
}

server_scripts {
    'server/main.lua',
    'server/boombox.lua',
    'server/car.lua',
    'server/install.lua',
}
client_scripts {
    'client/props.lua',
    'client/dashes.lua',
    'client/screen.lua',
    'client/place.lua',
    'client/car.lua',
    'client/install.lua',
    'client/maps.lua',
    'client/main.lua',
    'client/boombox.lua',
}
ui_page 'web/dist/index.html'

files {
    'locales/*.json',
    'web/dist/index.html',
    'web/dist/sounds/*',
    'web/dist/assets/*',
    'stream/**/*.ytyp',
}

data_file 'DLC_ITYP_REQUEST' 'stream/display/tr_carradio_display.ytyp'
data_file 'DLC_ITYP_REQUEST' 'stream/boombox/tr_carradio_boombox.ytyp'

tr_core_version '1.9.0'

dependencies {
    'tr_core',
    '/onesync',
}
