-- The Car app's taps. As in a real car: the driver can do everything, a passenger opens their own door and window.

local BAG = 'tr_carplay:car' -- client/car.lua applies it on every player's game
local SEATS = { [-1] = 'fl', [0] = 'fr', [1] = 'rl', [2] = 'rr' }
local WINDOWS = { fl = true, fr = true, rl = true, rr = true }
local KEPT = { window = true, hazards = true, interior = true }

TR.callback.register('tr_carplay:car', function(src, id, action, place, on)
    local ped = GetPlayerPed(src)
    local car = ped ~= 0 and GetVehiclePedIsIn(ped, false) or 0
    if car == 0 or NetworkGetNetworkIdFromEntity(car) ~= id then return false, 'seat' end
    if not Install.has(car) then return false, 'notInstalled' end
    if action == 'door' and place == '' or action == 'window' and not WINDOWS[place] then return false end
    local seat
    for index in pairs(SEATS) do
        if GetPedInVehicleSeat(car, index) == ped then seat = index end
    end
    local own = (action == 'door' or action == 'window') and SEATS[seat] == place
    if seat ~= -1 and not own then return false, 'carDriver' end
    if action == 'engine' and on and not TR.keys.hasKeys(src, car) then return false, 'noKeys' end

    if action == 'lock' then
        TR.keys.setLocked(src, car, on)
    elseif KEPT[action] then
        local kept = Entity(car).state[BAG] or {}
        if action == 'window' then
            kept.windows = kept.windows or {}
            kept.windows[place] = on
        else
            kept[action] = on
        end
        Entity(car).state:set(BAG, kept, true)
    else
        -- Doors, the engine, the lights and the roof stay as the game that moves the car has them.
        local owner = NetworkGetEntityOwner(car)
        TriggerClientEvent('tr_carplay:car', owner > 0 and owner or src, id, action, place, on)
    end
    return true
end, {
    rateLimit = { max = 8, window = 1000 },
    schema = {
        { type = 'integer', min = 1, max = 65535 },
        { type = 'string', enum = { 'door', 'window', 'engine', 'lock', 'lights', 'hazards', 'interior', 'roof' } },
        { type = 'string', enum = { '', 'fl', 'fr', 'rl', 'rr', 'hood', 'trunk' } },
        { type = 'boolean' },
    },
})
