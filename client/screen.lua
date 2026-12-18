Screen = {}
---What the player set on the page (dev/carplay-web/src/preferences.ts). Anything missing was never changed.
Settings = {}

local KEY = 'tr_carplay:screen'
local RES = GetCurrentResourceName()
local HEAD = 'tr_cr_head'
local PICTURES = { 'tr_cr_screen1', 'tr_cr_screen2', 'tr_cr_screen3', 'tr_cr_screen4' }
local NEAR, LIVE = 30.0, 12.0 -- meters the prop and its live picture are seen from
local TICK = 500
local DAWN, DAY, DUSK, NIGHT = 6.0, 8.0, 19.0, 21.0 -- game hours the picture brightens and dims between
local DIMMED = 0.5 -- at night and indoors, where the game shows light much stronger
local FOV, IN_MS, OUT_MS = 40.0, 700, 500
local COVERED = 0.98 -- the picture's size next to the stereo over it: the game's lens stretches it a little past its own

-- The prop's sizes (props/display/build.py): the mount, the middle of its ball from under its foot, and the picture.
local HIGH = { model = 'tr_cr_mount', ball = vector3(0.0, -0.015, 0.084) }
local LOW = { model = 'tr_cr_mount_low', ball = vector3(0.0, -0.08, 0.03) }
local PICTURE = { front = 0.0192, height = 0.22 * 38 / 62 }

local shown = {} ---@type table<integer, { mount: integer, head: integer, key: string, low?: boolean, slot?: integer, picture?: integer }>
local bySlot = {} ---@type table<integer, integer> slot -> car
local duis = {} ---@type table<integer, { handle: integer, txd: string, ready: boolean, sent?: string, light?: number }>
local radios, abouts = {}, {}
local held ---@type { car: integer, spot: table }? where a player is trying it
-- What near cars' bags said: reading one takes as long as some thirty natives, and they seldom change.
local known = {} ---@type table<integer, { id: integer, spot: table? }>
local spawn, remove = Props.spawn, Props.remove
local cam

---@return boolean
function Screen.fits(car)
    return Config.screen == 'dash' and IsThisModelACar(GetEntityModel(car))
end

---@return table?
function Screen.spot(car)
    return Entity(car).state[KEY]
end

---Moves the car's screen here without waiting for the server's word to come back.
function Screen.set(car, spot)
    Entity(car).state:set(KEY, spot, false)
    known[car] = nil
end

-- The handler runs before the bag has the new value, so the next look reads it again.
AddStateBagChangeHandler(KEY, nil, function(bagName)
    local car = GetEntityFromStateBagName(bagName)
    if car ~= 0 then known[car] = nil end
end)

---Screen.spot for a car close by. The same handle can be another car later, which its network id tells.
local function spotNear(car)
    local id = NetworkGetEntityIsNetworked(car) and NetworkGetNetworkIdFromEntity(car) or 0
    local kept = known[car]
    if not kept or kept.id ~= id then
        kept = { id = id, spot = Screen.spot(car) }
        known[car] = kept
    end
    return kept.spot
end

---Where the ball is in the car with the foot at `spot`.
---@return vector3
function Screen.ball(spot)
    local ball = (spot.low and LOW or HIGH).ball
    local c, s = math.cos(math.rad(spot.slope)), math.sin(math.rad(spot.slope))
    return vector3(spot.x, spot.y + ball.y * c - ball.z * s, spot.z + ball.y * s + ball.z * c)
end

local function attach(entity, car, at, rot)
    AttachEntityToEntity(entity, car, 0, at.x, at.y, at.z, rot.x, rot.y, rot.z, false, false, false, false, 2, true)
end

local function dropSlot(s)
    if not s.slot then return end
    remove(s.picture)
    bySlot[s.slot], s.slot, s.picture = nil, nil, nil
end

local function hide(car)
    local s = shown[car]
    if not s then return end
    shown[car] = nil
    dropSlot(s)
    remove(s.mount)
    remove(s.head)
end

local function show(car, spot)
    local s = shown[car]
    if s and (s.low ~= spot.low or not DoesEntityExist(s.head)) then
        hide(car)
        s = nil
    end
    if not s then
        local mount, head = spawn((spot.low and LOW or HIGH).model, car), spawn(HEAD, car)
        if not mount or not head or shown[car] then
            remove(mount)
            remove(head)
            return shown[car]
        end
        s = { mount = mount, head = head, low = spot.low }
        shown[car] = s
    end
    local key = json.encode({ spot.x, spot.y, spot.z, spot.slope, spot.tilt, spot.turn })
    if s.key ~= key then
        s.key = key
        attach(s.mount, car, vector3(spot.x, spot.y, spot.z), vector3(spot.slope, 0.0, 0.0))
        attach(s.head, car, Screen.ball(spot), vector3(-spot.tilt, 0.0, spot.turn))
    end
    return s
end

---The page's rem when it is open over the screen (dev/carplay-web/src/index.css), and the height of the game's screen.
local function pageScale()
    local width, height = GetActiveScreenResolution()
    return math.min(height * 0.8 / 38, width * 0.9 / 62), height
end

-- Made when first needed and kept: a texture made from a DUI can't be let go of.
local function duiFor(slot)
    if duis[slot] then return duis[slot] end
    local rem = pageScale()
    local url = ('https://cfx-nui-%s/web/dist/index.html?screen=%d&res=%s'):format(RES, slot, RES)
    local handle = CreateDui(url, math.floor(62 * rem), math.floor(38 * rem))
    local txd = ('tr_cr_rt%d_%d'):format(slot, GetGameTimer()) -- a txd name can't be used twice in a session
    CreateRuntimeTextureFromDuiHandle(CreateRuntimeTxd(txd), 'screen', GetDuiHandle(handle))
    duis[slot] = { handle = handle, txd = txd, ready = false }
    return duis[slot]
end

---@return number
local function brightness(car)
    if GetInteriorFromEntity(car) ~= 0 then return DIMMED end
    local smooth, hours = TR.math.smoothstep, GetClockHours() + GetClockMinutes() / 60.0
    local day = smooth((hours - DAWN) / (DAY - DAWN)) * (1.0 - smooth((hours - DUSK) / (NIGHT - DUSK)))
    return math.floor((DIMMED + (1.0 - DIMMED) * day) * 50 + 0.5) / 50
end

local function light(slot)
    local dui, car = duis[slot], bySlot[slot]
    if not (dui and dui.ready and car) then return end
    local now = brightness(car)
    if now == dui.light then return end
    dui.light = now
    SendDuiMessage(dui.handle, json.encode({ action = 'light', data = now }))
end

local function draw(slot)
    local dui, car = duis[slot], bySlot[slot]
    if not (dui and dui.ready and car) then return end
    local id = NetworkGetNetworkIdFromEntity(car)
    local radio, about = radios[id], abouts[id]
    if about and about.track ~= (radio and radio.track) then about = nil end
    -- The player's own way shows on their own car's dash; nobody else's game knows it.
    local way = car == GetVehiclePedIsIn(PlayerPedId(), false) and Maps.forDash() or nil
    local key = json.encode({ id, radio and radio.revision or 0, about, way and way.revision })
    if key == dui.sent then return end
    dui.sent = key
    local now
    if radio then
        now = {}
        for k, v in pairs(radio) do now[k] = v end
        if not radio.paused then now.position = radio.position + (GetGameTimer() - radio.at) / 1000 end
    end
    SendDuiMessage(dui.handle, json.encode({
        action = 'screen',
        data = {
            labels = TR.locale.section('ui'), volume = Config.volume,
            radio = now, about = about, metric = ShouldUseMetricMeasurements(),
            route = way and way.route, pose = way and way.pose,
        },
    }))
end

---Draws every live picture again, for what changed besides a song.
function Screen.redraw()
    for slot in pairs(bySlot) do draw(slot) end
end

---The page on the dash of the player's own car, once it is ready.
---@return integer?
function Screen.ownDui()
    local s = shown[GetVehiclePedIsIn(PlayerPedId(), false)]
    local dui = s and s.slot and duis[s.slot]
    return dui and dui.ready and dui.handle or nil
end

local function giveSlot(car, slot)
    local s = shown[car]
    local model = PICTURES[slot]
    local picture = spawn(model, car)
    if not picture then return end
    if shown[car] ~= s or s.slot or bySlot[slot] then return remove(picture) end
    AttachEntityToEntity(picture, s.head, 0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, false, false, 2, true)
    local dui = duiFor(slot)
    -- The game forgets the swap when the model is let go of, so redo it each time.
    AddReplaceTexture(model, model, dui.txd, 'screen')
    s.slot, s.picture, bySlot[slot] = slot, picture, car
    dui.sent = nil
    light(slot)
    draw(slot)
end

---The closest screens with a song on, and the one in your own car, get a live picture. The others are off.
local function share()
    local here, own = GetFinalRenderedCamCoord(), GetVehiclePedIsIn(PlayerPedId(), false)
    local want, keep = {}, {}
    for car in pairs(shown) do
        local distance = car == own and -1.0 or #(GetEntityCoords(car) - here)
        if car == own or (distance < LIVE and radios[NetworkGetNetworkIdFromEntity(car)]) then
            want[#want + 1] = { car = car, distance = distance }
        end
    end
    table.sort(want, function(a, b) return a.distance < b.distance end)
    for i = 1, math.min(#PICTURES, #want) do keep[want[i].car] = true end
    for car, s in pairs(shown) do
        if not keep[car] then dropSlot(s) end
    end
    for car in pairs(keep) do
        if shown[car] and not shown[car].slot then
            for slot = 1, #PICTURES do
                if not bySlot[slot] then
                    giveSlot(car, slot)
                    break
                end
            end
        end
    end
end

---A car's stereo as the server has it, or nothing when it is off.
function Screen.sync(id, radio)
    radios[id] = radio
    if not radio then abouts[id] = nil end
    for slot in pairs(bySlot) do draw(slot) end
end

---Shows the car's screen at `spot` while its place is being picked. Without one it goes back to where it was.
function Screen.hold(car, spot)
    held = spot and { car = car, spot = spot }
    spot = spot or Screen.spot(car)
    if spot then return show(car, spot) end
    hide(car)
end

---Glides over to a camera fixed to something, `at` and turned by `rot` from it.
---@return integer ms until it is there
function Screen.camera(entity, at, rot, fov)
    local old = cam
    cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', false)
    SetCamFov(cam, fov)
    SetCamNearClip(cam, 0.05)
    HardAttachCamToEntity(cam, entity, rot.x, rot.y, rot.z, at.x, at.y, at.z, true)
    if old then
        SetCamActiveWithInterp(cam, old, IN_MS, 1, 1)
        SetTimeout(IN_MS, function() DestroyCam(old, false) end)
    else
        SetCamActive(cam, true)
        RenderScriptCams(true, true, IN_MS, true, false)
    end
    local this = cam
    CreateThread(function()
        while cam == this do
            HideHudAndRadarThisFrame()
            Wait(0)
        end
    end)
    return IN_MS
end

function Screen.leave()
    if not cam then return end
    local old = cam
    cam = nil
    RenderScriptCams(false, true, OUT_MS, true, false)
    SetTimeout(OUT_MS, function() DestroyCam(old, false) end)
end

---Moves the camera in front of the car's screen, to where the stereo that opens over it just covers its picture.
---@return integer? ms until it is there
function Screen.look(car)
    local spot = Screen.spot(car)
    local s = spot and show(car, spot)
    if not s then return end
    share()
    local rem, height = pageScale()
    local away = PICTURE.height / 2 / (COVERED * 38 * rem / height * math.tan(math.rad(FOV / 2)))
    return Screen.camera(s.head, vector3(0.0, -PICTURE.front - away, 0.0), vector3(0.0, 0.0, 0.0), FOV)
end

RegisterNUICallback('screen:ready', function(data, cb)
    cb({})
    local dui = duis[data.slot]
    if not dui then return end
    dui.ready, dui.sent, dui.light = true, nil, nil
    light(data.slot)
    draw(data.slot)
end)

-- How long the song is and what it is called, which only the player's own page knows.
RegisterNUICallback('about', function(about, cb)
    cb({})
    if not radios[about.id] then return end
    abouts[about.id] = about
    for slot in pairs(bySlot) do draw(slot) end
end)

local function update()
    local here, own = GetFinalRenderedCamCoord(), GetVehiclePedIsIn(PlayerPedId(), false)
    local near = {}
    for _, car in ipairs(GetGamePool('CVehicle')) do
        if #(GetEntityCoords(car) - here) < NEAR and not IsEntityDead(car) then
            local spot = held and held.car == car and held.spot
                or (car == own or Settings.otherScreens ~= false) and spotNear(car) or nil
            near[car] = spot ~= nil
            if spot then show(car, spot) end
        end
    end
    for car in pairs(shown) do
        if not near[car] and not (held and held.car == car) then hide(car) end
    end
    for car in pairs(known) do
        if near[car] == nil then known[car] = nil end
    end
    share()
    for slot in pairs(bySlot) do light(slot) end
end

if Config.screen == 'dash' then
    CreateThread(function()
        while true do
            update()
            Wait(TICK)
        end
    end)
end

AddEventHandler('onResourceStop', function(name)
    if name ~= RES then return end
    if cam then
        RenderScriptCams(false, false, 0, true, false)
        DestroyCam(cam, false)
        cam = nil
    end
    for car in pairs(shown) do hide(car) end
    for slot, dui in pairs(duis) do
        RemoveReplaceTexture(PICTURES[slot], PICTURES[slot])
        DestroyDui(dui.handle)
    end
end)
