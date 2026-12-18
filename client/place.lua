Place = {}

local t = TR.locale.t
local placing = false
local FOV = 50.0
local SPEED, HEIGHT_SPEED = 0.22, 0.1 -- meters a second
local TURN = 4.0 -- degrees a scroll

local LEFT, RIGHT, UP, DOWN = 174, 175, 172, 173 -- arrow keys
local HIGHER = 21 -- Shift, with up and down
local SCROLL_UP, SCROLL_DOWN = 241, 242
local CONFIRM = { 24, 69, 38, 201 } -- left click on foot and in a car, E, Enter
local CANCEL = { 25, 68, 177, 194 } -- right click, Backspace
-- Also what the same keys do in a car: the horn, aiming, the weapon scroll and the phone.
local BLOCKED = { 14, 15, 16, 17, 24, 25, 27, 38, 51, 68, 69, 70, 86, 91, 92, 99, 100, 115, 116, 172, 173, 174, 175, 177, 194, 199, 200, 201, 202, 241, 242 }

local function pressed(keys)
    for _, key in ipairs(keys) do
        if IsDisabledControlJustPressed(0, key) then return true end
    end
    return false
end

local function down(key)
    return IsDisabledControlPressed(0, key) and 1.0 or 0.0
end

---The driver's eyes, in the car.
local function eyesIn(car)
    local seat = GetWorldPositionOfEntityBone(car, GetEntityBoneIndexByName(car, 'seat_dside_f'))
    return GetOffsetFromEntityGivenWorldCoords(car, seat.x, seat.y, seat.z) + vector3(0.0, 0.05, 0.62)
end

---Leans and turns the screen to whoever sits in front, the driver a little more. The same as dashes.ps1.
local function face(spot, eyes, turn)
    local ball = Screen.ball(spot)
    local x, y, z = (eyes.x - ball.x) * 0.35, ball.y - eyes.y, eyes.z - ball.z
    spot.turn = math.deg(math.atan(x, y)) + turn
    spot.tilt = math.deg(math.atan(z, math.sqrt(x * x + y * y))) * 0.8
end

local function copy(spot)
    local new = {}
    for k, v in pairs(spot) do new[k] = v end
    return new
end

local function store(car)
    return ('screen:%d'):format(GetEntityModel(car))
end

---Where the player had it the last time in a car of this model.
local function savedSpot(car)
    local saved = GetResourceKvpString(store(car))
    return saved and json.decode(saved)
end

local function firstSpot(car, eyes)
    local known = Screen.spot(car) or savedSpot(car) or Dashes[GetEntityModel(car)]
    if known then return copy(known) end
    local spot = { x = 0.0, y = eyes.y + 0.62, z = eyes.z - 0.2, slope = 0.0 }
    face(spot, eyes, 0.0)
    return spot
end

local function put(car, spot)
    local ok, problem = TR.callback.await('tr_carplay:place', NetworkGetNetworkIdFromEntity(car), spot)
    if ok then
        Screen.set(car, spot)
        return true
    end
    TR.notify.send({ description = t(TR.locale.has(problem or '') and problem or 'retry'), type = 'info' })
    return false
end

---Puts the screen where the player had it last in this kind of car or where the car has room. In a car that was never
---measured they pick a place.
---@return boolean
function Place.add(car)
    local known = savedSpot(car) or Dashes[GetEntityModel(car)]
    if known then return put(car, known) end
    return Place.pick(car)
end

local function camera(eyes, spot)
    local from = vector3(eyes.x * 0.3, eyes.y - 0.05, eyes.z)
    local x, y, z = spot.x - from.x, spot.y - from.y, spot.z - from.z
    return from, vector3(math.deg(math.atan(z, math.sqrt(x * x + y * y))), 0.0, math.deg(math.atan(-x, y)))
end

---The player moves the screen around on the dash. The camera stays on it once it is put somewhere, which this returns.
---@return boolean
function Place.pick(car)
    if placing then return false end
    local ped = PlayerPedId()
    local eyes = eyesIn(car)
    local spot = firstSpot(car, eyes)
    if not Screen.hold(car, spot) then
        Screen.hold(car)
        return false
    end
    placing = true

    local facing = copy(spot)
    face(facing, eyes, 0.0)
    local turn = spot.turn - facing.turn
    local from, rot = camera(eyes, spot)
    Screen.camera(car, from, rot, FOV)
    TR.ui.hud.set({ hint = {
        text = t('place.title'),
        keys = {
            { key = t('place.keys.move'), label = t('place.move') },
            { key = t('place.keys.height'), label = t('place.height') },
            { key = t('place.keys.turn'), label = t('place.turn') },
            { key = t('place.keys.confirm'), label = t('place.confirm') },
            { key = t('place.keys.cancel'), label = t('place.cancel') },
        },
    } })

    local done = false
    while placing and not done and DoesEntityExist(car) and GetVehiclePedIsIn(ped, false) == car and not IsEntityDead(ped) do
        Wait(0)
        for _, key in ipairs(BLOCKED) do DisableControlAction(0, key, true) end
        if pressed(CANCEL) then break end
        done = pressed(CONFIRM)

        local across, along = down(RIGHT) - down(LEFT), down(UP) - down(DOWN)
        local scroll = (IsDisabledControlJustPressed(0, SCROLL_UP) and TURN or 0.0) - (IsDisabledControlJustPressed(0, SCROLL_DOWN) and TURN or 0.0)
        if across ~= 0.0 or along ~= 0.0 or scroll ~= 0.0 then
            local step = GetFrameTime()
            spot.x = TR.math.clamp(spot.x + across * SPEED * step, -0.9, 0.9)
            if IsControlPressed(0, HIGHER) then
                spot.z = TR.math.clamp(spot.z + along * HEIGHT_SPEED * step, eyes.z - 0.8, eyes.z + 0.4)
            else
                spot.y = TR.math.clamp(spot.y + along * SPEED * step, eyes.y + 0.25, eyes.y + 1.6)
            end
            turn = turn + scroll
            face(spot, eyes, turn)
            Screen.hold(car, spot)
        end
    end

    TR.ui.hud.hide()
    if done then done = put(car, spot) end
    if done then SetResourceKvp(store(car), json.encode(spot)) end
    placing = false
    if DoesEntityExist(car) then Screen.hold(car) end
    if not done then Screen.leave() end
    return done
end

function Place.busy()
    return placing
end

AddEventHandler('onResourceStop', function(name)
    if name == GetCurrentResourceName() and placing then TR.ui.hud.hide() end
end)
