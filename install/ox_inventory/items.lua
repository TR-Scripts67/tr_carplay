-- Paste this into ox_inventory/data/items.lua, inside the returned table.
-- Don't add `consume`, `client` or `server`: using it must reach the framework.
-- Image: copy install/images/boombox.png to ox_inventory/web/images/.

	['boombox'] = {
		label = 'Boombox',
		weight = 4500,
		stack = false,
		close = true,
		description = 'Use it to carry it by the handle, and again to put it away.',
	},
