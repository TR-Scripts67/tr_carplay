Stereo = {}

local t = TR.locale.t
local radios, opened, muted, generation = {}, nil, false, 0
local clamp = TR.math.clamp
local clocks, CLOCKS = {}, 10
local VOICE, HOLD = 15.0, 700 -- meters someone is heard talking from, and ms the music waits after a word
local spoke = -HOLD
local carplay -- what the CarPlay screen shows beside its apps, sent again when it changes
local FUEL_MS = 1000 -- the fuel is read this often while CarPlay is open: it shows whole percents
-- The last scene sent. A message to the page takes as long as some two hundred natives, so one that stays the same is
-- sent once more to hold, and the page plays it on by itself (useRadios in dev/carplay-web/src/radio.ts).
local sent

local function send(action, data)
    SendNUIMessage({ action = action, data = data })
end

function Stereo.close()
    if not opened then return end
    opened = nil
    SetNuiFocus(false, false)
    send('close')
    Screen.leave()
    Car.stop()
end

local function notify(key)
    TR.notify.send({ description = t(key), type = 'info' })
end

local function vehicleId(car)
    if car ~= 0 and DoesEntityExist(car) and NetworkGetEntityIsNetworked(car) then
        return NetworkGetNetworkIdFromEntity(car)
    end
end

---The car the player sits in and its network id, or a word about why its stereo isn't theirs to use.
local function ownCar()
    local ped = PlayerPedId()
    local car = GetVehiclePedIsIn(ped, false)
    local id = vehicleId(car)
    if not id then return notify('seat') end
    if not Config.passengers and GetPedInVehicleSeat(car, -1) ~= ped then return notify('driver') end
    if not Install.has(car) then return notify('notInstalled') end
    return car, id
end

-- How far the server's clock is ahead. The answer that took the shortest tells it best.
local function clockOffset()
    local best
    for _, clock in ipairs(clocks) do
        if not best or clock.trip < best.trip then best = clock end
    end
    return best and best.offset
end

local function compareClocks(asked, time)
    local now = GetGameTimer()
    local trip = now - asked
    table.insert(clocks, 1, { trip = trip, offset = time + trip / 2 - now })
    clocks[CLOCKS + 1] = nil
end

---Sends it to the page, or adds it to `batch` to go along with others in one message.
local function sync(entry, batch)
    local previous = radios[entry.id]
    if previous and previous.revision > entry.revision then return end
    local offset = clockOffset()
    if offset and not entry.paused then
        entry.position = entry.position + math.max(0, GetGameTimer() + offset - entry.time) / 1000
    end
    entry.at = GetGameTimer()
    entry.mine = entry.owner == GetPlayerServerId(PlayerId())
    radios[entry.id] = entry
    Screen.sync(entry.id, entry)
    if batch then batch[#batch + 1] = entry else send('sync', entry) end
end

---Whether the player can use this stereo: the one in their car, or a boombox in their hand or next to them.
local function inReach(id)
    if id < 0 then return Boombox.inReach(id) end
    return vehicleId(GetVehiclePedIsIn(PlayerPedId(), false)) == id
end

---What only the player's own car counts for the week (dev/carplay-web/src/week.ts).
local function ownPoint(car)
    return {
        inside = true, distance = 0, range = 0,
        speed = GetEntitySpeed(car), car = Car.name(car),
        people = GetVehicleNumberOfPassengers(car, false, true) + (IsVehicleSeatFree(car, -1) and 0 or 1),
    }
end

local function clockText() return ('%02d:%02d'):format(GetClockHours(), GetClockMinutes()) end
local function fuelOf(car) return math.floor(TR.fuel.get(car) + 0.5) / 100 end

---The time and the fuel on the CarPlay screen (CarPlayData in dev/carplay-web/src/types.ts).
local function carplayOf(car)
    return { time = clockText(), fuel = fuelOf(car) }
end

local function drop(id)
    radios[id] = nil
    Screen.sync(id)
    send('drop', { id = id })
end

---Opens a car's stereo, or a boombox's without `car`. CarPlay opens on its home, or on `app`.
function Stereo.open(id, car, app)
    local dash = car and Settings.dash ~= false and Screen.fits(car)
    if dash and not Screen.spot(car) and not Place.add(car) then return end
    opened = id
    carplay = car and carplayOf(car) or nil
    if dash then
        local wait = Screen.look(car)
        if wait then Wait(wait) end
        if opened ~= id then return end
        dash = wait ~= nil
    end
    SetNuiFocus(true, true)
    send('open', {
        id = id, dash = dash, metric = ShouldUseMetricMeasurements(), labels = TR.locale.section('ui'), volume = Config.volume,
        talkVolume = Config.talkVolume, screens = Config.screen == 'dash', hosts = Config.audioHosts,
        carplay = carplay, app = app, movable = car and Screen.fits(car), removable = car and Install.removable(car),
        openKey = TR.ui.keyOf(Config.command, Config.key), version = GetResourceMetadata(GetCurrentResourceName(), 'version', 0),
    })
end

RegisterCommand(Config.command, function()
    if opened then return Stereo.close() end
    if IsNuiFocused() or Place.busy() or Boombox.busy() then return end
    local boombox = Boombox.carried()
    if boombox then return Stereo.open(boombox) end
    local car, id = ownCar()
    if car then Stereo.open(id, car) end
end, false)

RegisterKeyMapping(Config.command, t('key'), 'keyboard', Config.key)

if Config.screen == 'dash' then
    RegisterCommand(Config.moveCommand, function()
        if IsNuiFocused() or Place.busy() then return end
        local car = ownCar()
        if not car then return end
        if not Screen.fits(car) then return notify('noDash') end
        if Place.pick(car) then Screen.leave() end
    end, false)
end

RegisterCommand(Config.offCommand, function()
    local id = Boombox.carried() or vehicleId(GetVehiclePedIsIn(PlayerPedId(), false))
    if not id then return notify('seat') end
    TR.callback.trigger('tr_carplay:off', function(ok, problem)
        if not ok then return notify(TR.locale.has(problem or '') and problem or 'retry') end
        generation = generation + 1
        drop(id)
        notify('off')
    end, id)
end, false)

RegisterCommand(Config.muteCommand, function()
    muted = not muted
    send('mute', { muted = muted })
    notify(muted and 'muted' or 'unmuted')
end, false)

RegisterNUICallback('close', function(_, cb)
    Stereo.close()
    cb(true)
end)

local function answer(cb, ok, entry)
    if not ok then return cb({ error = t(TR.locale.has(entry or '') and entry or 'retry') }) end
    generation = generation + 1
    sync(entry)
    cb({ ok = true })
end

RegisterNUICallback('settings', function(data, cb)
    Settings = data
    cb(true)
end)

-- The Settings app's Move: as /radiomove, then CarPlay opens again on Settings, over the screen's new place.
RegisterNUICallback('move', function(_, cb)
    cb(true)
    local car, id = ownCar()
    if not car or not Screen.fits(car) or Place.busy() then return end
    Stereo.close()
    CreateThread(function()
        if Place.pick(car) then Screen.leave() end
        if GetVehiclePedIsIn(PlayerPedId(), false) == car then Stereo.open(id, car, 'settings') end
    end)
end)

RegisterNUICallback('wrapped', function(_, cb)
    notify('wrapped')
    cb(true)
end)

RegisterNUICallback('rank', function(data, cb)
    cb(TR.callback.await('tr_carplay:rank', data.last == true) or false)
end)

RegisterNUICallback('popular', function(_, cb)
    cb(TR.callback.await('tr_carplay:popular') or {})
end)

RegisterNUICallback('queue', function(data, cb)
    answer(cb, TR.callback.await('tr_carplay:queue', data.id, data.action, data.track))
end)

RegisterNUICallback('control', function(data, cb)
    if data.action ~= 'next' and not inReach(data.id) then return cb({ error = t(data.id < 0 and 'far' or 'seat') }) end
    answer(cb, TR.callback.await('tr_carplay:control', data.id, data.action, data.track or '', data.mix, data.seconds or 0))
end)

RegisterNetEvent('tr_carplay:sync', function(entry)
    generation = generation + 1
    sync(entry)
end)

CreateThread(function()
    while true do
        local before, started = generation, GetGameTimer()
        local entries, time, bucket = TR.callback.await('tr_carplay:nearby')
        if entries then compareClocks(started, time) end -- without them `time` is why
        if bucket then Boombox.bucket = bucket end
        if type(entries) == 'table' and before == generation then
            local seen, batch = {}, {}
            for _, entry in ipairs(entries) do
                seen[entry.id] = true
                sync(entry, batch)
            end
            if batch[1] then send('syncs', batch) end
            for id in pairs(radios) do
                if not seen[id] then drop(id) end
            end
        end
        Wait(1350)
    end
end)

---What comes from `at` and is heard up to `reach` meters away: a stereo, or a window's motor (client/car.lua).
function Stereo.pointAt(at, reach, current, angle)
    local delta = at - GetEntityCoords(PlayerPedId())
    local distance = #delta
    local pan = (delta.x * math.cos(angle) + delta.y * math.sin(angle)) / math.max(distance, 1)
    return {
        distance = distance,
        range = clamp(distance / reach, 0.0, 1.0),
        pan = clamp(pan, -1.0, 1.0),
        enclosed = current ~= 0,
    }
end

local function exterior(car, current, angle)
    local listener = GetEntityCoords(PlayerPedId())
    local leak = 0.0
    for i = 0, 3 do
        if GetIsDoorValid(car, i) then
            leak = math.max(leak, GetVehicleDoorAngleRatio(car, i))
            if not IsVehicleWindowIntact(car, i) then leak = math.max(leak, 0.42) end
        end
    end
    local rear = GetOffsetFromEntityGivenWorldCoords(car, listener.x, listener.y, listener.z).y < -1.0
    local point = Stereo.pointAt(GetEntityCoords(car), Config.maxDistance, current, angle)
    point.leak = clamp(leak, 0.0, 1.0)
    point.trunk = clamp(GetVehicleDoorAngleRatio(car, 5), 0.0, 1.0)
    point.rear = rear
    return point
end

---Where the player hears this stereo from (ScenePoint in dev/carplay-web/src/types.ts).
local function pointOf(id, radio, current, angle)
    if id < 0 then
        local at = Boombox.where(id)
        if not at then return end
        local point = Stereo.pointAt(at, Config.boomboxDistance, current, angle)
        point.open, point.own = true, radio.mine or Boombox.carried() == id
        return point
    end
    if not NetworkDoesEntityExistWithNetworkId(id) then return end
    local car = NetToVeh(id)
    if car == 0 or not DoesEntityExist(car) then return end
    if car ~= current then return exterior(car, current, angle) end
    if not radio.paused and not muted and GetPlayerRadioStationIndex() ~= 255 then SetVehRadioStation(car, 'OFF') end
    return ownPoint(car)
end

---Whether someone close is talking, or was a moment ago.
local function talking()
    local me, now = PlayerId(), GetGameTimer()
    local here = GetEntityCoords(PlayerPedId())
    for _, player in ipairs(GetActivePlayers()) do
        if player ~= me and NetworkIsPlayerTalking(player) and #(GetEntityCoords(GetPlayerPed(player)) - here) < VOICE then
            spoke = now
            break
        end
    end
    return now - spoke < HOLD
end

---Whether the page already has this scene: everything but the time is as in the last one sent.
local function sameAsSent(scene)
    if not sent or sent.level ~= scene.level or #sent.points ~= #scene.points then return false end
    for i, point in ipairs(scene.points) do
        local was = sent.points[i]
        for key, value in pairs(point) do
            if key ~= 'time' and was[key] ~= value then return false end
        end
        for key in pairs(was) do
            if point[key] == nil then return false end
        end
    end
    return true
end

CreateThread(function()
    local fuelAt = 0
    while true do
        local active = opened or next(radios)
        if active then
            local ped, now = PlayerPedId(), GetGameTimer()
            local current = GetVehiclePedIsIn(ped, false)
            if opened and (not inReach(opened) or IsEntityDead(ped)) then Stereo.close() end
            if opened and carplay then
                local time, fuel = clockText(), carplay.fuel
                if now - fuelAt >= FUEL_MS then fuelAt, fuel = now, fuelOf(current) end
                if time ~= carplay.time or fuel ~= carplay.fuel then
                    carplay = { time = time, fuel = fuel }
                    send('carplay', carplay)
                end
            end
            -- The page has a radio for each of these and nothing else to move.
            if next(radios) then
                local angle, points = math.rad(GetGameplayCamRot(2).z), {}
                for id, radio in pairs(radios) do
                    local point = pointOf(id, radio, current, angle)
                    if point then
                        point.id = id
                        point.time = now
                        points[#points + 1] = point
                    end
                end
                local scene = { points = points, level = talking() and (Settings.talkVolume or Config.talkVolume) / 100 or 1.0 }
                local same = sameAsSent(scene)
                if not (same and sent.hold) then
                    scene.hold = same or nil
                    sent = scene
                    send('scene', scene)
                end
            end
        end
        Wait(active and 50 or 250)
    end
end)

AddEventHandler('onResourceStop', function(name)
    if name == GetCurrentResourceName() then Stereo.close() end
end)
