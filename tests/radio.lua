T.resource = 'tr_carplay'
T.boot('server', {})
local look
function CreateThread(fn) look = coroutine.wrap(fn) end
function Wait() coroutine.yield() end
function GetVehiclePedIsIn(ped) return ped <= 2 and 100 or 0 end
function NetworkGetNetworkIdFromEntity(car) return car + 1 end
function NetworkGetEntityFromNetworkId(id) return id - 1 end
function GetPlayers() return { '1', '2' } end
function GetPedInVehicleSeat(car, seat) return 1 end
assert(load(LoadResourceFile(T.resource, 'config.lua')))()
local date, sunday, stored, played = os.date, os.time({ year = 2026, month = 12, day = 13, hour = 23 }), nil, nil
local today = sunday
os.date = function(format, time) return date(format, time or today) end
function GetPlayerIdentifierByType(src, kind) return kind .. src end
function GetResourceKvpString(key) return key end
function SetResourceKvp(key, value) if key == 'plays' then played = value else stored = value end end
json.encode = function(value) return value end
json.decode = function(key)
    if key == 'plays' then
        return { ['2026-11-23'] = { ['yt:oldoldoldol'] = 99 }, ['2026-11-30'] = { ['yt:lastweek000'] = 3 }, ['2026-12-07'] = { ['yt:thisweek000'] = 2 } }
    end
    return { ['2026-11-23'] = { license1 = 900 }, ['2026-11-30'] = { license1 = 20 }, ['2026-12-07'] = { license8 = 25, license9 = 600 } }
end
assert(load(LoadResourceFile(T.resource, 'server/main.lua')))()

local function request(src, action, ...)
    T.fromClient(src, '__tr_cb:tr_carplay:' .. action, T.resource, 123, ...)
    local args = T.clientEvents[#T.clientEvents].args
    if not args[2] then return false, args[3] end
    return args[3], args[4]
end

local mix = { mode = 'bass', volume = 60, sub = 80, rattle = 42, eq = { 4, 5, 2, -2, -1, 0, 1, 0, 1, 1 } }
local function control(action, track, pos, src)
    return request(src or 1, 'control', 101, action, track or '', mix, pos or 0)
end

local SONG = 'yt:fHI8X4OXluQ'
local function popular(src) return request(src or 3, 'popular') end
local function top(list, n) return table.concat(list, ' ', 1, n or #list) end
T.check('popular is what was put on most this week and the last', top(popular()) == 'yt:lastweek000 yt:thisweek000')

T.check('passenger accepted', control('play', 'yt:fHI8X4OXluQ', 0, 2))
Config.passengers = false
T.check('passenger denied when only the driver may', not control('play', 'yt:fHI8X4OXluQ', 0, 2))
T.check('pedestrian denied', not control('play', 'yt:fHI8X4OXluQ', 0, 3))
T.check('foreign vehicle denied', not request(1, 'control', 202, 'play', 'yt:fHI8X4OXluQ', mix, 0))
T.check('unknown host denied', not control('play', 'https://other.invalid/file'))
T.check('malformed video denied', not control('play', 'yt:short'))
T.check('https accepted', control('play', 'https://archive.org/download/example/sample.mp3'))
T.check('video accepted', control('play', 'yt:abc1234_-56'))
mix.eq[4] = 100
T.check('overdrive denied', not control('play', 'yt:fHI8X4OXluQ'))
mix.eq[4] = -2
local ok, state = control('play', 'yt:fHI8X4OXluQ')
T.check('starts at zero', ok and state.position == 0)
local pushed = T.clientEvents[#T.clientEvents - 1]
T.check('others hear it right away', pushed.name == 'tr_carplay:sync' and pushed.args[1].session == state.session)
T.check('each player who puts a song on counts', top(popular(4), 3) == 'yt:lastweek000 ' .. SONG .. ' yt:thisweek000')
T.timer = 1234
local nearby = request(3, 'nearby')
T.check('late listener synced', #nearby == 1 and nearby[1].position == 1.234)
T.buckets = { [3] = 7 }
T.check('other bucket silent', #request(3, 'nearby') == 0)
T.coords = { [4] = vector3(300, 0, 0) }
T.check('out of range silent', #request(4, 'nearby') == 0)
control('pause')
T.timer = 5500
local _, held = control('mix')
T.check('pause survives mix change', held.position == 1.234 and held.paused)
control('seek', '', 8)
control('resume')
T.timer = 6000
control('resume')
local _, resumed = control('mix')
T.check('resume from seek', resumed.position == 8.5 and resumed.session == state.session)
local function seated(inside) GetVehiclePedIsIn = function(ped) return inside and tonumber(ped) <= 2 and 100 or 0 end end
control('play', 'yt:fHI8X4OXluQ')
seated(false)
T.check('seat needed to play', not control('play', 'yt:fHI8X4OXluQ'))
T.check('putting it on again soon after does not', top(popular(4), 3) == 'yt:lastweek000 ' .. SONG .. ' yt:thisweek000')
local moved, following = control('next', 'yt:abc1234_-56')
T.check('playlist moves on after stepping out', moved and following.track == 'yt:abc1234_-56')
T.check('only for who put it on', not control('next', 'yt:fHI8X4OXluQ', 0, 3))
T.check('next song checked too', not control('next', 'yt:short'))
T.coords[1] = vector3(500, 0, 0)
T.check('still followed from far away', #request(1, 'nearby') == 1)
T.coords[1] = nil
seated(true)
TriggerEvent('entityRemoved', 100)
T.check('despawn clears vehicle', #request(2, 'nearby') == 0)
T.check('catalog path rejected', not control('play', 'audius:abc/stream'))
T.check('catalog query rejected', not control('play', 'audius:abc?url=1'))
local accepted, result = control('play', 'audius:bbmrW')
T.check('catalog ID shared', accepted and result.track == 'audius:bbmrW')
T.check('files on the server denied', not control('play', 'song:../server.cfg'))
T.check('no song comes with the script any more', not control('play', 'demo'))
Config.passengers = true
control('play', 'yt:fHI8X4OXluQ')
local function line(src, action, track) return request(src, 'queue', 101, action, track) end
T.check('passenger puts songs up next', line(2, 'add', 'yt:aaaaaaaaaaa') and line(2, 'add', 'yt:bbbbbbbbbbb'))
local _, lined = line(1, 'add', 'yt:ccccccccccc')
T.check('everyone gets the same list', table.concat(lined.queue, ' ') == 'yt:aaaaaaaaaaa yt:bbbbbbbbbbb yt:ccccccccccc')
T.check('nobody outside adds to it', not line(3, 'add', 'yt:aaaaaaaaaaa'))
T.check('songs up next are checked', not line(1, 'add', 'https://other.invalid/file') and not line(1, 'add', 'song:../server.cfg'))
local _, skipped = control('next', 'yt:bbbbbbbbbbb', 0, 2)
T.check('next takes it off the list, with what would not load', skipped.queued and table.concat(skipped.queue, ' ') == 'yt:ccccccccccc')
T.check('a passenger who skips leaves the songs to who put them on', skipped.owner == 1)
T.timer = T.timer + 2000
local _, taken = line(2, 'remove', 'yt:ccccccccccc')
T.check('taken off again', #taken.queue == 0)
line(1, 'add', 'yt:ccccccccccc')
local _, other = control('play', 'yt:ddddddddddd', 0, 2)
T.check('another song leaves the list alone', not other.queued and #other.queue == 1 and other.owner == 2)
for i = 1, 60 do
    T.timer = T.timer + 200
    ok = line(1, 'add', ('yt:%011d'):format(i))
end
T.check('the list has an end', not ok and #select(2, control('mix')).queue == 50)
_G.source = 2
TriggerEvent('playerDropped')
T.check('someone else in the car takes over', select(2, control('mix')).owner == 1)
T.timer = T.timer + 2000
Config.passengers = false

local bag = {}
function Entity() return { state = { set = function(_, key, value, shared) bag[key] = shared and value end } } end
local function spot(x, model) return { x = x, y = 0.6, z = 0.2, slope = -3.0, tilt = 8.0, turn = -20.0, low = true, model = model } end
T.check('passenger cannot put up the screen', not request(2, 'place', 101, spot(0.1)))
T.check('not in another car', not request(1, 'place', 202, spot(0.1)))
T.check('driver can, for everyone', request(1, 'place', 101, spot(0.1)) and bag['tr_carplay:screen'].x == 0.1)
T.timer = T.timer + 2000
T.check('only inside the car', not request(1, 'place', 101, spot(40.0)) and bag['tr_carplay:screen'].x == 0.1)
T.check('nothing else along with it', not request(1, 'place', 101, spot(0.1, 'prop_tree')) and not bag['tr_carplay:screen'].model)
T.check('passenger cannot turn it off', not request(2, 'off', 101))
T.check('pedestrian cannot turn it off', not request(3, 'off', 101))

look()
for _ = 1, 3 do look() end
local rank = request(1, 'rank', false)
T.check('music in the car counts for who sits in it', stored['2026-12-07'].license1 == 30 and stored['2026-12-07'].license2 == 30)
T.check('place on the server', rank.place == 2 and rank.total == 4)
T.check('no place without music', not request(3, 'rank', false))
T.check('last week by itself', request(1, 'rank', true).total == 1)
T.check('older weeks are forgotten', not stored['2026-11-23'] and stored['2026-11-30'])
control('pause')
look()
T.check('paused does not count', stored['2026-12-07'].license1 == 30)
control('resume')
today = sunday + 7200
look()
T.check('a new week starts on Monday', stored['2026-12-14'].license1 == 10 and stored['2026-12-07'].license9 == 600)
T.check('a week before the last is left out of popular', not top(popular(4)):find('lastweek000'))
T.timer = T.timer + 30 * 60000
control('play', SONG)
T.check('the same player counts again after a while', popular(4)[1] == SONG)
look()
T.check('plays are kept for this week and the last', played['2026-12-14'][SONG] == 1 and played['2026-12-07'][SONG] == 2 and not played['2026-11-30'])
for i = 1, 31 do
    T.timer = T.timer + 100
    control('play', ('yt:%011d'):format(i))
end
T.timer = T.timer + 1000
T.check('popular has an end', #popular(4) == 30)
T.timer = T.timer + 2000
T.check('driver turns it off', request(1, 'off', 101) and #request(1, 'nearby') == 0)
T.check('playlist stays off', not control('next', 'yt:fHI8X4OXluQ'))
T.check('nothing left to turn off', select(2, request(1, 'off', 101)) == 'silent')
T.done('tr_carplay')
