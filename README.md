# tr_carplay

A car stereo with a tunable equalizer and bass boost, and a boombox with the same stereo in it. Everyone near the car
hears it: clear inside, muffled outside, louder through an open door or trunk, and higher and lower in pitch as it
drives by. Needs OneSync and tr_core 1.9.0 or newer. [Docs](https://docs.tr-scripts.com/tr_carplay)

- **F9** or `/carplay` opens it from any seat (`passengers = false` keeps it to the driver).
- The music goes down to `talkVolume` (30 %) while someone within 15 meters talks, and comes back when they stop. It
  works with any voice chat that uses FiveM's own (Mumble), as pma-voice does.
- `/radiomove` moves the screen on the dash.
- `/radiooff` turns off the stereo of the car you are in or the boombox in your hand, for everyone.
- `/radiomute` mutes every stereo for you.
- Songs repeat until they are changed or paused, or until there is one after them. A car left empty for 12 minutes goes
  quiet (`emptyMinutes`), and so does a boombox nobody is near.
- Everyone who can use the stereo can put songs up next, with the list button that shows on a song under the mouse. The
  whole car shares that list (50 songs at most). When it is empty, the playlist goes on where it was.
- Players make their own playlists, and can shuffle them. One song fades into the next for as long as the player who put
  them on is online, in the car or not. If they leave the server, someone else in the car takes over the list, but not
  their playlist. Playlists are saved on the player's computer, with the last 50 songs they put on and their sound
  settings, and are lost if they clear FiveM's `nui-storage`.

## Settings

The gear next to the equalizer opens what each player sets for themselves. Nobody else notices, and it is saved on their
computer with the rest.

- Music from other cars and boomboxes: off, or quieter. Any car they sit in still plays, as does a boombox in their
  hand or with their songs on.
- How much music is left while someone talks (`talkVolume` in the config until they change it).
- How long one song fades into the next, 3 to 12 seconds, for the music they put on.
- Whether the next car starts at the volume they left the last one at, instead of `volume` in the config.
- With screens on the dash: F9 opens the window instead, and the screens in other cars are hidden.
- The Weekly Wrapped without its music or its message.
- Clearing the recently played songs.

## The screen on the dash

With `screen = 'dash'` in the config, the stereo is a screen that stands on the dashboard. F9 puts it where the car has
room, moves the camera in front of it and opens the stereo over it, so clicking, typing and pasting work as in any
window.

`/radiomove` moves it: the arrow keys along the dash, Shift with up and down for its height, scrolling to turn it. A
click puts it down and right click cancels. The player's game remembers the place for every car of that model.

Everyone nearby sees the same screen with the song, its cover, where it is, what is up next and the volume. The pages
the player has open (search, playlists, equalizer) stay their own. A screen is drawn from 30 meters, and the four
closest with a song on have a live picture from 12. It is bright enough to read by day and dims at night and indoors
(`DIMMED` in `client/screen.lua`).

With `screen = 'window'` there is no screen and F9 opens the window. Bikes, boats and aircraft always do that.

`client/dashes.lua` has the place for 649 of GTA's own cars, measured from their models by
`dev/tools/carplay/dashes.ps1`. In any other car, add-on cars too, the first F9 has the player pick the place. The
models are built by `props/display/build.py` (Blender) into `stream/display`.

## The boombox

Using the `boombox` item takes it in the player's hand, and using it again puts it away, which turns it off. It also goes
away when they get in a car, swim, draw a weapon, go down or no longer have the item. They can't sprint with it.

- **F9** opens its stereo while they carry it.
- Standing still with it, they can target the ground near them to put it down: a see-through copy shows where it goes,
  and they walk up and set it down there.
- On the ground, target opens it or picks it up. Anyone next to it can do both, so it can be stolen.
- The music plays on from the hand to the ground and back. It is heard up to `boomboxDistance` meters away.
- A boombox on the ground is no longer in anyone's inventory. It stays there through restarts, switched off, until
  someone picks it up.

Add the item from `install/ox_inventory/items.lua` or `install/qb-inventory/items.lua`, copy `install/images/boombox.png`
to the inventory's images and restart the server. The item's name is `boomboxItem` in the config. The model is built by
`props/boombox/build.py` and the animations by `props/boombox/anim.py` (Blender) into `stream/boombox`.

## Weekly Wrapped

Every Monday the stereo has the player's last week as a story: minutes of music, the loudest day, their place on the
server, top artist, top songs, top speed with the song that was on, what kind of listener they are, and a tape with all
of it that plays their top songs. A click on the right or left side goes on or back, as do the arrow keys. Holding the
mouse or Space stops it, and Esc closes it.

Their own songs play softly under it: the top song on the slides it is on, the artist's and the fastest one on theirs,
and a mix of the rest in between. Only the one watching hears that, and the cars are silent for them until it closes.
Nobody else notices, and it doesn't count as listening.

It opens from the sidebar on the songs page. A new one is also on top of that page and in the player until it has been
watched, and the player gets one message when they first hear music that week. After 5 minutes of music there is also
"This week so far", and a week with less is never shown.

Only music heard inside a car counts, whoever put it on, and not while it is paused or muted. All of it stays on the
player's computer (`nui-storage`), for three weeks. The server only keeps how long each player listened this week and
the last, by license, and tells a player their place and out of how many. That slide shows from 3 listeners.

The texts are the `wrapped` ones in `locales/en.json`. `language` there sets how dates and numbers are written. "Wrapped"
is Spotify's name for theirs, so change it there before you sell this.

## Music

| Source | Equalizer, bass boost, heard outside |
| --- | --- |
| Search (Audius) | yes |
| Link to an audio file on a host in `audioHosts` | yes |
| YouTube link | yes |

Popular songs, shown first, are the 30 put on most on the server this week and the last. A song counts when someone puts
it on, in a car or on a boombox; the same player putting the same song on again counts again after 30 minutes, so
nobody lifts a song alone. The server keeps the counts by week, not who put the songs on. Each player's game names the
songs itself, from YouTube or Audius. A new server starts with an empty list.

Audius is a free catalogue that anyone can upload to. Famous songs are often there only as a remix, a cover or an
unofficial upload, so the list shows who uploaded each one and marks the remixes and covers. Searches and streams go
from the player's game straight to Audius. Remixes, covers and loose matches stay behind a button under the results.

A YouTube link plays in YouTube's own player, out of sight, and nothing is downloaded. The stereo shapes that player's
sound, which only works because FiveM runs its browser with web security off. If FiveM ever turns that on, YouTube links
still play, without the equalizer. Videos whose owner doesn't allow embedding won't play. Hiding the player and changing
its sound is not something YouTube's terms for developers allow.

A host in `audioHosts` has to send CORS headers, or the sound can't be shaped.

## Working on it

The page's source is `dev/carplay-web`. From `dev/`:

```
npm run dev:carplay       # browser preview at http://localhost:5188, with the server faked
npm run build:carplay     # rebuild tr_carplay/web/dist
npm test -- tr_carplay
```

A normal browser plays YouTube links without the equalizer. To try it, start Chrome with a separate `--user-data-dir`
and `--disable-web-security --disable-site-isolation-trials`.

At `?screen=1` the preview is the page on the car's screen, which stays empty until it is sent something to show.

The preview has a made-up last week for the Weekly Wrapped. F9 opens the stereo. With it closed, 1 puts you in the car,
2 behind it, 3 behind it with a door open, and 4 has someone talk. 5 is a boombox in your hand and 6 one on the ground. 