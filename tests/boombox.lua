T.resource = 'tr_carplay'
local KEY, PLACED, threads = 'tr_carplay:boombox', 'tr_carplay:boomboxes', {}
function Wait() coroutine.yield() end
function CreateThread(fn) threads[#threads + 1] = coroutine.create(fn) end
local function pass(times)
    for _ = 1, times or 1 do
        for i = #threads, 1, -1 do
            if coroutine.status(threads[i]) == 'dead' then table.remove(threads, i) else assert(coroutine.resume(threads[i])) end
        end
    end
end

local bags, boxReads = {}, {}
local function bag(id)
    bags[id] = bags[id] or { set = function(self, key, value) self[key] = value end }
    local raw = bags[id]
    return { state = setmetatable({}, {
        __index = function(_, key)
            if key == KEY then boxReads[id] = (boxReads[id] or 0) + 1 end
            return raw[key]
        end,
        __newindex = raw,
    }) }
end
Player = bag
GlobalState = {}

T.boot('server', {})
local cars, items, use, stored = {}, { [1] = 1, [2] = 1, [3] = 1 }, nil, nil
function GetVehiclePedIsIn(ped) return cars[ped] or 0 end
function GetPlayers() return { '1', '2', '3' } end
function GetPlayerIdentifierByType() end
function GetResourceKvpString(key) return key == PLACED and key or nil end
function SetResourceKvp(key, value) if key == PLACED then stored = value end end
json.encode = function(value) return value end
local decode = json.decode
json.decode = function(text)
    if text ~= PLACED then return decode(text) end
    return { { id = -40, x = 900.0, y = 0.0, z = 0.0, heading = 90.0, bucket = 0 } }
end
assert(load(LoadResourceFile(T.resource, 'config.lua')))()
local full = false
TR.inventory = {
    onUse = function(name, fn) use = name == 'boombox' and fn end,
    hasItem = function(src) return (items[src] or 0) > 0 end,
    canCarry = function() return not full end,
    addItem = function(src) items[src] = (items[src] or 0) + 1 return true end,
    removeItem = function(src)
        if (items[src] or 0) < 1 then return false end
        items[src] = items[src] - 1
        return true
    end,
}
TR.player = { isDowned = function(src) return src == 9 end }
T.coords = { [1] = vector3(0, 0, 1), [2] = vector3(0, 2, 1), [3] = vector3(60, 0, 1) }
for _, file in ipairs({ 'main', 'boombox' }) do assert(load(LoadResourceFile(T.resource, 'server/' .. file .. '.lua')))() end
local clock = threads[1]
threads = {}

local function request(src, action, ...)
    T.timer = T.timer + 600
    T.fromClient(src, '__tr_cb:tr_carplay:' .. action, T.resource, 123, ...)
    local args = T.clientEvents[#T.clientEvents].args
    if not args[2] then return false, args[3] end
    return args[3], args[4], args[5]
end
local mix = { mode = 'bass', volume = 60, sub = 80, rattle = 42, eq = { 4, 5, 2, -2, -1, 0, 1, 0, 1, 1 } }
local function control(src, id, action, track) return request(src, 'control', id, action, track or '', mix, 0) end

local old = GlobalState[PLACED][1]
T.check('the ones on the ground are back after a restart', old.x == 900.0 and old.id < 0)

use(1)
local id = bags[1][KEY]
T.check('the item takes it in the hand', id < 0 and id ~= old.id)
pass(2)
T.check('stays while they have the item', bags[1][KEY] == id)
use(1)
T.check('again puts it away', bags[1][KEY] == nil)
cars[2] = 50
use(2)
use(9)
T.check('not in a car or when down', not (bags[2] and bags[2][KEY]) and not (bags[9] and bags[9][KEY]))
T.check('and they are told', #T.clientEvents == 2 and T.clientEvents[2].args[1].description:find('boombox'))
cars[2] = nil
use(1)
items[1] = 0
pass(2)
T.check('goes with the item', bags[1][KEY] == nil)
items[1] = 1
use(1)
T.fromClient(1, 'tr_carplay:stow')
T.check('their game can put it away', bags[1][KEY] == nil)

use(1)
id = bags[1][KEY]
local ok, entry = control(1, id, 'play', 'yt:fHI8X4OXluQ')
T.check('plays from the hand', ok and entry.id == id and entry.owner == 1)
T.check('nobody else changes it there', select(2, control(2, id, 'play', 'yt:fHI8X4OXluQ')) == 'far')
local heard = request(2, 'nearby')
T.check('people near hear it', #heard == 1 and heard[1].id == id)
T.coords[3] = vector3(95, 0, 1)
T.check('not as far as a car', #request(3, 'nearby') == 0)
T.coords[3] = vector3(60, 0, 1)
T.check('further than that they do', #request(3, 'nearby') == 1)

T.check('not put down far away', select(2, request(1, 'putDown', vector3(8, 0, 0), 0.0)) == 'far' and items[1] == 1)
T.check('nor without one', not request(2, 'putDown', vector3(0, 1, 0), 0.0) and items[2] == 1)
T.check('put down', request(1, 'putDown', vector3(1, 0, 0), 45.0) and items[1] == 0 and bags[1][KEY] == nil)
local box
for _, one in ipairs(GlobalState[PLACED]) do if one.id == id then box = one end end
T.check('every game sees where', box and box.x == 1 and box.heading == 45.0 and #stored == 2)
heard = request(3, 'nearby')
T.check('the music plays on', #heard == 1 and heard[1].session == entry.session)
T.check('anyone next to it uses it', control(2, id, 'pause') and request(2, 'queue', id, 'add', 'yt:fHI8X4OXluQ'))
T.check('from over there only who put it on changes the song', select(2, control(3, id, 'next', 'yt:fHI8X4OXluQ')) == 'far')
T.coords[1] = vector3(500, 0, 1)
T.check('whose songs go on from far away', control(1, id, 'next', 'yt:fHI8X4OXluQ') and #request(1, 'nearby') == 1)
T.coords[1] = vector3(0, 0, 1)

T.buckets = { [2] = 4 }
T.check('not from another bucket', select(2, control(2, id, 'pause')) == 'far' and select(2, request(2, 'pickUp', id)) == 'far')
T.check('which they are told', select(3, request(2, 'nearby')) == 4)
T.buckets = nil
T.check('not picked up from afar', select(2, request(3, 'pickUp', id)) == 'far' and items[3] == 1)
T.check('a car is not one', not request(2, 'pickUp', 101))
full = true
T.check('nor without room', select(2, request(2, 'pickUp', id)) == 'noRoom' and #GlobalState[PLACED] == 2)
full = false
use(2)
T.check('nor with one in the hand', select(2, request(2, 'pickUp', id)) == 'handsBusy')
use(2)
T.check('picked up', request(2, 'pickUp', id) and bags[2][KEY] == id and items[2] == 2 and #GlobalState[PLACED] == 1)
T.check('once', not request(1, 'pickUp', id) and items[1] == 0)
heard = request(3, 'nearby')
T.check('still playing in the hand', #heard == 1 and heard[1].id == id)

source = 1
TriggerEvent('playerDropped')
T.check('someone who hears it keeps the songs coming', control(2, id, 'pause') and select(2, control(2, id, 'resume')).owner == 2)
assert(coroutine.resume(clock))
T.timer = T.timer + 60000 * 13
assert(coroutine.resume(clock))
T.check('plays on while someone hears it', #request(3, 'nearby') == 1)
T.check('turned off', request(2, 'off', id) and #request(3, 'nearby') == 0)
control(2, id, 'play', 'yt:fHI8X4OXluQ')
use(2)
T.check('putting it away turns it off', #request(3, 'nearby') == 0)

use(2)
id = bags[2][KEY]
request(2, 'putDown', vector3(0, 2, 0), 0.0)
T.coords[2] = vector3(0, 2, 1)
control(2, id, 'play', 'yt:fHI8X4OXluQ')
for src = 1, 3 do T.coords[src] = vector3(2000, 0, 0) end
assert(coroutine.resume(clock))
T.timer = T.timer + 60000 * 13
assert(coroutine.resume(clock))
for src = 1, 3 do T.coords[src] = vector3(0, 2, 1) end
T.check('quiet after a while alone, but still there', #request(2, 'nearby') == 0 and #GlobalState[PLACED] == 2)

use(3)
for _, fn in ipairs(T.handlers.onResourceStop) do fn(T.resource) end
T.check('nothing is left in a hand when the script stops', bags[3][KEY] == nil)

bags, threads, GlobalState = {}, {}, {}
T.coords, T.timer = {}, 0
local onBag, onPlaced = {}, nil
function AddStateBagChangeHandler(key, filter, fn)
    if key == KEY then onBag[#onBag + 1] = fn end
    if key == PLACED and filter == 'global' then onPlaced = fn end
end
local inView = { 0, 1 }
function GetActivePlayers() return inView end
function GetPlayerServerId(player) return player + 10 end
function GetPlayerFromServerId(id) return id - 10 end
function GetPlayerPed(player) return player + 500 end
function PlayerId() return 0 end
function PlayerPedId() return 500 end
function GetHashKey(name) return name end
function joaat() return 0 end
function GetControlInstructionalButton() return 't_F9' end
T.exports.es_extended = { getSharedObject = function() return {} end }
T.exports.tr_ui = { notify = function() end }
T.boot('client', { es_extended = 'started', tr_ui = 'started' })
local made, gone, attached, playing, speed, weapon, sprint = 0, {}, {}, nil, 'still', 'WEAPON_UNARMED', true
TR.stream.model, TR.stream.anim, TR.stream.release = function(m) return m end, function() return true end, function() end
TR.player.isDowned = function() return false end
local zones, zoneCount = {}, 0
TR.target = {
    addSphereZone = function(data)
        zoneCount = zoneCount + 1
        zones[zoneCount] = data
        return zoneCount
    end,
    removeZone = function(zone) zones[zone] = nil end,
}
local function option(name)
    for _, zone in pairs(zones) do
        for _, one in ipairs(zone.options) do
            if one.name == 'tr_carplay:' .. name and (not one.canInteract or one.canInteract()) then return one end
        end
    end
end
local at, solid = {}, {}
function CreateObjectNoOffset() made = made + 1 return made end
function SetEntityCollision(entity, on) solid[entity] = on end
function SetEntityCoordsNoOffset(entity, x, y, z) at[entity] = vector3(x, y, z) end
function SetEntityHeading() end
function FreezeEntityPosition() end
function DoesEntityExist(entity) return entity ~= nil and not gone[entity] end
function DeleteEntity(entity) gone[entity] = true end
function GetPedBoneIndex(_, bone) return bone end
function AttachEntityToEntity(entity, ped, bone) attached[entity] = { ped = ped, bone = bone } end
function GetEntityModel(ped) return ped == 500 and 'mp_f_freemode_01' or 'mp_m_freemode_01' end
function IsPedStill() return speed == 'still' end
function IsPedWalking() return speed == 'walk' end
function IsPedRunning() return speed == 'run' end
function IsPedSprinting() return false end
function IsPedInAnyVehicle() return false end
function IsPedSwimming() return false end
local heading = 0.0
function GetEntityHeading() return heading end
function TaskGoStraightToCoord(ped, x, y, z) T.coords[ped] = vector3(x, y, z) end
function TaskAchieveHeading(_, to) heading = to end
function GetSelectedPedWeapon() return weapon end
function SetCurrentPedWeapon(_, name) weapon = name end
function SetPlayerSprint(_, on) sprint = on end
function IsEntityPlayingAnim(_, _, clip) return playing == clip end
local bent
local into, rate = 0.0, 1.0
function TaskPlayAnim(_, _, clip, _, _, _, flag, start)
    if flag == 33 then playing, into, rate = clip, start, 1.0 else bent = clip end
end
function GetAnimDuration() return 1.1 end
function GetEntityAnimCurrentTime() return into end
function SetEntityAnimSpeed(_, _, _, to) rate = to end
function GetFrameTime() return 0.02 end
function GetEntitySpeed() return ({ still = 0.0, walk = 1.7, run = 4.7 })[speed] end
local strideMs, stepping = 900, false
function GetOffsetFromEntityGivenWorldCoords(_, x, y, z) return y and vector3(x, y, z) or vector3(0, 0, 0) end
function GetPedBoneCoords(_, foot)
    return vector3(0, stepping and math.sin(T.timer / strideMs * math.pi * 2) * (foot == 52301 and 0.4 or -0.4) or 0, 0)
end
function StopAnimTask() playing = nil end
function RegisterKeyMapping() end
function IsNuiFocused() return T.focus[1] end
function IsEntityDead() return false end
function GetGameplayCamRot() return vector3(0, 0, 0) end
function NetworkIsPlayerTalking() return false end
function ShouldUseMetricMeasurements() return true end
LocalPlayer = bag(10)
cars = {}
Config.screen = 'window'
local asked, reply = nil, true
TR.callback.trigger = function() end
for _, file in ipairs({ 'props', 'screen', 'place', 'car', 'main', 'boombox' }) do
    assert(load(LoadResourceFile(T.resource, 'client/' .. file .. '.lua')))()
end
local scenes = threads[2]
threads = { table.unpack(threads, 3) }
TR.callback.await = function(name, ...)
    asked = { name = name, ... }
    return reply, reply == true and { id = -5, revision = 1, session = 1, track = 'yt:fHI8X4OXluQ', position = 0, owner = 11 } or 'far'
end
local function point()
    assert(coroutine.resume(scenes))
    return T.lastNui('scene').data.points[1]
end
local function set(id, value)
    for _, fn in ipairs(onBag) do fn('player:' .. id, KEY, value) end
    bag(id).state[KEY] = value
end
local function place(list)
    GlobalState[PLACED] = list
    onPlaced('global', PLACED, list)
end

pass(3)
T.check('nothing runs while there is none', #threads == 0)
weapon = 'WEAPON_PISTOL'
T.commands.carplay()
T.check('F9 does nothing without a car or one', not T.focus[1])
set(10, -5)
pass(2)
T.check('in the right hand', made == 1 and attached[1].ped == 500 and attached[1].bone == 28422)
T.check('a woman stands with it', playing == 'hold_f' and weapon == 'WEAPON_UNARMED' and not sprint)

T.commands.carplay()
T.check('F9 opens its stereo', T.focus[1] and T.lastNui('open').data.id == -5 and not T.lastNui('open').data.dash)
T.check('on its own, not as CarPlay', not T.lastNui('open').data.carplay and not T.lastNui('open').data.movable)
T.check('and plays on it', T.nui('control', { id = -5, action = 'play', track = 'yt:fHI8X4OXluQ' }).ok and asked[1] == -5)
T.check('not on one out of reach', T.nui('control', { id = -6, action = 'play' }).error:find('boombox'))
local mine = point()
T.check('heard in full in their own hand', mine.open and mine.own and mine.distance == 0 and not mine.enclosed)
T.commands.carplay()
T.check('F9 closes it', not T.focus[1])

speed = 'walk'
pass(2)
T.check('the arm waits for the first step', playing == 'hold_f')
local function offStep(ms)
    for _ = 1, ms / 20 do
        T.timer = T.timer + 20
        into = (into + 0.02 * rate / 1.1) % 1.0
        pass()
    end
    return math.abs((into - T.timer / strideMs + 0.5) % 1.0 - 0.5)
end
stepping = true
T.check('walks with it, in step from the start', offStep(400) < 0.06 and playing == 'walk_f' and not option('putDown'))
into = (T.timer / strideMs + 0.5) % 1.0
T.check('the arm gets in step with the feet', offStep(1800) < 0.05)
strideMs = 1200
T.check('and stays there at another pace', offStep(3600) < 0.05 and math.abs(rate - 1.1 / 1.2) < 0.1)
speed, strideMs = 'run', 660
pass()
T.check('runs with it', playing == 'run_f')
T.check('in step too', offStep(1400) < 0.05)
playing = nil
pass()
T.check('holds it again after a fall', playing == 'run_f')
set(11, -6)
pass()
T.check('another player has one too, without our arm', made == 2 and attached[2].ped == 501 and playing == 'run_f')
inView[3] = 2
pass(3)
T.check('a player with nothing in hand has their bag read once, not at every look', boxReads[12] == 1)
inView[3] = nil

speed = 'still'
pass()
T.check('the ground is a target while they stand still', option('putDown'))
local label, spot
TR.place = { prop = function(opts)
    label = opts.label
    return spot
end }
asked = nil
option('putDown').onSelect()
pass(2)
T.check('given up', label == 'Put the boombox down' and not asked and not bent)
spot = { coords = vector3(1, 0, -1), heading = 30.0 }
option('putDown').onSelect()
T.timer = T.timer + 500
pass()
local stood = T.coords[500]
T.check('walks up to it', math.abs(math.sqrt((stood.x - 1) ^ 2 + stood.y ^ 2) - 0.638) < 0.001 and heading == 30.0)
T.check('bends down with it', bent == 'down_f' and not playing and not asked)
T.commands.carplay()
T.check('F9 waits for that', not T.focus[1])
pass()
T.check('put down where they aimed', asked.name == 'tr_carplay:putDown' and asked[1] == spot.coords and asked[2] == 30.0)
T.coords[500] = nil

Boombox.bucket = 0
local ground = { id = -5, x = 1.0, y = 0.0, z = -1.0, heading = 30.0, bucket = 0 }
place({ ground, { id = -7, x = 2.0, y = 0.0, z = -1.0, heading = 0.0, bucket = 3 }, { id = -8, x = 500.0, y = 0.0, z = 0.0, heading = 0.0, bucket = 0 } })
T.check('heard without a break', point() ~= nil)
set(10, nil)
pass(2)
T.check('on the ground, solid', made == 3 and at[3].x == 1.0 and solid[3] and gone[1] and not gone[2])
T.check('the arm is free again', playing == nil and sprint and not option('putDown'))
T.check('heard from there', point().distance > 1 and not point().own)
T.commands.carplay()
T.check('F9 is not for the one on the ground', not T.focus[1])
option('open').onSelect()
pass()
T.check('target opens it', T.focus[1] and T.lastNui('open').data.id == -5)
T.coords[500] = vector3(6, 0, 0)
point()
T.check('closes when they get away from it', not T.focus[1])
T.coords[500] = nil

asked, bent = nil, nil
option('pickUp').onSelect()
pass(2)
T.check('picked up with a bend', bent == 'up_f' and heading == 210.0 and asked.name == 'tr_carplay:pickUp' and asked[1] == -5)
set(10, -5)
T.check('not while they carry one', not option('pickUp'))
place({})
T.check('heard without a break again', point().own)
pass(2)
T.check('back in the hand', made == 4 and attached[4].ped == 500 and gone[3] and playing == 'hold_f' and not option('open'))
weapon = 'WEAPON_PISTOL'
pass()
T.check('a weapon puts it away', T.serverEvents[#T.serverEvents].name == 'tr_carplay:stow')
set(12, -9)
pass()
T.check('out of view, nobody holds it', attached[made].ped ~= 502)
inView[3] = 2
pass()
T.check('someone who comes into view with one in hand has it', attached[made].ped == 502)
set(12, nil)
pass()
T.check('and puts it away', gone[made])
inView[3] = nil
set(10, nil)
pass(2)
T.timer = T.timer + 5000
set(11, nil)
pass(3)
T.check('and nothing is left', gone[2] and gone[4] and next(zones) == nil and #threads == 0)
T.done('tr_carplay/boombox')
