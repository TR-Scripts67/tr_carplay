Maps = {}

-- Maps on the CarPlay screen follows the pin on the game's map. While the player sits in a vehicle with a pin set, the
-- page gets the game's route to it once (and again when the game finds a new one) and the car's place every so often;
-- it works out the turns itself (dev/carplay-web/src/maps). Without a pin and with the app closed, nothing is sent.

local PIN = 8 -- the pin's blip sprite
local STEP = 5.0 -- meters between the points the route is walked in
local LONGEST = 15000.0 -- meters, more than across the whole map
local BEND = 0.5 -- meters a point may be off the line through its stretch before the stretch ends there
local AHEAD, STRAY = 60.0, 15.0 -- the game's route this far ahead, this far off ours, has found another way
local TICK, LOOK, BANNER = 200, 1000, 500 -- ms between looks at the pin and the car, at the game's route, and the banner's numbers

local route ---@type { to: table, streets: string[], points: number[] }? as the page has it (Route in types.ts)
local revision = 0
local pin ---@type { x: number, y: number }? where the pin was when the route was walked
local asked ---@type table? the place the app set the pin for: the route keeps the app's names for it
local watching = false -- the Maps app is open and draws the car
local pose, posed, dashed ---@type table?, table?, table? the car's last place, and the last the page and the dash got
local dashHandle
local hud ---@type boolean? whether the banner may show: not over the pause menu or with the HUD hidden
local told = false -- the page has the words and units for the banner
local names = {}

local function round(value) return math.floor(value * 10 + 0.5) / 10 end

local function streetAt(x, y, z)
    local hash = GetStreetNameAtCoord(x, y, z)
    if not names[hash] then names[hash] = GetStreetNameFromHashKey(hash) end
    return names[hash]
end

---Meters from x, y to the line through a and b.
local function offLine(a, b, x, y)
    local dx, dy = b.x - a.x, b.y - a.y
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 0.01 then return 0.0 end
    return math.abs((x - a.x) * dy - (y - a.y) * dx) / length
end

---Meters from x, y to the stretch from (ax, ay) to (bx, by).
local function gap(ax, ay, bx, by, x, y)
    local dx, dy = bx - ax, by - ay
    local t = TR.math.clamp(((x - ax) * dx + (y - ay) * dy) / math.max(dx * dx + dy * dy, 0.01), 0.0, 1.0)
    local px, py = ax + dx * t - x, ay + dy * t - y
    return math.sqrt(px * px + py * py)
end

local function send(action, data)
    SendNUIMessage({ action = action, data = data })
end

local function setRoute(value)
    if value and not told then
        told = true
        send('labels', { labels = TR.locale.section('ui'), metric = ShouldUseMetricMeasurements() })
    end
    route, revision, hud = value, revision + 1, nil
    if not value then pin = nil end
    send('route', value or false)
    Screen.redraw()
end

---The game's route to the pin at `target`, walked from the car every few meters. A straight stretch keeps only its ends.
local function walk(target)
    local points, streets, index = {}, {}, {}
    local anchor, lead, previous, last
    local still = 0
    local function keep(point)
        points[#points + 1], points[#points + 2], points[#points + 3] = point.x, point.y, point.street
        anchor, lead = point, nil
    end
    for distance = 0.0, LONGEST, STEP do
        local ok, at = GetPosAlongGpsTypeRoute(true, distance, 0)
        if not ok then break end
        -- Past its end the route stays on its last point.
        if last and math.abs(at.x - last.x) + math.abs(at.y - last.y) < 0.2 then
            still = still + 1
            if still > 5 then break end
        else
            still, last = 0, at
            local name = streetAt(at.x, at.y, at.z)
            if not index[name] then
                streets[#streets + 1] = name
                index[name] = #streets - 1
            end
            local point = { x = round(at.x), y = round(at.y), street = index[name] }
            if not anchor then
                keep(point)
            elseif point.street ~= previous.street then
                if previous ~= anchor then keep(previous) end
                keep(point)
            elseif not lead then
                lead = point
            elseif offLine(anchor, lead, point.x, point.y) > BEND then
                keep(previous)
                lead = point
            end
            previous = point
        end
        if distance % 500.0 == 0.0 then Wait(0) end
    end
    if previous and previous ~= anchor then keep(previous) end
    if #points < 6 then return end -- no way found yet

    local to = asked
    if not (to and math.abs(to.x - target.x) < 1.0 and math.abs(to.y - target.y) < 1.0) then
        to = { x = round(target.x), y = round(target.y), street = streetAt(last.x, last.y, last.z), area = GetLabelText(GetNameOfZone(last.x, last.y, last.z)) }
    end
    return { to = to, streets = streets, points = points }
end

---Whether the game's route has left ours: it found another way, as it does when the car turns off.
local function strayed()
    local ok, ahead = GetPosAlongGpsTypeRoute(true, AHEAD, 0)
    if not ok then return false end
    local points, nearest = route.points, math.huge
    for i = 4, #points, 3 do
        nearest = math.min(nearest, gap(points[i - 3], points[i - 2], points[i], points[i + 1], ahead.x, ahead.y))
    end
    return nearest > STRAY
end

---Walks the way to the pin when it is new, moved or changed; drops it when the pin is gone.
local function follow(now, lookAt)
    if not IsWaypointActive() then
        if route then setRoute(nil) end
        return lookAt
    end
    local target = GetBlipInfoIdCoord(GetFirstBlipInfoId(PIN))
    local moved = not pin or math.abs(target.x - pin.x) + math.abs(target.y - pin.y) > 1.0
    if not (moved or not route or now >= lookAt) then return lookAt end
    if not moved and route and not strayed() then return now + LOOK end
    local found = walk(target)
    if found then
        pin = { x = target.x, y = target.y }
        setRoute(found)
    end
    return now + LOOK
end

local function same(a, b)
    return a and b and a.x == b.x and a.y == b.y and a.heading == b.heading and a.speed == b.speed
end

---The car's place to the page while the app or the banner shows it, and to the live picture on its dash while on the
---way. Only what changed.
local function place(car, now, pageAt)
    local at = GetEntityCoords(car)
    pose = { x = round(at.x), y = round(at.y), heading = round(GetEntityHeading(car)), speed = round(GetEntitySpeed(car)) }
    if (watching or Settings.banner) and now >= pageAt and not same(pose, posed) then
        posed = pose
        send('pose', pose)
        -- Smooth for the app's moving map; the banner only shows numbers.
        pageAt = now + (watching and TICK or BANNER)
    end
    local dash = route and Screen.ownDui()
    if dash and (dash ~= dashHandle or not same(pose, dashed)) then
        dashHandle, dashed = dash, pose
        SendDuiMessage(dash, json.encode({ action = 'pose', data = pose }))
    end
    if route then
        local shown = not IsPauseMenuActive() and not IsHudHidden()
        if shown ~= hud then
            hud = shown
            send('hud', shown)
        end
    end
    return pageAt
end

---What the dash of the player's own car shows of the way: the route and where the car is, and a number that changes with the route.
function Maps.forDash()
    if route then return { revision = revision, route = route, pose = pose } end
end

RegisterNUICallback('mapsWatch', function(data, cb)
    cb(true)
    watching = data.on == true
    posed = nil
end)

-- A place picked in the app, or a spot pressed on its map: the pin goes there, as if it was set on the game's map. A
-- picked place keeps its names; a pressed spot gets the game's, as a pin from its map does.
RegisterNUICallback('mapsGo', function(data, cb)
    cb(true)
    if type(data.x) ~= 'number' or type(data.y) ~= 'number' then return end
    local named = type(data.street) == 'string' and data.street ~= ''
    asked = named and { x = data.x, y = data.y, street = data.street, area = tostring(data.area or '') } or nil
    SetNewWaypoint(data.x + 0.0, data.y + 0.0)
end)

RegisterNUICallback('mapsEnd', function(_, cb)
    cb(true)
    asked = nil
    SetWaypointOff()
    if route then setRoute(nil) end
end)

CreateThread(function()
    local lookAt, pageAt = 0, 0
    while true do
        local car = GetVehiclePedIsIn(PlayerPedId(), false)
        if car == 0 or not Install.has(car) then
            -- On foot the game gives no route, and a car without CarPlay shows none.
            if route then setRoute(nil) end
            Wait(LOOK)
        else
            local now = GetGameTimer()
            lookAt = follow(now, lookAt)
            if route or watching then pageAt = place(car, now, pageAt) end
            Wait(TICK)
        end
    end
end)
