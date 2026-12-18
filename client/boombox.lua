Boombox = {
    bucket = nil, ---@type integer? the player's routing bucket, which only the server knows
}

local t = TR.locale.t
local KEY, PLACED = 'tr_carplay:boombox', 'tr_carplay:boomboxes' -- server/boombox.lua
local MODEL, DICT = 'tr_bb_boombox', 'tr_carradio_boombox'
local HAND, AT, TURN = 28422, vector3(0.3834, -0.0297, -0.0311), vector3(-71.3, -86.55, -2.35) -- props/boombox/anim.py prints these
local SIZE = vector3(0.604, 0.156, 0.356) -- props/boombox/build.py prints it
-- Looped, on top of the player's own walk. Not for the upper body (49): then the game also turns the back along, but
-- not in the first and last step of a walk, so it jumps there.
local LOOP = 33
local LEFT, RIGHT = 14201, 52301 -- the feet
local PACE = { walk = 0.94, run = 1.5 } -- strides a second, until the feet tell
local FADE_IN, FADE_OUT = 2.0, -2.0 -- from clip to clip, half a second
local FEMALE, UNARMED = GetHashKey('mp_f_freemode_01'), GetHashKey('WEAPON_UNARMED')
-- The clips keep the box in the hand still where it stands: from 700 ms to the end of `down`, and in `up` until 830.
local BEND = { down = { swap = 700, over = 1850 }, up = { swap = 200, over = 1600 } } -- ms
local STAND = vector3(0.15, 0.62, 0.0) -- the box from the player as they bend, props/boombox/anim.py
local WALK_MS, STUCK_MS, TURN_MS = 4000, 700, 800
local STEP = 0.2 -- meters above or below their feet the bend still fits
local NEAR, REACH, USE, GROUND = 80.0, 3.0, 2.0, 5.0 -- meters

local boxes = {} ---@type table<integer, { entity: integer, ped: integer, step: table }> in players' hands, by server id
local shown = {} ---@type table<integer, { entity: integer, zone: integer | string }> on the ground
local placed = {} ---@type table<integer, { id: integer, x: number, y: number, z: number, heading: number, bucket: integer }>
local holders = {} ---@type table<integer, integer> the server id of who has each one, or had it last
-- What players in view had in hand at the last look, false for nothing. A bag costs as much to read as some thirty
-- natives, so it is read again only when it changes (the server sets it) or the player comes back into view.
local read = {} ---@type table<integer, integer | false>
AddStateBagChangeHandler(KEY, nil, function(bagName)
    local id = tonumber(bagName:match('^player:(%d+)$'))
    if id then read[id] = nil end
end)
local clip, ground, anyCarried, keepStep
local busy, bending = false, false

---The one in the player's own hand.
---@return integer?
function Boombox.carried()
    return LocalPlayer.state[KEY]
end

function Boombox.busy()
    return busy
end

local function spot(box)
    return vector3(box.x, box.y, box.z)
end

---@return vector3?
function Boombox.where(id)
    if placed[id] then return spot(placed[id]) end
    local holder = holders[id]
    if not holder or Player(holder).state[KEY] ~= id then return end
    local player = GetPlayerFromServerId(holder)
    if player ~= -1 then return GetEntityCoords(GetPlayerPed(player)) end
end

---@return boolean
function Boombox.inReach(id)
    if Boombox.carried() == id then return true end
    return placed[id] ~= nil and #(GetEntityCoords(PlayerPedId()) - spot(placed[id])) <= REACH
end

local function drop(id)
    Props.remove(boxes[id].entity)
    boxes[id] = nil
end

local function give(id, ped)
    local box = boxes[id]
    if box and box.ped == ped and DoesEntityExist(box.entity) then return end
    if box then drop(id) end
    local entity = Props.spawn(MODEL, ped)
    if not entity then return end
    AttachEntityToEntity(entity, ped, GetPedBoneIndex(ped, HAND), AT.x, AT.y, AT.z, TURN.x, TURN.y, TURN.z,
        false, false, false, false, 2, true)
    boxes[id] = { entity = entity, ped = ped, step = { gap = 0.0, speed = 0.0, pace = PACE.walk, stride = 0.0, sure = 0.0 } }
    keepStep()
end

local function sexOf(ped)
    return GetEntityModel(ped) == FEMALE and '_f' or '_m'
end

local function ahead(ped, foot)
    local at = GetPedBoneCoords(ped, foot, 0.0, 0.0, 0.0)
    return GetOffsetFromEntityGivenWorldCoords(ped, at.x, at.y, at.z).y
end

-- The game doesn't tell how far into a stride a ped is, its feet do, by how far the right one is ahead of the left one
-- and how fast that changes: 0.0 as it passes, 0.25 at its furthest. Standing they're too close to tell (`sure`).
local function readFeet(ped, step, dt)
    local gap = ahead(ped, RIGHT) - ahead(ped, LEFT)
    step.speed = step.speed + ((gap - step.gap) / dt - step.speed) * math.min(dt / 0.04, 1.0)
    step.gap = gap
    local change = step.speed / (step.pace * 2 * math.pi)
    step.stride = math.atan(gap, change) / (2 * math.pi) % 1.0
    step.sure = math.min(math.sqrt(gap * gap + change * change) / 0.5, 1.0)
end

-- The clips are one stride long. Left alone they drift from the legs, and the arm swings to its own beat.
keepStep = TR.utils.loop(function()
    local dt = math.max(GetFrameTime(), 0.001)
    for _, box in pairs(boxes) do
        local ped, step, sex = box.ped, box.step, sexOf(box.ped)
        readFeet(ped, step, dt)
        for move, pace in pairs(PACE) do
            if IsEntityPlayingAnim(ped, DICT, move .. sex, 3) then
                if step.move ~= move then step.move, step.pace = move, pace end
                local behind = ((step.stride - GetEntityAnimCurrentTime(ped, DICT, move .. sex) + 0.5) % 1.0 - 0.5) * step.sure
                step.pace = TR.math.clamp(step.pace + behind * 8 * dt, 0.6, 1.8)
                SetEntityAnimSpeed(ped, DICT, move .. sex,
                    TR.math.clamp(step.pace + behind * 3, 0.2, 2.2) * GetAnimDuration(DICT, move .. sex))
            end
        end
    end
    return next(boxes) and 0
end)

local function standFor(at, heading)
    local a = math.rad(heading)
    local c, s = math.cos(a), math.sin(a)
    return at - vector3(STAND.x * c - STAND.y * s, STAND.x * s + STAND.y * c, 0.0)
end

local function away(ped, spot)
    local gap = GetEntityCoords(ped) - spot
    return #vector3(gap.x, gap.y, 0.0)
end

local function walkTo(ped, spot, heading)
    if away(ped, spot) > 0.05 then
        TaskGoStraightToCoord(ped, spot.x, spot.y, GetEntityCoords(ped).z, 1.0, WALK_MS, heading, 0.3)
        local best, since = math.huge, GetGameTimer()
        TR.utils.waitFor(function()
            local left = away(ped, spot)
            if left < best - 0.02 then best, since = left, GetGameTimer() end
            return left < 0.05 or GetGameTimer() - since > STUCK_MS
        end, WALK_MS)
    end
    TaskAchieveHeading(ped, heading, TURN_MS)
    TR.utils.waitFor(function()
        return math.abs((GetEntityHeading(ped) - heading + 180.0) % 360.0 - 180.0) < 3.0
    end, TURN_MS)
end

local function ask(name, ...)
    local ok, problem = TR.callback.await(name, ...)
    if not ok then TR.notify.send({ description = t(TR.locale.has(problem or '') and problem or 'retry'), type = 'info' }) end
    return ok
end

---Asks the server on the way, so the box changes between the hand and the ground while the clip keeps it still.
local function bend(way, at, heading, ...)
    local ped = PlayerPedId()
    if math.abs(at.z - GetEntityCoords(ped).z + 1.0) > STEP or not TR.stream.anim(DICT) then
        return ask(...)
    end
    walkTo(ped, standFor(at, heading), heading)
    SetCurrentPedWeapon(ped, UNARMED, true)
    bending = true
    if clip then StopAnimTask(ped, DICT, clip, 4.0) end
    local name, over = way .. sexOf(ped), GetGameTimer() + BEND[way].over
    TaskPlayAnim(ped, DICT, name, 4.0, -4.0, -1, 0, 0.0, false, false, false)
    Wait(BEND[way].swap)
    if ask(...) then
        Wait(math.max(0, over - GetGameTimer()))
    else
        StopAnimTask(ped, DICT, name, 4.0)
    end
    bending = false
    TR.stream.release('anim', DICT)
end

local function putDown()
    if busy then return end
    busy = true
    local to = TR.place.prop({ models = { { name = MODEL } }, size = SIZE, label = t('ghost.boombox') })
    if to and Boombox.carried() then
        bend('down', to.coords, to.heading, 'tr_carplay:putDown', to.coords, to.heading)
    end
    busy = false
end

local function pickUp(id)
    local box = placed[id]
    if busy or not box then return end
    busy = true
    local ped, at = PlayerPedId(), spot(box)
    local front, back = box.heading, (box.heading + 180.0) % 360.0
    local nearest = away(ped, standFor(at, back)) < away(ped, standFor(at, front)) and back or front
    bend('up', at, nearest, 'tr_carplay:pickUp', id)
    busy = false
end

local function hide(id)
    TR.target.removeZone(shown[id].zone)
    Props.remove(shown[id].entity)
    shown[id] = nil
end

local function show(id, box)
    if shown[id] then return end
    local entity = Props.spawn(MODEL, PlayerPedId())
    if not entity then return end
    SetEntityCoordsNoOffset(entity, box.x, box.y, box.z, false, false, false)
    SetEntityHeading(entity, box.heading)
    FreezeEntityPosition(entity, true)
    SetEntityCollision(entity, true, true)
    shown[id] = { entity = entity, zone = TR.target.addSphereZone({
        coords = spot(box) + vector3(0.0, 0.0, SIZE.z / 2), radius = 0.6,
        options = {
            {
                name = 'tr_carplay:open', icon = 'fa-solid fa-music', label = t('target.open'), distance = USE,
                canInteract = function() return not busy end,
                onSelect = function() CreateThread(function() Stereo.open(id) end) end,
            },
            {
                name = 'tr_carplay:pickUp', icon = 'fa-solid fa-hand', label = t('target.pickUp'), distance = USE,
                canInteract = function() return not busy and not Boombox.carried() end,
                onSelect = function() CreateThread(function() pickUp(id) end) end,
            },
        },
    }) }
end

local draw = TR.utils.loop(function()
    local carried, active = {}, {}
    for _, player in ipairs(GetActivePlayers()) do
        local id = GetPlayerServerId(player)
        active[id] = true
        if read[id] == nil then read[id] = Player(id).state[KEY] or false end
        local box = read[id]
        if box then
            carried[id], holders[box] = true, id
            give(id, GetPlayerPed(player))
        end
    end
    for id in pairs(read) do
        if not active[id] then read[id] = nil end
    end

    local here = GetEntityCoords(PlayerPedId())
    local near = {}
    for id, box in pairs(placed) do
        if box.bucket == Boombox.bucket and #(spot(box) - here) < NEAR then
            near[id] = true
            show(id, box)
        end
    end

    -- Last, so one that changes between the hand and the ground is never gone in between.
    for id in pairs(boxes) do
        if not carried[id] then drop(id) end
    end
    for id in pairs(shown) do
        if not near[id] then hide(id) end
    end
    return (anyCarried() or next(boxes) or next(placed) or next(shown)) and 250
end)

-- It waits for the first step to show, and goes by the speed: while a ped speeds up the game says walk, run and walk.
local function clipFor(ped, step)
    local name = 'hold'
    local moving = IsPedWalking(ped) or IsPedRunning(ped) or IsPedSprinting(ped)
    if moving and step and (step.sure > 0.7 or clip ~= 'hold' .. sexOf(ped)) then
        name = GetEntitySpeed(ped) > (clip == 'run' .. sexOf(ped) and 2.6 or 3.0) and 'run' or 'walk'
    end
    return name .. sexOf(ped)
end

local function handsBusy(ped)
    return IsPedInAnyVehicle(ped, true) or IsPedSwimming(ped) or GetSelectedPedWeapon(ped) ~= UNARMED or TR.player.isDowned()
end

-- A target can't have an option for the ground, so while the player stands still there is a zone of it around them.
local function offerGround(ped)
    local standing = not busy and IsPedStill(ped)
    if standing and not ground then
        ground = TR.target.addSphereZone({
            coords = GetEntityCoords(ped), radius = GROUND, drawSprite = false,
            options = { {
                name = 'tr_carplay:putDown', icon = 'fa-solid fa-arrow-down', label = t('target.putDown'), distance = GROUND,
                onSelect = function() CreateThread(putDown) end,
            } },
        })
    elseif not standing and ground then
        TR.target.removeZone(ground)
        ground = nil
    end
end

local function letGo()
    if ground then TR.target.removeZone(ground) end
    ground = nil
    if not clip then return end
    StopAnimTask(PlayerPedId(), DICT, clip, 4.0)
    SetPlayerSprint(PlayerId(), true)
    TR.stream.release('anim', DICT)
    clip = nil
end

local carry = TR.utils.loop(function()
    if not Boombox.carried() then return letGo() end
    if bending then return 100 end
    local ped = PlayerPedId()
    if not clip then
        if not TR.stream.anim(DICT) then return end
        SetCurrentPedWeapon(ped, UNARMED, true)
        SetPlayerSprint(PlayerId(), false) -- at a sprint the box goes through the leg
    elseif handsBusy(ped) then
        TriggerServerEvent('tr_carplay:stow')
        return 500
    end
    local box = boxes[GetPlayerServerId(PlayerId())]
    local wanted = clipFor(ped, box and box.step)
    if clip ~= wanted or not IsEntityPlayingAnim(ped, DICT, wanted, 3) then
        clip = wanted
        TaskPlayAnim(ped, DICT, clip, FADE_IN, FADE_OUT, -1, LOOP, box and box.step.stride or 0.0, false, false, false)
    end
    offerGround(ped)
    return 50
end)

anyCarried = TR.player.watchState(KEY, function(id, box)
    holders[box] = id
    draw()
    if id == GetPlayerServerId(PlayerId()) then carry() end
end)

local function take(list)
    placed = {}
    for _, box in ipairs(list or {}) do placed[box.id] = box end
    draw()
end

AddStateBagChangeHandler(PLACED, 'global', function(_, _, list) take(list) end)
take(GlobalState[PLACED])

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for id in pairs(boxes) do drop(id) end
    for id in pairs(shown) do hide(id) end
    letGo()
end)
