Install = {}

local PREFIX = 'installed:'

---Whether the vehicle has CarPlay: all do, unless it has to be installed.
---@return boolean
function Install.has(car)
    return not Config.needItem or GetResourceKvpString(PREFIX .. TR.keys.plate(car)) ~= nil
end

if not Config.needItem then return end

---Kept by plate, so an owned car still has it after the garage and after a restart.
local function set(plate, on)
    if on then SetResourceKvp(PREFIX .. plate, '1') else DeleteResourceKvp(PREFIX .. plate) end
    TriggerClientEvent('tr_carplay:installed', -1, plate, on)
end

---The vehicle the player drives and its plate, or nothing and why not.
local function driven(src)
    local ped = GetPlayerPed(src)
    local car = ped ~= 0 and GetVehiclePedIsIn(ped, false) or 0
    if car == 0 then return nil, 'installSeat' end
    if GetPedInVehicleSeat(car, -1) ~= ped then return nil, 'carDriver' end
    return car, TR.keys.plate(car)
end

TR.inventory.onUse(Config.carplayItem, function(src, used)
    local function tell(key) TR.notify.send(src, { description = TR.locale.t(key), type = 'info' }) end
    local car, plate = driven(src)
    if not car then return tell(plate) end
    if plate == '' then return tell('noPlate') end
    if Install.has(car) then return tell('alreadyInstalled') end
    if not TR.inventory.removeItem(src, Config.carplayItem, 1, nil, used.slot) then return end
    set(plate, true)
    tell('installed')
end)

TR.callback.register('tr_carplay:installed', function(_, id)
    local car = NetworkGetEntityFromNetworkId(id)
    if not DoesEntityExist(car) then return false end
    return Install.has(car), TR.keys.plate(car)
end, {
    rateLimit = { max = 6, window = 1000 },
    schema = { { type = 'integer', min = 1, max = 65535 } },
})

TR.callback.register('tr_carplay:remove', function(src, id)
    local car, plate = driven(src)
    if not car then return false, plate end
    if NetworkGetNetworkIdFromEntity(car) ~= id then return false, 'seat' end
    if not Install.has(car) then return false, 'notInstalled' end
    if not TR.inventory.canCarry(src, Config.carplayItem, 1) then return false, 'noRoomCarplay' end
    set(plate, false)
    if not TR.inventory.addItem(src, Config.carplayItem, 1) then
        set(plate, true)
        return false, 'noRoomCarplay'
    end
    Stereo.off(car)
    Entity(car).state:set('tr_carplay:screen', nil, true)
    return true
end, {
    rateLimit = { max = 2, window = 1000 },
    schema = { { type = 'integer', min = 1, max = 65535 } },
    exclusive = true,
})
