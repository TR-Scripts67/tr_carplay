-- Paste this into qb-core/shared/items.lua, inside QBShared.Items.
-- Images: copy the ones in install/images to qb-inventory/html/images/.

    boombox = { name = 'boombox', label = 'Boombox', weight = 4500, type = 'item', image = 'boombox.png', unique = true, useable = true, shouldClose = true, description = 'Use it to carry it by the handle, and again to put it away.' },

    -- Only used with needItem = true in config.lua.
    carplay = { name = 'carplay', label = 'CarPlay', weight = 900, type = 'item', image = 'carplay.png', unique = false, useable = true, shouldClose = true, description = 'Use it in the driver seat to install it in the car.' },
