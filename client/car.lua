Car = {}

local t = TR.locale.t
local clamp = TR.math.clamp
-- Windows, hazards and the inside light: the game doesn't share them, so the server keeps them on the car for everyone.
local BAG = 'tr_carplay:car'
local TICK = 200
local DOORS = { fl = 0, fr = 1, rl = 2, rr = 3, hood = 4, trunk = 5 }
local WINDOWS = { fl = { 0, 'window_lf' }, fr = { 1, 'window_rf' }, rl = { 2, 'window_lr' }, rr = { 3, 'window_rr' } }
local SEATS = { [-1] = 'fl', [0] = 'fr', [1] = 'rl', [2] = 'rr' }
local ROOF = { [0] = 'up', [1] = 'moving', [2] = 'down', [3] = 'moving' }
-- Milliseconds from the start of a window's run to the thump at its end, as in dev/carplay-web/public/sounds. The game
-- only shows a window all the way up or down, so its glass changes on that thump.
local RUN = { down = 2980, up = 3200 }
local HEARD = 12.0 -- meters a window's motor is heard from
local names = {}
local runs = {} -- the windows on their way up or down, by car and place
local watch = 0

---The car's name as the game shows it, or its model's name when the game has none.
function Car.name(car)
    local model = GetEntityModel(car)
    if not names[model] then
        local display = GetDisplayNameFromVehicleModel(model)
        local name = GetLabelText(display)
        names[model] = name ~= 'NULL' and name or display
    end
    return names[model]
end

---What the Car app shows of the car the player sits in (CarState in dev/carplay-web/src/types.ts).
local function stateOf(car, ped)
    local bag = Entity(car).state[BAG] or {}
    local down = bag.windows or {}
    local seat
    for index, place in pairs(SEATS) do
        if GetPedInVehicleSeat(car, index) == ped then seat = place end
    end
    local doors, windows = {}, {}
    for place, index in pairs(DOORS) do
        if GetIsDoorValid(car, index) then
            doors[place] = IsVehicleDoorDamaged(car, index) and 'broken' or GetVehicleDoorAngleRatio(car, index) > 0.0 and 'open' or 'closed'
        end
    end
    -- The game can't tell a window that was rolled down from a broken one, so what the app did counts first.
    for place, window in pairs(WINDOWS) do
        if GetEntityBoneIndexByName(car, window[2]) ~= -1 then
            local run = runs[car .. place]
            windows[place] = run and (run.down and 'lowering' or 'raising')
                or down[place] and 'down' or IsVehicleWindowIntact(car, window[1]) and 'up' or 'broken'
        end
    end
    local _, lights, high = GetVehicleLightsState(car)
    return {
        name = Car.name(car), plate = TR.keys.plate(car), driver = seat == 'fl', seat = seat,
        health = clamp(math.min(GetVehicleEngineHealth(car), GetVehicleBodyHealth(car)) / 1000, 0.0, 1.0),
        engine = GetIsVehicleEngineRunning(car), locked = GetVehicleDoorLockStatus(car) >= 2, lights = lights == 1 or high == 1,
        hazards = bag.hazards == true, interior = bag.interior == true,
        roof = IsVehicleAConvertible(car, false) and ROOF[GetConvertibleRoofState(car)] or nil,
        doors = doors, windows = windows,
    }
end

---Stops sending the car to the page.
function Car.stop()
    watch = watch + 1
end

-- Only while the Car app is open.
RegisterNUICallback('carWatch', function(data, cb)
    cb(true)
    Car.stop()
    if data.on ~= true then return end
    local this, sent = watch, nil
    CreateThread(function()
        while watch == this do
            local ped = PlayerPedId()
            local car = GetVehiclePedIsIn(ped, false)
            if car ~= 0 then
                local state = stateOf(car, ped)
                local text = json.encode(state)
                if text ~= sent then
                    sent = text
                    SendNUIMessage({ action = 'car', data = state })
                end
            end
            Wait(TICK)
        end
    end)
end)

RegisterNUICallback('car', function(data, cb)
    local car = GetVehiclePedIsIn(PlayerPedId(), false)
    if car == 0 then return cb({ error = t('seat') }) end
    local ok, problem = TR.callback.await('tr_carplay:car', NetworkGetNetworkIdFromEntity(car), data.action, data.place or '', data.on == true)
    if not ok then return cb({ error = t(TR.locale.has(problem or '') and problem or 'retry') }) end
    cb({ ok = true })
end)

-- From the server, to the player whose game moves the car: what only that game can change for everyone.
RegisterNetEvent('tr_carplay:car', function(id, action, place, on)
    if not NetworkDoesEntityExistWithNetworkId(id) then return end
    local car = NetToVeh(id)
    if car == 0 then return end
    if action == 'door' then
        if on then SetVehicleDoorOpen(car, DOORS[place], false, false) else SetVehicleDoorShut(car, DOORS[place], false) end
    elseif action == 'engine' then
        SetVehicleEngineOn(car, on, false, true)
    elseif action == 'lights' then
        SetVehicleLights(car, on and 2 or 1)
    elseif action == 'roof' then
        if on then LowerConvertibleRoof(car, false) else RaiseConvertibleRoof(car, false) end
    end
end)

---Where a run has its window: 0 is up, 1 down.
local function reached(run, now)
    return run.from + (run.to - run.from) * math.min(1.0, (now - run.start) / math.max(run.length, 1))
end

---Runs a window's motor: whoever is close hears it, and the glass changes on the thump at its end.
local function roll(car, place, down)
    local key, now = car .. place, GetGameTimer()
    local to = down and 1.0 or 0.0
    -- Turned back on its way, a window only goes back as far as it came.
    local from = runs[key] and reached(runs[key], now) or 1.0 - to
    local full = RUN[down and 'down' or 'up']
    local run = { down = down, from = from, to = to, start = now, length = math.floor(math.abs(to - from) * full + 0.5) }
    runs[key] = run
    local bone = GetEntityBoneIndexByName(car, WINDOWS[place][2])
    if bone ~= -1 then
        local current = GetVehiclePedIsIn(PlayerPedId(), false)
        local point = Stereo.pointAt(GetWorldPositionOfEntityBone(car, bone), HEARD, current, math.rad(GetGameplayCamRot(2).z))
        if point.range < 1.0 then
            point.id, point.down, point.inside, point.start = key, down, current == car, (full - run.length) / 1000
            SendNUIMessage({ action = 'window', data = point })
        end
    end
    SetTimeout(run.length, function()
        if runs[key] ~= run then return end
        runs[key] = nil
        if not DoesEntityExist(car) then return end
        if down then RollDownWindow(car, WINDOWS[place][1]) else RollUpWindow(car, WINDOWS[place][1]) end
    end)
end

-- Only what the app has changed: a window it never touched stays as the game has it.
AddStateBagChangeHandler(BAG, nil, function(bagName, _, value)
    local car = GetEntityFromStateBagName(bagName)
    if car == 0 or type(value) ~= 'table' then return end
    -- The bag still has what it was here, so only a window that changes runs.
    local was = (Entity(car).state[BAG] or {}).windows or {}
    for place, down in pairs(value.windows or {}) do
        if down ~= (was[place] == true) then roll(car, place, down) end
    end
    if value.hazards ~= nil then
        SetVehicleIndicatorLights(car, 0, value.hazards)
        SetVehicleIndicatorLights(car, 1, value.hazards)
    end
    if value.interior ~= nil then SetVehicleInteriorlight(car, value.interior) end
end)
