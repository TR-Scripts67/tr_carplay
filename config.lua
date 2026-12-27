Config = {
    command = 'carplay',
    offCommand = 'radiooff',
    muteCommand = 'radiomute',
    moveCommand = 'radiomove',
    key = 'F9',
    boomboxItem = 'boombox',
    needItem = false, -- true: only cars where a player has installed the item below have CarPlay
    carplayItem = 'carplay',
    screen = 'dash', -- 'dash' (a screen on the dashboard) or 'window'
    passengers = true, -- false lets only the driver use the stereo
    maxDistance = 250, -- meters, faint from about 120
    boomboxDistance = 80,
    maxRadios = 3,
    volume = 55,
    talkVolume = 30, -- percent of the music left while someone near you talks, 100 to not turn it down
    emptyMinutes = 12, -- with nobody in the car, or nobody who hears the boombox

    -- Exact HTTPS hosts serving audio with CORS enabled.
    audioHosts = { 'upload.wikimedia.org', 'cdn.pixabay.com', 'archive.org', 'mdn.github.io' },
}
