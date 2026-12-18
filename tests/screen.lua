T.resource = 'tr_carplay'
T.boot('client', { tr_ui = 'started' })
T.exports.tr_ui = setmetatable({}, { __index = function() return function() end end })

function joaat(name)
    local hash = 0
    for i = 1, #name do hash = (hash * 31 + name:byte(i)) & 0x7fffffff end
    return hash
end

json.encode = function(value)
    if type(value) ~= 'table' then return type(value) == 'string' and ('%q'):format(value) or tostring(value) end
    local parts = {}
    for k, v in pairs(value) do
        parts[#parts + 1] = value[1] ~= nil and json.encode(v) or ('"%s":%s'):format(k, json.encode(v))
    end
    return (value[1] ~= nil and '[%s]' or '{%s}'):format(table.concat(parts, ','))
end

local CAR, OTHER, ID = 100, 200, 101
local threads, bags, kvp, deleted = {}, {}, {}, {}
local attached, models, made = {}, {}, 1000
local duis, messages, swaps, cams = {}, {}, {}, {}
local keys, answers = {}, {}

function CreateThread(fn) threads[#threads + 1] = coroutine.create(fn) end
function Wait() if coroutine.isyieldable() then coroutine.yield() end end
function SetTimeout(_, fn) fn() end
function IsNuiFocused() return T.focus[1] end
function RegisterKeyMapping() end
local onScreen = {}
function AddStateBagChangeHandler(key, _, fn) if key == 'tr_carplay:screen' then onScreen[#onScreen + 1] = fn end end
function GetEntityFromStateBagName(name) return tonumber(name:match('^entity:(%d+)$')) - 1 end
function PlayerPedId() return 1 end
function GetVehiclePedIsIn() return CAR end
function GetPedInVehicleSeat() return 1 end
function NetworkGetEntityIsNetworked() return true end
function NetworkGetNetworkIdFromEntity(car) return car + 1 end
function NetworkDoesEntityExistWithNetworkId() return true end
function NetToVeh(id) return id - 1 end
function IsEntityDead() return false end
function GetEntityModel(car) return car == 100 and joaat('sultan3') or joaat('unknowncar') end
function GetDisplayNameFromVehicleModel() return 'SULTAN3' end
function GetLabelText() return 'NULL' end
function GetEntitySpeed() return 0.0 end
function GetVehicleNumberOfPassengers() return 0 end
function IsVehicleSeatFree() return false end
function ShouldUseMetricMeasurements() return true end
function IsThisModelACar(model) return model ~= joaat('bmx') end
function GetGamePool() return { CAR, OTHER } end
local spotReads = 0
function Entity(car)
    bags[car] = bags[car] or {}
    local bag = bags[car]
    return { state = setmetatable({ set = function(_, key, value) bag[key] = value end }, { __index = function(_, key)
        if key == 'tr_carplay:screen' then spotReads = spotReads + 1 end
        return bag[key]
    end }) }
end
function GetFinalRenderedCamCoord() return vector3(0, 0, 0) end
function CreateObjectNoOffset(hash)
    made = made + 1
    models[made] = hash
    return made
end
function DeleteEntity(entity) deleted[entity] = true end
function DoesEntityExist(entity) return entity ~= nil and entity ~= 0 and not deleted[entity] end
function SetEntityCollision() end
function AttachEntityToEntity(entity, to, _, x, y, z, rx, ry, rz) attached[entity] = { to = to, at = vector3(x, y, z), rot = vector3(rx, ry, rz) } end
local hour, interior = 12, 0
function GetClockHours() return hour end
function GetClockMinutes() return 0 end
function GetInteriorFromEntity() return interior end
function PlayerId() return 0 end
function GetPlayerServerId() return 1 end
function GetActiveScreenResolution() return 1920, 1080 end
function CreateDui(url, width, height)
    duis[#duis + 1] = { url = url, width = width, height = height }
    return #duis
end
function GetDuiHandle(dui) return dui end
function CreateRuntimeTxd(name) return name end
function CreateRuntimeTextureFromDuiHandle() end
function AddReplaceTexture(_, name, txd) swaps[name] = txd end
function RemoveReplaceTexture(name) swaps[name] = nil end
local lights = {}
function SendDuiMessage(dui, text)
    local message = json.decode(text)
    if message.action == 'light' then lights[#lights + 1] = message.data
    else messages[#messages + 1] = { dui = dui, data = message.data } end
end
function DestroyDui(dui) duis[dui].gone = true end
function CreateCam()
    cams[#cams + 1] = {}
    return #cams
end
function DestroyCam(cam) cams[cam].gone = true end
function SetCamFov(cam, fov) cams[cam].fov = fov end
function SetCamNearClip() end
function SetCamActive() end
function SetCamActiveWithInterp(cam, from) cams[cam].from = from end
function HardAttachCamToEntity(cam, entity, _, _, _, x, y, z) cams[cam].to, cams[cam].at = entity, vector3(x, y, z) end
function RenderScriptCams(on) T.rendering = on end
function HideHudAndRadarThisFrame() end
function GetEntityBoneIndexByName() return 1 end
function GetWorldPositionOfEntityBone() return vector3(-0.4, 0.2, 0.0) end
function GetOffsetFromEntityGivenWorldCoords(_, x, y, z) return vector3(x, y, z) end
function DisableControlAction() end
function IsDisabledControlJustPressed(_, key) return keys[key] == 'tap' end
function IsDisabledControlPressed(_, key) return keys[key] == 'hold' end
function IsControlPressed(_, key) return keys[key] == 'hold' end
function GetFrameTime() return 0.1 end
function GetResourceKvpString(key) return kvp[key] end
function SetResourceKvp(key, value) kvp[key] = value end
function GetControlInstructionalButton() return 't_F9' end

T.coords = { [CAR] = vector3(0, 0, 0), [OTHER] = vector3(5, 0, 0) }
Boombox = { carried = function() end, busy = function() return false end } -- tests/boombox.lua
local way
Maps = { forDash = function() return way end } -- tests/maps.lua
for _, file in ipairs({ 'config', 'client/props', 'client/dashes', 'client/screen', 'client/place', 'client/car', 'client/main' }) do
    assert(load(LoadResourceFile(T.resource, file .. '.lua')))()
end
TR.stream.model = function(name) return joaat(name) end
TR.stream.release = function() end
TR.callback.await = function(name, ...)
    answers[#answers + 1] = { name = name, args = { ... } }
    return true
end
TR.callback.trigger = function() end

local function count(model)
    local n = 0
    for entity, hash in pairs(models) do
        if hash == joaat(model) and not deleted[entity] then n = n + 1 end
    end
    return n
end
local function only(model)
    for entity, hash in pairs(models) do
        if hash == joaat(model) and not deleted[entity] then return entity end
    end
end
local function look() assert(coroutine.resume(threads[1])) end
---Runs a thread as the game does, a frame at a time, until it needs a key.
local function steps(co)
    return function(pressed, frames)
        keys = pressed or {}
        for _ = 1, frames or 1 do
            if coroutine.status(co) == 'dead' then break end
            assert(coroutine.resume(co))
        end
        keys = {}
        return coroutine.status(co) == 'dead'
    end
end
local function command(name) return steps(coroutine.create(T.commands[name])) end
local KEY = 'tr_carplay:screen'
---As the server sets it: the handlers run before the bag has it.
local function putScreen(car, spot)
    for _, fn in ipairs(onScreen) do fn(('entity:%d'):format(car + 1), KEY, spot) end
    Entity(car).state:set(KEY, spot)
end
local CLICK, E, RIGHT, UP, SHIFT, BACK, SCROLL = 69, 38, 175, 172, 21, 177, 241

look()
T.check('no screen before one is put up', count('tr_cr_head') == 0)

local step = command('radiomove')
step(nil, 2)
T.check('shown while a place is picked', not T.focus[1] and count('tr_cr_head') == 1 and count('tr_cr_mount_low') == 1)
T.check('where this car has room', math.abs(attached[only('tr_cr_mount_low')].at.x - Dashes[joaat('sultan3')].x) < 0.001)
T.check('camera looks at it', T.rendering and cams[#cams].to == CAR)
step({ [BACK] = 'tap' })
step(nil, 2)
T.check('cancelled', not T.focus[1] and not T.rendering and count('tr_cr_head') == 0 and not bags[CAR][KEY])

step = command('radiomove')
step(nil, 2)
local before = attached[only('tr_cr_head')]
step({ [RIGHT] = 'hold' }, 2)
local moved = attached[only('tr_cr_head')]
T.check('arrows move it', moved.at.x > before.at.x and moved.at.z == before.at.z)
T.check('it keeps facing the driver', moved.rot.z < before.rot.z)
step({ [UP] = 'hold', [SHIFT] = 'hold' })
T.check('shift lifts it', attached[only('tr_cr_head')].at.z > moved.at.z)
local turned = attached[only('tr_cr_head')].rot.z
step({ [SCROLL] = 'tap' })
T.check('scroll turns it', math.abs(attached[only('tr_cr_head')].rot.z - turned - 4) < 0.01)
step({ [CLICK] = 'tap' })
T.check('done with a click', step(nil, 5) and not T.focus[1] and not T.rendering)
local put = answers[#answers]
T.check('the server puts it there', put.name == 'tr_carplay:place' and put.args[1] == ID and bags[CAR][KEY].x == put.args[2].x)
step = command('carplay')
step(nil, 5)
T.check('the stereo opens over it', T.focus[1] and T.lastNui('open').data.dash)
local view = cams[#cams]
T.check('from right in front of the screen', view.to == only('tr_cr_head') and view.at.x == 0 and math.abs(view.at.y + 0.2555) < 0.001)
local opened = T.lastNui('open').data
T.check('Settings can move it and shows the key', opened.movable and opened.openKey == 'F9' and opened.version == '0.1.0' and not opened.app)
T.check('Move closes the stereo', T.nui('move') and not T.focus[1])
step = steps(threads[#threads])
step(nil, 2)
T.check('and picks a place as /radiomove does', T.rendering and not T.focus[1])
step({ [RIGHT] = 'hold' }, 2)
step({ [CLICK] = 'tap' })
T.check('then CarPlay opens again on Settings', step(nil, 5) and T.focus[1] and T.lastNui('open').data.app == 'settings')
T.check('over the new place', answers[#answers] ~= put and bags[CAR][KEY].x > put.args[2].x)
put = answers[#answers]
T.commands.carplay()
T.check('closing gives the camera back', not T.focus[1] and not T.rendering)

look()
T.check('your own car has the picture', count('tr_cr_screen1') == 1 and swaps.tr_cr_screen1 ~= nil)
T.check('sharp on this monitor', duis[1].width == 1409 and math.abs(duis[1].height - 864) <= 1)
T.check('nothing is sent before the page listens', #messages == 0)
T.nui('screen:ready', { slot = 1 })
T.check('the page gets its text', messages[1].data.labels.idle ~= nil and messages[1].data.radio == nil)

look()
T.check('bright by day', #lights == 1 and lights[1] == 1)
hour = 23
look()
T.check('dimmed at night', #lights == 2 and lights[2] == 0.5)
hour = 12
look()
interior = 5
look()
T.check('and in a garage', lights[#lights] == 0.5)
interior = 0

T.timer = 1000
local mix = { mode = 'clear', volume = 60, sub = 0, rattle = 0, eq = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 } }
TriggerEvent('tr_carplay:sync', { id = ID, revision = 1, session = 1, track = 'yt:fHI8X4OXluQ', position = 10, time = 0, mix = mix })
T.check('shows what is put on', messages[#messages].data.radio.track == 'yt:fHI8X4OXluQ' and #messages == 2)
TriggerEvent('tr_carplay:sync', { id = ID, revision = 1, session = 1, track = 'yt:fHI8X4OXluQ', position = 10, time = 0, mix = mix })
T.check('only told of changes', #messages == 2)
T.timer = 3000
T.nui('about', { id = ID, track = 'yt:fHI8X4OXluQ', duration = 120, more = false, failed = false })
T.check('with where the song is by now', math.abs(messages[#messages].data.radio.position - 12) < 0.001 and messages[#messages].data.about.duration == 120)
TriggerEvent('tr_carplay:sync', { id = ID, revision = 2, session = 2, track = 'yt:abc1234_-56', position = 0, time = 0, mix = mix })
T.check('the last song says nothing about this one', messages[#messages].data.about == nil)

local sent = #messages
way = { revision = 1, route = { to = { x = 0, y = 300 }, streets = { 'Elgin Ave' }, points = { 0, 0, 0, 0, 300, 0 } }, pose = { x = 0, y = 10, heading = 0, speed = 0 } }
Screen.redraw()
local told = messages[#messages].data
T.check('your own dash gets the way to the pin', #messages == sent + 1 and told.route.points[5] == 300 and told.pose.y == 10 and told.metric)
Screen.redraw()
T.check('once', #messages == sent + 1)
way = nil
Screen.redraw()
T.check('and loses it with the pin', #messages == sent + 2 and messages[#messages].data.route == nil)

putScreen(OTHER, { x = 0.1, y = 0.6, z = 0.2, slope = 0, tilt = 10, turn = -10 })
look()
T.check('someone else\'s is there too', count('tr_cr_head') == 2 and count('tr_cr_mount') == 1)
T.check('off while nothing is on', count('tr_cr_screen2') == 0)
TriggerEvent('tr_carplay:sync', { id = OTHER + 1, revision = 1, session = 3, track = 'yt:fHI8X4OXluQ', position = 0, time = 0, mix = mix })
look()
T.check('on with a song', count('tr_cr_screen2') == 1)
local reads = spotReads
look()
T.check('a bag that did not change is not read again', spotReads == reads and count('tr_cr_head') == 2)
putScreen(OTHER, { x = 0.15, y = 0.6, z = 0.2, slope = 0, tilt = 10, turn = -10 })
look()
T.check('one that changed is', spotReads == reads + 1 and attached[only('tr_cr_mount')].at.x == 0.15)
local netOf = NetworkGetNetworkIdFromEntity
NetworkGetNetworkIdFromEntity = function(car) return car == OTHER and 900 or netOf(car) end
look()
T.check('and another car under the same handle', spotReads == reads + 2)
NetworkGetNetworkIdFromEntity = netOf
look()
T.nui('settings', { otherScreens = false })
look()
T.check('only your own when the others are turned off', count('tr_cr_head') == 1 and count('tr_cr_screen2') == 0 and attached[only('tr_cr_head')].to == CAR)
T.nui('settings', { dash = false })
look()
T.check('back when they are on again', count('tr_cr_head') == 2)
T.commands.carplay()
T.check('a window for who wants that', T.focus[1] and not T.rendering and not T.lastNui('open').data.dash)
T.commands.carplay()
T.nui('settings', {})
T.coords[OTHER] = vector3(20, 0, 0)
look()
T.check('no live picture from afar', count('tr_cr_screen2') == 0 and count('tr_cr_head') == 2)
T.coords[OTHER] = vector3(60, 0, 0)
look()
T.check('gone when far away', count('tr_cr_head') == 1)

putScreen(CAR, nil)
look()
step = command('carplay')
step(nil, 4)
T.check('goes back to the same place in this kind of car', T.focus[1] and math.abs(bags[CAR][KEY].x - put.args[2].x) < 0.001)
T.commands.carplay()

kvp = {}
putScreen(CAR, nil)
look()
step = command('carplay')
step(nil, 4)
T.check('where the car has room the first time', T.focus[1] and bags[CAR][KEY].x == Dashes[joaat('sultan3')].x)
T.commands.carplay()

CAR = OTHER
T.coords[OTHER] = vector3(0, 0, 0)
putScreen(OTHER, nil)
step = command('carplay')
step(nil, 3)
T.check('a car nobody measured asks for a place', T.rendering and not T.focus[1] and not bags[OTHER][KEY])
step({ [E] = 'tap' })
step(nil, 5)
T.check('and then opens', bags[OTHER][KEY] ~= nil and T.focus[1] and cams[#cams].from ~= nil)
T.commands.carplay()

GetEntityModel = function() return joaat('bmx') end
T.check('not on a bike', not Screen.fits(OTHER))

TriggerEvent('onResourceStop', 'tr_carplay')
T.check('nothing left behind', count('tr_cr_head') + count('tr_cr_mount') + count('tr_cr_mount_low') + count('tr_cr_screen1') == 0 and duis[1].gone and not next(swaps))
T.done('tr_carplay/screen')
