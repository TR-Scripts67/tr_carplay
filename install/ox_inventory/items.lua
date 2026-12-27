-- Paste this into ox_inventory/data/items.lua, inside the returned table.
-- Don't add `consume`, `client` or `server`: using it must reach the framework.
-- Images: copy the ones in install/images to ox_inventory/web/images/.

	['boombox'] = {
		label = 'Boombox',
		weight = 4500,
		stack = false,
		close = true,
		description = 'Use it to carry it by the handle, and again to put it away.',
	},

	-- Only used with needItem = true in config.lua.
	['carplay'] = {
		label = 'CarPlay',
		weight = 900,
		stack = true,
		close = true,
		description = 'Use it in the driver seat to install it in the car.',
	},
