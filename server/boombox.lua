Boombox = {}

local KEY = 'tr_carplay:boombox'
local PLACED = 'tr_carplay:boomboxes' -- in GlobalState for every game to draw them, and kept for after a restart
local REACH = 3.0 -- meters
local carriers = {} ---@type table<integer, integer> the boombox in each player's hand
local placed = {} ---@type table<integer, { id: integer, x: number, y: number, z: number, heading: number, bucket: integer }>
local last = 0

-- Below zero, so it is never a car's network id.
local function newId()
    last = last - 1
    return last
end

local function stow(src)
    if not carriers[src] then return end
    carriers[src] = nil
    Player(src).state:set(KEY, nil, true)
end

-- The item can leave their pockets in many ways, so it is looked for as long as it is in their hand.
local watch = TR.utils.loop(function()
    for src in pairs(carriers) do
        if not TR.inventory.hasItem(src, Config.boomboxItem) then stow(src) end
    end
    return next(carriers) and 1000
end)

local function carry(src, id)
    carriers[src] = id
    Player(src).state:set(KEY, id, true)
    watch()
end

local function share()
    local list = {}
    for _, box in pairs(placed) do list[#list + 1] = box end
    GlobalState[PLACED] = list
    SetResourceKvp(PLACED, json.encode(list))
end

local function handsFree(src)
    local ped = GetPlayerPed(src)
    return ped ~= 0 and not carriers[src] and GetVehiclePedIsIn(ped, false) == 0 and not TR.player.isDowned(src)
end

---Where it is and in which routing bucket, or nothing once it is put away.
---@return vector3?
---@return integer?
function Boombox.where(id)
    local box = placed[id]
    if box then return vector3(box.x, box.y, box.z), box.bucket end
    for src, carried in pairs(carriers) do
        if carried == id then return GetEntityCoords(GetPlayerPed(src)), GetPlayerRoutingBucket(src) end
    end
end

---Whether the player has it in their hand or stands by it.
---@return boolean
function Boombox.inReach(src, id)
    if carriers[src] == id then return true end
    if not placed[id] then return false end
    local at, bucket = Boombox.where(id)
    return bucket == GetPlayerRoutingBucket(src) and #(GetEntityCoords(GetPlayerPed(src)) - at) <= REACH
end

TR.inventory.onUse(Config.boomboxItem, function(src)
    if carriers[src] then return stow(src) end
    if not handsFree(src) then
        return TR.notify.send(src, { description = TR.locale.t('handsBusy'), type = 'info' })
    end
    carry(src, newId())
end)

TR.net.on('tr_carplay:stow', stow, { rateLimit = { max = 4, window = 1000 } })

TR.callback.register('tr_carplay:putDown', function(src, at, heading)
    local id = carriers[src]
    if not id then return false end
    if #(GetEntityCoords(GetPlayerPed(src)) - at) > REACH then return false, 'far' end
    if not TR.inventory.removeItem(src, Config.boomboxItem, 1) then return false end
    placed[id] = { id = id, x = at.x, y = at.y, z = at.z, heading = heading, bucket = GetPlayerRoutingBucket(src) }
    share()
    stow(src)
    return true
end, {
    schema = { 'vector3', { type = 'number', min = -360, max = 360 } },
    rateLimit = { max = 2, window = 1000 },
    exclusive = true,
})

TR.callback.register('tr_carplay:pickUp', function(src, id)
    local box = placed[id]
    if not box or not Boombox.inReach(src, id) then return false, 'far' end
    if not handsFree(src) then return false, 'handsBusy' end
    if not TR.inventory.canCarry(src, Config.boomboxItem, 1) then return false, 'noRoom' end
    placed[id] = nil
    if not TR.inventory.addItem(src, Config.boomboxItem, 1) then
        placed[id] = box
        return false, 'noRoom'
    end
    carry(src, id)
    share()
    return true
end, {
    schema = { { type = 'integer', max = -1 } },
    rateLimit = { max = 2, window = 1000 },
    exclusive = true,
})

for _, box in ipairs(TR.utils.decode(GetResourceKvpString(PLACED)) or {}) do
    box.id = newId()
    placed[box.id] = box
end
share()

AddEventHandler('playerDropped', function() carriers[source] = nil end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for src in pairs(carriers) do stow(src) end
end)
