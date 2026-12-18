T.resource = 'tr_carplay'
T.boot('client', { tr_ui = 'started' })

local CAR, DUI = 100, 7
local thread
function CreateThread(fn) thread = coroutine.create(fn) end
function Wait(ms) coroutine.yield(ms) end
local car = CAR
function PlayerPedId() return 1 end
function GetVehiclePedIsIn() return car end
local heading, speed, paused = 0.0, 0.0, false
function GetEntityHeading() return heading end
function GetEntitySpeed() return speed end
function IsPauseMenuActive() return paused end
function IsHudHidden() return false end
function ShouldUseMetricMeasurements() return true end

-- The pin on the game's map, and the way the game's GPS takes to it: north up Elgin Ave, then east along Vespucci Blvd.
local waypoint, set, gps
function IsWaypointActive() return waypoint ~= nil end
function GetFirstBlipInfoId() return 77 end
function GetBlipInfoIdCoord() return vector3(waypoint.x, waypoint.y, 0.0) end
function SetNewWaypoint(x, y)
    set = { x = x, y = y }
    waypoint = set
end
function SetWaypointOff() waypoint = nil end
local walked = 0
local function north(d) return d <= 300 and vector3(0.0, d, 0.0) or vector3(math.min(d - 300, 200), 300.0, 0.0) end
local function east(d) return d <= 200 and vector3(d, 0.0, 0.0) or vector3(200.0, math.min(d - 200, 300), 0.0) end
function GetPosAlongGpsTypeRoute(_, distance)
    if not gps then return false, vector3(0, 0, 0) end
    walked = walked + 1
    return true, gps(distance)
end
local STREETS = { 'Elgin Ave', 'Vespucci Blvd' }
function GetStreetNameAtCoord(x) return x < 1 and 1 or 2 end
function GetStreetNameFromHashKey(hash) return STREETS[hash] end
function GetNameOfZone() return 'LEGSQU' end
function GetLabelText() return 'Legion Square' end

local duis, redraws = {}, 0
json.encode = function(value) return value end
function SendDuiMessage(handle, message) duis[#duis + 1] = { handle = handle, message = message } end
Screen = { ownDui = function() return DUI end, redraw = function() redraws = redraws + 1 end } -- tests/screen.lua
Settings = { banner = true } -- CarPlay's Settings app

assert(load(LoadResourceFile(T.resource, 'client/maps.lua')))()

T.timer = 0
T.coords = { [CAR] = vector3(0, 10, 0) }
---One look by the thread: to its next Wait that isn't a pause inside a long walk.
local function tick(ms)
    T.timer = T.timer + (ms or 200)
    repeat
        local ok, waited = coroutine.resume(thread)
        assert(ok, waited)
    until waited ~= 0
end
local function count(action)
    local n = 0
    for _, message in ipairs(T.nuiMessages) do
        if message.action == action then n = n + 1 end
    end
    return n
end

tick()
T.check('nothing is sent without a pin or the app', #T.nuiMessages == 0 and #duis == 0 and not Maps.forDash())

waypoint, gps = { x = 200.0, y = 300.0 }, north
tick()
local route = T.lastNui('route').data
T.check('the page gets the words for the banner first', count('labels') == 1 and T.nuiMessages[1].action == 'labels' and T.nuiMessages[1].data.metric)
T.check('a straight stretch keeps only its ends', #route.points == 12
    and route.points[4] == 0 and route.points[5] == 300 and route.points[10] == 200 and route.points[11] == 300)
T.check('each point names its street', route.streets[1] == 'Elgin Ave' and route.streets[2] == 'Vespucci Blvd'
    and route.points[3] == 0 and route.points[6] == 0 and route.points[9] == 1 and route.points[12] == 1)
T.check('the place is named by the game', route.to.x == 200 and route.to.y == 300 and route.to.street == 'Vespucci Blvd' and route.to.area == 'Legion Square')
T.check('the dash draws it', redraws == 1 and Maps.forDash().route == route)
local pose = T.lastNui('pose').data
T.check('and gets where the car is', pose.x == 0 and pose.y == 10 and duis[1].handle == DUI and duis[1].message.action == 'pose')
T.check('the banner may show', T.lastNui('hud').data == true)

local sent, dashed = count('pose'), #duis
tick(1000)
T.check('a car standing still sends nothing again', count('pose') == sent and #duis == dashed)
walked = 0
tick(1000)
T.check('the same way is not walked again', count('route') == 1 and walked == 1)

T.coords[CAR] = vector3(0, 20, 0)
tick()
T.check('a car that moved is sent', count('pose') == sent + 1 and #duis == dashed + 1 and duis[#duis].message.data.y == 20)
T.coords[CAR] = vector3(0, 30, 0)
tick()
T.check('the dash follows it at every look', #duis == dashed + 2 and duis[#duis].message.data.y == 30)
T.check('the banner every half second', count('pose') == sent + 1)
tick(300)
T.check('then it has it too', count('pose') == sent + 2 and T.lastNui('pose').data.y == 30)

T.nui('mapsWatch', { on = true })
tick(500)
sent = count('pose')
for y = 40, 60, 10 do
    T.coords[CAR] = vector3(0, y, 0)
    tick()
end
T.check('the open app gets every look', count('pose') == sent + 3)
T.nui('mapsWatch', { on = false })

Settings = {}
sent, dashed = count('pose'), #duis
for y = 70, 90, 10 do
    T.coords[CAR] = vector3(0, y, 0)
    tick(500)
end
T.check('the banner off and the app closed: only the dash gets the car', count('pose') == sent and #duis == dashed + 3)
Settings = { banner = true }

paused = true
tick()
T.check('the banner hides over the pause menu', T.lastNui('hud').data == false)
paused = false
tick()

gps = east
local revision = Maps.forDash().revision
tick(1000)
T.check('the game found another way: walked again', count('route') == 2 and T.lastNui('route').data.points[7] == 200 and T.lastNui('route').data.points[8] == 0 and Maps.forDash().revision > revision)

waypoint = { x = 200.0, y = 10.0 }
tick()
T.check('a moved pin is walked at once', count('route') == 3)

T.nui('mapsGo', { x = 'far', y = 2 })
T.check('a bad place sets no pin', not set)
T.nui('mapsGo', { x = 120, y = 300, street = 'Home', area = 'Mirror Park' })
T.check('a place from the app sets the pin', set.x == 120 and set.y == 300 and math.type(set.x) == 'float')
tick()
local to = T.lastNui('route').data.to
T.check('and keeps its names', to.street == 'Home' and to.area == 'Mirror Park' and to.x == 120)
T.nui('mapsGo', { x = 150.5, y = 300 })
tick()
to = T.lastNui('route').data.to
T.check('a spot pressed on the map is named by the game', set.x == 150.5 and to.street == 'Vespucci Blvd' and to.area == 'Legion Square' and to.x == 150.5)

T.nui('mapsEnd')
T.check('End takes the pin away', not waypoint and T.lastNui('route').data == false and not Maps.forDash())
tick()
T.check('and nothing is walked without one', count('route') == 6)

waypoint = { x = 200.0, y = 300.0 }
gps = nil
tick(1000)
T.check('no route yet: nothing sent', count('route') == 6)
gps = north
tick(1000)
T.check('it is looked for again', count('route') == 7)

car = 0
tick()
T.check('on foot the way is gone', T.lastNui('route').data == false and not Maps.forDash())
car = CAR
tick(1000)
T.check('back in the car it comes back', count('route') == 9 and Maps.forDash())

waypoint = nil
tick()
T.check('a pin taken off the map ends it', T.lastNui('route').data == false and count('route') == 10)

T.done('tr_carplay/maps')
