Install = {}

local known = {} ---@type table<string, boolean> by plate, until the server says it changed

---Whether the vehicle has CarPlay. Asks the server the first time, so call it from a thread.
---@return boolean
function Install.has(car)
    if not Config.needItem then return true end
    local plate = TR.keys.plate(car)
    if known[plate] == nil and NetworkGetEntityIsNetworked(car) then
        local on, seen = TR.callback.await('tr_carplay:installed', NetworkGetNetworkIdFromEntity(car))
        -- A garage's plate can reach the server a moment after it is on the car here.
        if seen == plate then known[plate] = on end
    end
    return known[plate] == true
end

---Whether the player can take CarPlay out of the vehicle.
---@return boolean
function Install.removable(car)
    return Config.needItem and GetPedInVehicleSeat(car, -1) == PlayerPedId()
end

if not Config.needItem then return end

RegisterNetEvent('tr_carplay:installed', function(plate, on)
    known[plate] = on
    local ped = PlayerPedId()
    local car = GetVehiclePedIsIn(ped, false)
    if car == 0 or TR.keys.plate(car) ~= plate then return end
    if not on then return Stereo.close() end
    if GetPedInVehicleSeat(car, -1) ~= ped or Settings.dash == false or not Screen.fits(car) or Place.busy() then return end
    if Place.add(car) then Screen.leave() end
end)

RegisterNUICallback('remove', function(_, cb)
    local car = GetVehiclePedIsIn(PlayerPedId(), false)
    if car == 0 then return cb({ error = TR.locale.t('seat') }) end
    local ok, problem = TR.callback.await('tr_carplay:remove', NetworkGetNetworkIdFromEntity(car))
    if not ok then return cb({ error = TR.locale.t(TR.locale.has(problem or '') and problem or 'retry') }) end
    TR.notify.send({ description = TR.locale.t('removed'), type = 'info' })
    cb({ ok = true })
end)
