Stereo = {}

local radios = {} -- by the car's entity, or the id of the boombox (server/boombox.lua)
local revision = 0
local MAX_NEXT = 50
local ROUND = 10 -- seconds between two looks at who is listening
local listened = TR.utils.decode(GetResourceKvpString('listened')) or {} -- seconds by week, then by player
local plays = TR.utils.decode(GetResourceKvpString('plays')) or {} -- songs put on by week, then by track
local playsChanged = false
local POPULAR = 30 -- songs in Popular: the ones put on most this week and the last
local AGAIN = 30 * 60000 -- ms before a player putting the same song on again counts again
local counted = {} -- by player: when each song they put on last counted
local popular, popularWeek ---@type string[]?, string? Popular as last worked out, until a song counts or a week starts

---The date of this week's Monday, or of one before it.
local function monday(weeksAgo)
    local day = os.date('*t')
    local date = os.time({ year = day.year, month = day.month, day = day.day - (day.wday + 5) % 7 - weeksAgo * 7, hour = 12 })
    return os.date('%Y-%m-%d', date)
end

local function validTrack(track)
    if #track == 14 and track:match('^yt:[%w_%-]+$') then return true end
    if #track >= 10 and #track <= 23 and track:match('^audius:[A-Za-z0-9]+$') then return true end
    local host = track:match('^https://([%w%.%-]+)/')
    if not host or track:find('[%s%c\\]') then return false end
    for _, allowed in ipairs(Config.audioHosts) do
        if host == allowed then return true end
    end
    return false
end

---Takes a track out of what is up next, with `before` also what comes before it. Returns whether it was there.
---@return boolean
local function take(queue, track, before)
    for i, waiting in ipairs(queue) do
        if waiting == track then
            for j = i, before and 1 or i, -1 do table.remove(queue, j) end
            return true
        end
    end
    return false
end

local function isBoombox(stereo)
    return stereo < 0
end

---Where a stereo is and in which routing bucket, or nothing when it is gone.
---@return vector3?
---@return integer?
local function where(stereo)
    if isBoombox(stereo) then return Boombox.where(stereo) end
    if DoesEntityExist(stereo) then return GetEntityCoords(stereo), GetEntityRoutingBucket(stereo) end
end

local function snapshot(stereo, radio, now)
    local elapsed = radio.paused and 0 or now - radio.started
    return {
        id = isBoombox(stereo) and stereo or NetworkGetNetworkIdFromEntity(stereo),
        revision = radio.revision,
        session = radio.session,
        time = now,
        track = radio.track,
        paused = radio.paused,
        position = radio.position + elapsed / 1000,
        mix = radio.mix,
        owner = radio.owner,
        queue = radio.queue,
        queued = radio.queued,
    }
end

local function earshot(src, stereo)
    local ped = GetPlayerPed(src)
    local at, bucket = where(stereo)
    if ped == 0 or not at or bucket ~= GetPlayerRoutingBucket(src) then return end
    local distance = #(at - GetEntityCoords(ped))
    if distance < (isBoombox(stereo) and Config.boomboxDistance or Config.maxDistance) + 10 then return distance end
end

local percent = { type = 'integer', min = 0, max = 100 }
local settings = {
    type = 'table', strict = true,
    fields = {
        mode = { type = 'string', enum = { 'clear', 'bass' } },
        eq = { type = 'array', min = 10, max = 10, items = { type = 'integer', min = -9, max = 9 } },
        volume = percent,
        sub = percent,
        rattle = percent,
    },
}

local stereoId = { type = 'integer', min = -1000000, max = 65535 }

-- The songs move on for the player who put them on, wherever they are. Everything else is done from the seat, or by the
-- boombox.
local function findStereo(src, id, action)
    local boombox = isBoombox(id)
    if action == 'next' then
        local stereo = boombox and id or NetworkGetEntityFromNetworkId(id)
        local radio = radios[stereo]
        if not radio then return nil, 'missing' end
        if radio.owner == src then return stereo end
    end
    if boombox then
        if Boombox.inReach(src, id) then return id end
        return nil, 'far'
    end
    local ped = GetPlayerPed(src)
    if ped == 0 then return nil, 'seat' end
    local car = GetVehiclePedIsIn(ped, false)
    if car == 0 or NetworkGetNetworkIdFromEntity(car) ~= id then return nil, 'seat' end
    if not Config.passengers and GetPedInVehicleSeat(car, -1) ~= ped then return nil, 'driver' end
    if not Install.has(car) then return nil, 'notInstalled' end
    return car
end

function Stereo.off(stereo)
    radios[stereo] = nil
end

---A song put on counts for Popular. Starting the same one over and over counts once, so nobody lifts a song alone.
local function countPlay(src, track)
    local mine = counted[src] or {}
    counted[src] = mine
    local now = GetGameTimer()
    if mine[track] and now - mine[track] < AGAIN then return end
    mine[track] = now
    local this, last = monday(0), monday(1)
    local week = plays[this] or {}
    week[track] = (week[track] or 0) + 1
    plays = { [this] = week, [last] = plays[last] }
    popular, playsChanged = nil, true
end

---Tells everyone near the stereo but `src`, who gets it as the answer.
local function publish(src, stereo, radio, now)
    revision = revision + 1
    radio.revision = revision
    local entry = snapshot(stereo, radio, now)
    for _, player in ipairs(GetPlayers()) do
        player = tonumber(player)
        if player ~= src and earshot(player, stereo) then TriggerClientEvent('tr_carplay:sync', player, entry) end
    end
    return true, entry
end

TR.callback.register('tr_carplay:control', function(src, id, action, track, mix, seconds)
    local stereo, problem = findStereo(src, id, action)
    if not stereo then return false, problem end

    local now = GetGameTimer()
    local radio = radios[stereo]
    if action == 'play' or action == 'next' then
        if not validTrack(track) then return false, 'invalid' end
        local queue = radio and radio.queue or {}
        radio = {
            track = track, session = revision + 1, started = now, position = 0, paused = false,
            owner = action == 'next' and radio.owner or src, emptySince = radio and radio.emptySince,
            queue = queue, queued = take(queue, track, action == 'next') and action == 'next',
        }
        radios[stereo] = radio
        countPlay(src, track)
    elseif not radio then
        return false, 'missing'
    elseif action == 'pause' and not radio.paused then
        radio.position = radio.position + (now - radio.started) / 1000
        radio.paused = true
    elseif action == 'resume' and radio.paused then
        radio.paused = false
        radio.started = now
    elseif action == 'seek' then
        radio.started = now
        radio.position = seconds
    end

    radio.mix = mix
    if action ~= 'next' then radio.emptySince = nil end
    return publish(src, stereo, radio, now)
end, {
    rateLimit = { max = 15, window = 1000 },
    schema = {
        stereoId,
        { type = 'string', enum = { 'play', 'next', 'mix', 'pause', 'resume', 'seek' } },
        { type = 'string', max = 1024 },
        settings,
        { type = 'number', min = 0, max = 86400 },
    },
})

-- What everyone by the stereo wants to hear next, before its playlist goes on.
TR.callback.register('tr_carplay:queue', function(src, id, action, track)
    local stereo, problem = findStereo(src, id, 'next')
    if not stereo then return false, problem end
    local radio = radios[stereo]
    take(radio.queue, track)
    if action == 'add' then
        if not validTrack(track) then return false, 'invalid' end
        if #radio.queue >= MAX_NEXT then return false, 'full' end
        radio.queue[#radio.queue + 1] = track
    end
    return publish(src, stereo, radio, GetGameTimer())
end, {
    rateLimit = { max = 10, window = 1000 },
    schema = {
        stereoId,
        { type = 'string', enum = { 'add', 'remove' } },
        { type = 'string', min = 1, max = 1024 },
    },
})

-- Kept on the car, so everyone near it sees its screen, also who comes by later.
if Config.screen == 'dash' then
    local function number(min, max) return { type = 'number', min = min, max = max } end
    TR.callback.register('tr_carplay:place', function(src, id, spot)
        local car, problem = findStereo(src, id, 'place')
        if not car then return false, problem end
        Entity(car).state:set('tr_carplay:screen', spot, true)
        return true
    end, {
        rateLimit = { max = 3, window = 1000 },
        schema = {
            { type = 'integer', min = 1, max = 65535 },
            {
                type = 'table', strict = true,
                fields = {
                    x = number(-1.0, 1.0), y = number(-3.0, 9.0), z = number(-1.0, 4.0),
                    slope = number(-45, 45), tilt = number(-90, 90), turn = number(-360, 360),
                    low = { type = 'boolean', optional = true },
                },
            },
        },
    })
end

TR.callback.register('tr_carplay:off', function(src, id)
    local stereo, problem = findStereo(src, id, 'off')
    if not stereo then return false, problem end
    if not radios[stereo] then return false, 'silent' end
    Stereo.off(stereo)
    return true
end, { rateLimit = { max = 3, window = 1000 }, schema = { stereoId } })

TR.callback.register('tr_carplay:nearby', function(src)
    local ped = GetPlayerPed(src)
    local result, away, now = {}, {}, GetGameTimer()
    if ped == 0 then return result, now end
    local current = GetVehiclePedIsIn(ped, false)
    for stereo, radio in pairs(radios) do
        if where(stereo) then
            local distance = earshot(src, stereo)
            if distance then
                local entry = snapshot(stereo, radio, now)
                entry.distance = stereo == current and -1 or distance
                result[#result + 1] = entry
            elseif radio.owner == src then
                away[#away + 1] = snapshot(stereo, radio, now)
            end
        end
    end
    table.sort(result, function(a, b) return a.distance < b.distance end)
    while #result > Config.maxRadios do table.remove(result) end
    -- Out of earshot, but their game has to know when the song ends to move the playlist on.
    for _, entry in ipairs(away) do result[#result + 1] = entry end
    return result, now, GetPlayerRoutingBucket(src)
end, { rateLimit = { max = 4, window = 1000 }, schema = {} })

-- The songs only, not who put them on.
TR.callback.register('tr_carplay:popular', function()
    local this = monday(0)
    if popular and popularWeek == this then return popular end
    local times = {}
    for _, week in ipairs({ plays[this] or {}, plays[monday(1)] or {} }) do
        for track, count in pairs(week) do times[track] = (times[track] or 0) + count end
    end
    popular, popularWeek = {}, this
    for track in pairs(times) do popular[#popular + 1] = track end
    table.sort(popular, function(a, b) return times[a] > times[b] or times[a] == times[b] and a < b end)
    for i = #popular, POPULAR + 1, -1 do popular[i] = nil end
    return popular
end, { rateLimit = { max = 3, window = 1000 }, schema = {} })

-- Only where the player stands, and out of how many. Not who the others are.
TR.callback.register('tr_carplay:rank', function(src, last)
    local week = listened[monday(last and 1 or 0)] or {}
    local mine = week[GetPlayerIdentifierByType(src, 'license')]
    if not mine then return end
    local place, total = 1, 0
    for _, seconds in pairs(week) do
        total = total + 1
        if seconds > mine then place = place + 1 end
    end
    return { place = place, total = total }
end, { rateLimit = { max = 3, window = 1000 }, schema = { { type = 'boolean' } } })

---Adds a round to everyone in a car with music on, and forgets the weeks before the last one.
local function countListeners(seats)
    local this, last = monday(0), monday(1)
    local week, counted = listened[this] or {}, false
    for player, car in pairs(seats) do
        local license = GetPlayerIdentifierByType(player, 'license')
        if license and radios[car] and not radios[car].paused then
            week[license] = (week[license] or 0) + ROUND
            counted = true
        end
    end
    if not counted then return end
    listened = { [this] = week, [last] = listened[last] }
    SetResourceKvp('listened', json.encode(listened))
end

AddEventHandler('entityRemoved', function(entity) radios[entity] = nil end)

---Someone in the car, or someone who hears the boombox.
---@return integer?
local function someoneAt(stereo, except)
    for _, player in ipairs(GetPlayers()) do
        player = tonumber(player)
        local ped = GetPlayerPed(player)
        local there = ped ~= 0 and (isBoombox(stereo) and earshot(player, stereo) or GetVehiclePedIsIn(ped, false) == stereo)
        if there and player ~= except then return player end
    end
end

-- Someone else there keeps the songs coming.
AddEventHandler('playerDropped', function()
    local src = source
    counted[src] = nil
    for stereo, radio in pairs(radios) do
        if radio.owner == src then radio.owner = someoneAt(stereo, src) or src end
    end
end)

CreateThread(function()
    while true do
        Wait(ROUND * 1000)
        local now = GetGameTimer()
        local seats = {}
        for _, player in ipairs(GetPlayers()) do
            local ped = GetPlayerPed(player)
            if ped ~= 0 then seats[player] = GetVehiclePedIsIn(ped, false) end
        end
        countListeners(seats)
        if playsChanged then
            playsChanged = false
            SetResourceKvp('plays', json.encode(plays))
        end
        for stereo, radio in pairs(radios) do
            if not where(stereo) then
                radios[stereo] = nil
            elseif someoneAt(stereo) then
                radio.emptySince = nil
            else
                radio.emptySince = radio.emptySince or now
                if now - radio.emptySince >= Config.emptyMinutes * 60000 then radios[stereo] = nil end
            end
        end
    end
end)
