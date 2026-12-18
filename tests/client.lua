T.resource = 'tr_carplay'
T.boot('client', { tr_ui = 'started' })
T.exports.tr_ui = { notify = function() end }
local car, doors, threads = 100, 0, {}
function CreateThread(fn) threads[#threads + 1] = coroutine.create(fn) end
function Wait() coroutine.yield() end
function RegisterKeyMapping() end
function AddStateBagChangeHandler() end
function IsNuiFocused() return T.focus[1] end
function PlayerPedId() return 1 end
function GetVehiclePedIsIn() return car end
function GetPedInVehicleSeat() return 1 end
function NetworkGetEntityIsNetworked() return true end
function NetworkGetNetworkIdFromEntity(vehicle) return vehicle + 1 end
function NetworkDoesEntityExistWithNetworkId() return true end
function NetToVeh(id) return id - 1 end
function IsEntityDead() return false end
function GetGameplayCamRot() return vector3(0, 0, 0) end
local voices = {}
function PlayerId() return 0 end
function GetPlayerServerId(player) return player + 10 end
function GetActivePlayers() return { 0, 1, 2 } end
function GetPlayerPed(player) return player + 500 end
function NetworkIsPlayerTalking(player) return voices[player] or false end
function GetPlayerRadioStationIndex() return 255 end
function GetIsDoorValid() return true end
function GetVehicleDoorAngleRatio(_, index) return index == 0 and doors or 0 end
function IsVehicleWindowIntact() return true end
function GetEntityModel() return 7 end
function GetDisplayNameFromVehicleModel() return 'SULTANRS' end
local label = 'Sultan RS'
function GetLabelText() return label end
function GetEntitySpeed() return 24.0 end
function GetVehicleNumberOfPassengers() return 2 end
function IsVehicleSeatFree() return false end
function ShouldUseMetricMeasurements() return true end
local hour, fuel = 21, 72.4
function GetClockHours() return hour end
function GetClockMinutes() return 7 end
function GetOffsetFromEntityGivenWorldCoords() return vector3(0, -3, 0) end
function joaat() return 0 end
function GetControlInstructionalButton() return 't_F9' end
T.coords = { [100] = vector3(4, 0, 0) }
assert(load(LoadResourceFile(T.resource, 'config.lua')))()
Config.screen = 'window' -- tests/screen.lua has the one on the dash
Boombox = { carried = function() end, busy = function() return false end } -- tests/boombox.lua
TR.fuel = { get = function() return fuel end }
for _, file in ipairs({ 'props', 'screen', 'place', 'car', 'main' }) do
    assert(load(LoadResourceFile(T.resource, 'client/' .. file .. '.lua')))()
end
local late = false
TR.callback.await = function(name, id)
    if name == 'tr_carplay:nearby' then
        if late then return nil, 'timeout' end
        return {}, 0
    end
    return true, { id = id, revision = 1, session = 1, track = 'yt:fHI8X4OXluQ', position = 0, owner = 10 }
end

local function heard()
    assert(coroutine.resume(threads[2]))
    return T.nuiMessages[#T.nuiMessages].data
end
local function scene() return heard().points[1] end

late = true
T.check('a late answer does not stop it', coroutine.resume(threads[1]) and coroutine.status(threads[1]) == 'suspended')
late = false

local driver = GetPedInVehicleSeat
function GetPedInVehicleSeat() return 2 end
Config.passengers = false
T.commands.carplay()
T.check('closed to passengers when only the driver may', not T.focus[1])
Config.passengers = true
T.commands.carplay()
T.check('opens for passengers', T.focus[1])
T.commands.carplay()
GetPedInVehicleSeat = driver
T.nuiMessages = {}

T.commands.carplay()
T.check('opens with focus', T.focus[1] and T.nuiMessages[1].data.labels.equalizer == 'Equalizer')
T.check('no screen to move when it opens in a window', not T.nuiMessages[1].data.movable and T.nuiMessages[1].data.openKey == 'F9')
local carplay = T.nuiMessages[1].data.carplay
T.check('opens as CarPlay with the clock and the fuel', carplay.time == '21:07' and carplay.fuel == 0.72)
local function sends(action)
    local count = 0
    for _, message in ipairs(T.nuiMessages) do
        if message.action == action then count = count + 1 end
    end
    return count
end
heard()
T.check('nothing sent while nothing changed', sends('carplay') == 0)
hour, fuel = 22, 71.6
heard()
heard()
carplay = T.lastNui('carplay').data
T.check('the time and the fuel stay live, once', sends('carplay') == 1 and carplay.time == '22:07' and carplay.fuel == 0.72)
T.check('no scene while nothing plays', not T.lastNui('scene'))
T.timer = T.timer + 1000
heard()
fuel = 50.0
heard()
T.check('the fuel is read once a second, as it shows whole percents', T.lastNui('carplay').data.fuel == 0.72)
T.timer = T.timer + 1000
heard()
T.check('and is up to date by then', T.lastNui('carplay').data.fuel == 0.5)
T.check('other car cannot control', T.nui('control', { id = 102 }).error ~= nil)
T.check('driver starts a song', T.nui('control', { id = 101, action = 'play' }).ok)
local seat = scene()
T.check('inside', seat.inside)
T.check('what counts for the week', seat.speed == 24.0 and seat.car == 'Sultan RS' and seat.people == 3)
T.check('a new scene is not held', not T.lastNui('scene').data.hold)
T.timer = T.timer + 50
heard()
local held = T.lastNui('scene').data
T.check('one that stays the same is sent once more, to be held', held.hold and held.points[1].time == T.timer)
local scenes = sends('scene')
T.timer = T.timer + 50
heard()
T.check('and then not again', sends('scene') == scenes)
T.coords[501], T.coords[502] = vector3(3, 0, 0), vector3(80, 0, 0)
T.timer = 5000
voices = { [0] = true, [2] = true }
T.check('music plays on for yourself and voices far away', heard().level == 1.0)
voices = { [1] = true }
T.check('makes way for someone talking', heard().level == 0.3)
T.check('a scene that changes is sent, and not held', sends('scene') == scenes + 1 and not T.lastNui('scene').data.hold)
T.nui('settings', { talkVolume = 60 })
T.check('as far as the player wants', heard().level == 0.6)
T.nui('settings', {})
voices = {}
T.timer = T.timer + 300
T.check('waits out a pause', heard().level == 0.3)
T.timer = T.timer + 600
T.check('comes back', heard().level == 1.0)
T.check('puts a song up next', T.nui('queue', { id = 101, action = 'add', track = 'yt:fHI8X4OXluQ' }).ok)
car = 0
local point = scene()
T.check('leaving releases focus', not T.focus[1])
T.check('closed car behind listener', point.rear and point.leak == 0 and point.range > 0)
T.check('distance in meters, with the time', point.distance == 4 and point.time == T.timer)
doors = 0.8
T.check('door opens', scene().leak == 0.8)
T.check('playlist moves on after stepping out', T.nui('control', { id = 101, action = 'next' }).ok)
T.check('nothing else does', T.nui('control', { id = 101, action = 'play' }).error ~= nil)
car = 100
T.check('playlist moves on with the stereo closed', T.nui('control', { id = 101, action = 'play' }).ok)
TR.callback.trigger = function(_, done) done(false, 'silent') end
T.commands.radiooff()
T.check('kept when the server says no', T.nuiMessages[#T.nuiMessages].action ~= 'drop')
TR.callback.trigger = function(_, done) done(true) end
T.commands.radiooff()
local last = T.nuiMessages[#T.nuiMessages]
T.check('turned off', last.action == 'drop' and last.data.id == 101)
T.commands.radiomute()
T.check('local mute', T.nuiMessages[#T.nuiMessages].data.muted)

TR.callback.await = function()
    T.timer = T.timer + 200
    return {}, T.timer - 100 + 5000
end
assert(coroutine.resume(threads[1]))
T.timer = T.timer + 50
TriggerEvent('tr_carplay:sync', { id = 101, revision = 9, session = 2, track = 'yt:fHI8X4OXluQ', position = 1, time = T.timer + 5000 - 250 })
last = T.nuiMessages[#T.nuiMessages]
T.check("only moves on your own songs", not last.data.mine)
T.check('song is where the server has it by now', last.action == 'sync' and math.abs(last.data.position - 1.25) < 0.001)

TR.callback.await = function()
    return {
        { id = 101, revision = 10, session = 2, track = 'yt:fHI8X4OXluQ', position = 2, time = T.timer + 5000 },
        { id = 203, revision = 1, session = 1, track = 'yt:fHI8X4OXluQ', position = 0, time = T.timer + 5000 },
    }, T.timer + 5000
end
local count = #T.nuiMessages
assert(coroutine.resume(threads[1]))
last = T.nuiMessages[#T.nuiMessages]
T.check('what the server has nearby comes in one message', #T.nuiMessages == count + 1 and last.action == 'syncs'
    and #last.data == 2 and last.data[1].id == 101 and last.data[2].id == 203)
T.done('tr_carplay/client')
