T.resource = 'tr_carplay'
local KEY = 'tr_carplay:car'
local CAR, ID = 100, 101
local threads = {}
function CreateThread(fn) threads[#threads + 1] = coroutine.create(fn) end
function Wait() coroutine.yield() end
local bags = {}
function Entity(entity)
    bags[entity] = bags[entity] or { set = function(self, key, value) self[key] = value end }
    return { state = bags[entity] }
end
function NetworkGetNetworkIdFromEntity(car) return car + 1 end

-- The server: who may do what.
T.boot('server', {})
local seats, owner, locked, keys = { [1] = -1, [2] = 0 }, 3, nil, true
function GetVehiclePedIsIn(ped) return seats[ped] and CAR or 0 end
function GetPedInVehicleSeat(_, seat)
    for ped, at in pairs(seats) do
        if at == seat then return ped end
    end
    return 0
end
function NetworkGetEntityOwner() return owner end
TR.keys = {
    hasKeys = function() return keys end,
    setLocked = function(src, car, on) locked = { src = src, car = car, on = on } end,
}
assert(load(LoadResourceFile(T.resource, 'config.lua')))()
assert(load(LoadResourceFile(T.resource, 'server/car.lua')))()

T.timer = 0
local function ask(src, id, action, place, on)
    T.timer = T.timer + 500
    T.fromClient(src, '__tr_cb:tr_carplay:car', T.resource, 1, id, action, place, on)
    local args = T.clientEvents[#T.clientEvents].args
    if not args[2] then return false, args[3] end
    return args[3], args[4]
end
local function handed() return T.clientEvents[#T.clientEvents - 1] end

T.check('the driver locks the car, through the keys script', ask(1, ID, 'lock', '', true)
    and locked.src == 1 and locked.car == CAR and locked.on == true)
local ok, problem = ask(2, ID, 'lock', '', false)
T.check('a passenger does not', not ok and problem == 'carDriver' and locked.on == true)
T.check('a passenger rolls down their own window', ask(2, ID, 'window', 'fr', true) and bags[CAR][KEY].windows.fr == true)
ok, problem = ask(2, ID, 'door', 'fl', true)
T.check("but not the driver's door", not ok and problem == 'carDriver')
T.check('and opens their own', ask(2, ID, 'door', 'fr', true))
local event = handed()
T.check("by the game that moves the car", event.name == 'tr_carplay:car' and event.target == 3 and event.args[2] == 'door' and event.args[3] == 'fr')
T.check('only a place has a window', not ask(1, ID, 'window', 'hood', true))
T.check('a door needs a place', not ask(1, ID, 'door', '', true))
ok, problem = ask(4, ID, 'door', 'fl', true)
T.check('nobody from outside', not ok and problem == 'seat')
ok, problem = ask(1, ID + 1, 'lock', '', true)
T.check('nor another car', not ok and problem == 'seat')
T.check('nothing it does not know', not ask(1, ID, 'explode', '', true))
keys = false
ok, problem = ask(1, ID, 'engine', '', true)
T.check('no engine without the keys', not ok and problem == 'noKeys')
T.check('it turns off without them', ask(1, ID, 'engine', '', false) and handed().args[4] == false)
T.check('hazards kept for everyone, next to the window', ask(1, ID, 'hazards', '', true) and bags[CAR][KEY].hazards and bags[CAR][KEY].windows.fr)
owner = -1
T.check('a car nobody moves takes it from the driver', ask(1, ID, 'lights', '', true) and handed().target == 1)

-- The client: what the app sees, and what changes the car.
T.boot('client', {})
local function encode(value)
    if type(value) ~= 'table' then return tostring(value) end
    local names, out = {}, {}
    for name in pairs(value) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do out[#out + 1] = name .. '=' .. encode(value[name]) end
    return '{' .. table.concat(out, ',') .. '}'
end
json.encode = encode
bags = {}
local ratio, intact, done, onBag = { [0] = 0.0 }, { [1] = false }, {}, nil
local function did(name) return function(...) done[#done + 1] = { name, ... } end end
function GetVehiclePedIsIn() return CAR end
function GetPedInVehicleSeat(_, seat) return seat == -1 and 1 or 0 end
function GetEntityModel() return 7 end
function GetDisplayNameFromVehicleModel() return 'COMET2' end
function GetLabelText() return 'Comet' end
function GetIsDoorValid(_, index) return index == 0 or index == 1 or index == 4 or index == 5 end
function IsVehicleDoorDamaged(_, index) return index == 5 end
function GetVehicleDoorAngleRatio(_, index) return ratio[index] or 0.0 end
function GetEntityBoneIndexByName(_, bone) return (bone == 'window_lf' or bone == 'window_rf') and 3 or -1 end
function IsVehicleWindowIntact(_, index) return intact[index] ~= false end
function GetVehicleLightsState() return 1, 0, 1 end
function GetVehicleEngineHealth() return 950.0 end
function GetVehicleBodyHealth() return 600.0 end
function GetIsVehicleEngineRunning() return true end
function GetVehicleDoorLockStatus() return 1 end
function IsVehicleAConvertible() return false end
function NetworkDoesEntityExistWithNetworkId() return true end
function NetToVeh(id) return id - 1 end
function GetEntityFromStateBagName(name) return name == 'entity:101' and CAR or 0 end
function AddStateBagChangeHandler(key, _, fn) if key == KEY then onBag = fn end end
SetVehicleDoorOpen, SetVehicleDoorShut, SetVehicleEngineOn, SetVehicleLights = did('open'), did('shut'), did('engine'), did('lights')
LowerConvertibleRoof, RaiseConvertibleRoof, RollDownWindow, RollUpWindow = did('lower'), did('raise'), did('down'), did('up')
SetVehicleIndicatorLights, SetVehicleInteriorlight = did('indicator'), did('interior')
TR.keys = { plate = function() return '07CMT221' end }
local timers, far = {}, false
function SetTimeout(ms, fn) timers[#timers + 1] = { ms = ms, fn = fn } end
function GetWorldPositionOfEntityBone() return vector3(1.0, 0.5, 0.0) end
function GetGameplayCamRot() return vector3(0.0, 0.0, 0.0) end
Stereo = { pointAt = function() return { distance = 0.7, range = far and 1.0 or 0.06, pan = -0.6, enclosed = true } end }
local asked
TR.callback.await = function(...)
    asked = { ... }
    return false, 'carDriver'
end
assert(load(LoadResourceFile(T.resource, 'client/car.lua')))()

local function sent()
    local count = 0
    for _, message in ipairs(T.nuiMessages) do
        if message.action == 'car' then count = count + 1 end
    end
    return count
end
T.nui('carWatch', { on = true })
local watching = threads[#threads]
assert(coroutine.resume(watching))
local car = T.lastNui('car').data
T.check('the car by its name and plate', car.name == 'Comet' and car.plate == '07CMT221' and car.driver and car.seat == 'fl')
T.check('only the doors it has, a broken one as broken', car.doors.fl == 'closed' and car.doors.hood == 'closed' and car.doors.rl == nil and car.doors.trunk == 'broken')
T.check('its windows, a broken one as broken', car.windows.fl == 'up' and car.windows.fr == 'broken' and car.windows.rl == nil)
T.check('the worse of engine and body', car.health == 0.6 and car.engine and not car.locked and car.lights and car.roof == nil)
assert(coroutine.resume(watching))
T.check('sent again only when something changed', sent() == 1)
ratio[0] = 0.4
Entity(CAR).state[KEY] = { windows = { fr = true }, hazards = true }
assert(coroutine.resume(watching))
car = T.lastNui('car').data
T.check('a door opening and a window rolled down', sent() == 2 and car.doors.fl == 'open' and car.windows.fr == 'down' and car.hazards)
T.nui('carWatch', { on = false })
assert(coroutine.resume(watching))
T.check('nothing runs once the app is closed', coroutine.status(watching) == 'dead')

T.check('a tap the server refuses says why', T.nui('car', { action = 'lock', on = true }).error == 'Only the driver can do that.')
T.check('asked for this car', asked[1] == 'tr_carplay:car' and asked[2] == ID and asked[3] == 'lock' and asked[4] == '' and asked[5] == true)

TriggerEvent('tr_carplay:car', ID, 'door', 'hood', true)
TriggerEvent('tr_carplay:car', ID, 'roof', '', false)
T.check('the game that moves the car opens the hood and raises the roof', done[1][1] == 'open' and done[1][3] == 4 and done[2][1] == 'raise')
-- In the game the bag takes the new value once its handlers have run.
local function bag(value)
    onBag('entity:101', KEY, value)
    Entity(CAR).state[KEY] = value
end
local function runs()
    local found = {}
    for _, message in ipairs(T.nuiMessages) do
        if message.action == 'window' then found[message.data.id] = message.data end
    end
    return found
end
local function fire()
    local due = timers
    timers = {}
    for _, timer in ipairs(due) do timer.fn() end
    return due
end
local function rolled()
    local seen = {}
    for _, call in ipairs(done) do seen[call[1] .. call[3]] = true end
    return seen
end

done, T.timer = {}, 10000
bag({ windows = { fl = true, fr = false }, hazards = false })
local seen, heard = rolled(), runs()
T.check('every game sets the hazards at once', seen.indicator0 and seen.indicator1 and #done == 2)
T.check('a window the app moves runs its motor first, heard from the seat', heard[CAR .. 'fl'] and heard[CAR .. 'fl'].down and heard[CAR .. 'fl'].start == 0
    and heard[CAR .. 'fl'].inside and heard[CAR .. 'fl'].pan == -0.6 and heard[CAR .. 'fr'] and heard[CAR .. 'fr'].down == false)
T.nui('carWatch', { on = true })
watching = threads[#threads]
assert(coroutine.resume(watching))
car = T.lastNui('car').data
T.check('the app sees them on their way', car.windows.fl == 'lowering' and car.windows.fr == 'raising')
local due = fire()
T.check('the glass changes on the thump at the end of each run', #due == 2 and (due[1].ms == 2980 or due[1].ms == 3200) and rolled().down0 and rolled().up1)
assert(coroutine.resume(watching))
T.check('and then the app sees it there', T.lastNui('car').data.windows.fl == 'down')
T.check('a window nobody touched stays as it is', not rolled().down2 and not rolled().up2 and #done == 4)

done, T.timer = {}, 20000
bag({ windows = { fl = false, fr = false } })
T.timer = 21600
bag({ windows = { fl = true, fr = false } })
due = fire()
local back = runs()[CAR .. 'fl']
T.check('turned back halfway, it only goes back as far as it came', due[1].ms == 3200 and due[2].ms == 1490 and math.abs(back.start - 1.49) < 0.001)
T.check('so only the last run changes the glass', #done == 1 and done[1][1] == 'down')

far, done, T.timer = true, {}, 30000
local before = #T.nuiMessages
bag({ windows = { fl = false, fr = false } })
fire()
T.check('nobody out of earshot hears it, and their game still changes the glass', #T.nuiMessages == before and done[1][1] == 'up')
T.nui('carWatch', { on = false })
T.done('tr_carplay/car')
