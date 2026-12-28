# EVERMALL

A co-op horror puzzle game for Roblox (1 to 6 players), built from two ideas
Chloe posted in the Jeremy Anderson Tech Discord on 14 Dec 2026:

1. a horror / puzzle game set in a surreal supermarket, in the style of the
   backrooms games
2. "Mall World": the endless, shifting shopping mall that thousands of people
   report dreaming about, as the map

EVERMALL puts the supermarket inside the mall. Everything in it is original:
the name, the stores, the products and the Night Manager. It does not use the
name or artwork of any real attraction or brand, so there is nothing to license.

## The game in one minute

You fall asleep in a parking lot and wake up in the atrium of a mall that
closed years ago. To wake up you need three stamps on your loyalty card and
then the exit, before closing time (12 minutes). Each dream draws three of
these seven puzzles, and only their pieces are built, so the card changes:

| Stamp | Where | Puzzle |
| --- | --- | --- |
| Groceries | Pleasant Goods supermarket | The shopping list is three riddles. Put the three matching products in the shared cart and check out. A wrong cart is restocked and makes noise. |
| Security | Mall Security office | Four stores hide a coloured SALE tag with a digit. The atrium directory shows the colour order. Enter the code at the keypad, then stamp the card inside. |
| Maintenance | Maintenance room | Find three fuses around the mall and fit them to the main breaker. |
| Phones | Corridors | A pay phone rings somewhere (the card says near which store). Answer three. Every ring also calls the Night Manager to that phone. |
| Time clocks | The four corner junctions | Punch all four staff time clocks inside one 75-second countdown, or they reset. |
| Arcade | A token dispenser in the corridors, three cabinets in ARCADE (OUT OF ORDER) | Take tokens from the dispenser (two at a time), then beat each cabinet. Each runs a different game: HIGH SCORE (stop a sweeping marker in the lit zone, three times), CLAW MACHINE (drop the claw over the prize, twice) and QUICK DRAW (press when the lamp turns green, three times; pressing early loses). A miss costs the token and pages the Night Manager, and while a game is open its sound covers the heartbeat. Chloe's idea. |
| Returns | A cart in the atrium, three stores | Three parcels each name a store. Carry them one at a time to the returns hatch in that store. The wrong store sends the parcel back and pages the Night Manager. |

`Config.FORCE_OBJECTIVES` pins a set of three.

New players get a guide: an on-screen marker pointing at the nearest place a
stamp is handed in (never at the hidden pieces), then at the exit once it
opens. It is on for a player's first three dreams and has an on/off button on
the loyalty card.

Working against you:

- **The Night Manager** walks the floor. It sees further when your flashlight
  is on, loses you after a few seconds without line of sight, and sends anyone
  it reaches to Lost & Found. Photo booths are hiding places.
- **The mall shifts.** Every 75 to 110 seconds the lights stutter, a different
  set of security shutters drops, and the mannequins have moved.
- **The mannequins.** One in the same store as you edges closer whenever
  nobody is looking at it. If it reaches you, your flashlight dies and the
  Night Manager is called to the spot.
- **The battery.** The flashlight drains. Batteries are scattered in stores.
- **Every dream is different.** Store order, doors, puzzle locations, the
  shopping list and the code are generated per round.
- **Bigger groups, more trouble.** A second Night Manager joins when four or
  more players start a dream.
- **It goes down.** Every dream somebody wakes up from sends that server's
  next dream one level deeper (B1 to B4): the Night Manager is a little
  faster, the mall shifts sooner, the lights are dimmer and a different
  colour on each level, and Mall Tokens pay 25% more per level. A dream nobody wakes from goes back to the ground floor.
  Settings are in `Config.DEPTH`; `Config.FORCE_DEPTH` pins a level.
- **Running.** Hold Shift (or the RUN button, which toggles for touch
  screens) to run at 20 instead of 16 while the stamina bar lasts: four
  seconds from full, eight to refill. Run it empty and you are winded until
  some comes back. Coffee runs at the same speed for free; puddles slow
  running like walking. Settings are in `Config.SPRINT`.
- **Restrooms.** From level B1 down, one store is the restrooms: a row of
  stalls with low partitions and no doors. Chloe's idea.
- **The hospital and the school.** From level B2 down, one corridor is a
  hospital ward (gurneys, drip stands) and one is a school hallway (lockers).
  Chloe's idea.
- **The dream map.** One torn piece of a map lies in a store in every dream.
  Found pieces fill in a nine-tile map on the HUD (M, or the MAP button):
  the mall, the hospital, the school, the sky highway and so on. The
  collection is saved; all nine pay 400 Mall Tokens and a badge. The map is
  our own, written in `Config.MapPieces`. Chloe's idea.
- **Loose change.** Ten coins lie on corridor floors, worth 5 Mall Tokens
  each to whoever walks over them. Chloe's idea.
- **Flash flood.** Every couple of minutes rain comes through the atrium
  roof and leaves seven puddles in the corridors for 45 seconds. Walking
  through one is 40% slower; store floors stay dry. Settings are in
  `Config.FLOOD`. Chloe's idea.
- **Small print.** Every Pleasant Goods product has a label the player reads
  when they pick it up, and five of the seventeen products are Chloe's.
- **Vending machines.** Four stand in the corridors of every dream and take
  Mall Tokens: Dream Soda (Chloe's: puzzle pieces and batteries glow through
  walls for 15 seconds, through a blur, 35 tokens), coffee (run faster for 25 seconds, 40 tokens), batteries
  (flashlight to full, 25) and a wind-up toy (the Night Manager comes to the
  machine five seconds later, 30). Nothing is charged unless the boost is
  given. Items and prices are in `Config.Vending`.
- **Staff memos.** Two sheets of paper lie on corridor floors in every dream,
  drawn from a set of twelve. Reading one adds it to the collection of
  everyone in the dream (saved, counted in the wallet) and pays 20 Mall
  Tokens the first time; the full set pays 300 and a badge. The set is
  `Config.Memos`; add lines to grow it.
- **Tonight's special.** After the first dream on a server, each dream may draw
  a modifier: Power Saving (corridor lights off, batteries last longer), Double
  Shift (two Night Managers), Clearance Event (shorter dream, double pay) or
  Stock Take (shutters move twice as often). `Config.FORCE_MODIFIER` pins one
  for an event.

New players get three short tips in their first dream. Players waiting in Lost
& Found can watch teammates with the WATCH button.

There is also a **bonus job** each dream: Lost & Found reports one missing item
(by a hint), five items lie around the corridors, and handing in the right one
pays every player still inside. The wrong one rings the desk bell.

A teammate can free everyone in Lost & Found from the claim desk outside it.
Solo players, or a whole team that is caught, have 15 seconds to use a
Wake-Up Token.

**Launching:** `docs/LAUNCH.md` has the gates to clear before going public,
the store page copy, and the exact passes, products and badges to create.
`docs/STORE-ART.md` has image prompts for the icon, thumbnails and item icons.

**Seeing it without Roblox:** `build/preview/` is a three.js page that draws one
generated mall from the same parts the game builds (serve the folder with any
static web server and open `index.html`). It shows layout and colour, lit
approximately; it is not the game. `tools/make_preview.py` regenerates its data.

## Open it

1. Roblox Studio > File > Open from File > `build/Evermall.rbxl` (Studio's own
   binary format) or `build/Evermall.rbxlx` (the same place as XML).
2. Press Play. The whole world is built by script when the server starts, so
   the Explorer looks empty until then.
3. File > Publish to Roblox when you are ready. Then in Game Settings >
   Security turn on **Enable Studio Access to API Services**, or progress will
   not save while testing in Studio.

If you use Rojo, `default.project.json` maps `src/` onto the same structure.
`python3 tools/build_place.py` rebuilds the place file from `src/`.

## Monetization (built in, switched off until you add IDs)

All prices and IDs are in `src/ReplicatedStorage/Shared/Config.luau`. Create
each item in Creator Hub > your experience > Monetization, paste its ID over the
`0`, and the shop button changes from SOON to BUY. Purchases are granted and
validated on the server.

| Item | Type | What it does | Suggested price |
| --- | --- | --- | --- |
| Wake-Up Token x1 / x5 | Developer product | Get back up after being caught | 25 / 99 R$ |
| Mall Tokens 250 / 1,000 / 3,000 | Developer product | Soft currency for cosmetics | 49 / 149 / 399 R$ |
| Lifetime Member | Game pass | 2x Mall Tokens, gold title, two exclusive beams | 299 R$ |
| Light Sleeper | Game pass | One free wake-up every dream | 199 R$ |

Also in place: Mall Tokens earned by playing (stamps, escapes, the bonus job, a
daily streak), a token-priced Wake-Up Token so non-payers have a route,
flashlight beams, titles and trails (which other players see) to spend on,
priced from 100 to 1,200 Mall Tokens, a 10% token bonus for Roblox
Premium members, and saved progress.

Growth levers, also in `Config.luau` and also off until filled in:

| Lever | Setting | What it does |
| --- | --- | --- |
| Promo codes | `Config.Codes` | Typed into the shop, once per player. `WELCOME` and `MALLWORLD` are set up; add one whenever you post on Discord or TikTok. |
| Group perk | `Config.GROUP_ID` | Group members get a free Wake-Up Token with each daily reward, a reason to join the group. |
| Badges | `Config.Badges` | Six badges (first dream, full card, first escape, ten escapes, rescuer, caught). |
| Leaderboard | automatic once published | "Most escapes" board on the front of the mall. |
| Daily shift tasks | `Config.DailyTasks` | Three tasks a day, the same for everyone, paying Mall Tokens on completion. Listed at the top of the shop. |
| Analytics | automatic once published | Onboarding funnel, Mall Token sources and sinks, and how each dream ended, in Creator Hub > Analytics. |

The server checks that a player is really standing at a prompt or the exit
before acting on it, so a modified client cannot set off every puzzle from the
atrium to farm Mall Tokens.
 Not code, but worth doing in Creator Hub: set a private server
price, and fill in the Maturity & Compliance questionnaire (the game has
repeated scary moments and no blood or violence).

The biggest thing the game does not have yet that horror games on Roblox earn
from is more floors or chapters to come back for.

## What still needs you

- **Sound.** Placeholder only. With no audio IDs set, the client uses the few
  sounds that ship inside Roblox (clicks, a ping, a bass note) for button and
  flashlight clicks, a stamp chime, a heartbeat as the Night Manager closes in,
  and pay phones that ring from where they stand. Those file names were not
  checked against a live Roblox client; any that are missing are just silent.
  There is no ambience or music. `Config.Sounds` has five slots (ambience,
  shift, stamp, caught, heartbeat) for audio asset IDs you have rights to.
- **A playtest in Studio.** See "How this was tested". Roblox Studio was not
  installed on the machine this was built from.
- **Art.** Still plain parts, now dressed: lit storefront frames, display
  cases, rugs, hanging signs, an atrium landmark and colour grading. Meshes,
  textures and a modelled Night Manager would change how it feels more than
  any code.
- **Phone layout.** The HUD scales down, but nobody has held it on a phone.

## How this was tested

Not in Roblox Studio. It was checked two ways without it:

1. Every script passes `luau-lsp analyze` in strict mode against the Roblox API
   type definitions, which catches misspelled properties, methods and enums.
2. `tests/` contains a small mock of the Roblox engine and a bot playthrough:
   40 generated malls are checked for blocked doorways, missing walls,
   unreachable rooms and unreachable prompts, then bots play three full rounds
   against the real server script, with one bot also running the real client
   script (all seven stamp puzzles, escaping, the bonus job, everyone caught,
   closing time, late join, death, a player leaving, a four-player dream; and
   on the client the HUD, shop purchases, promo codes, the keypad and the
   Lost & Found panel, the guide marker, sound hooks, analytics, the
   far-away-prompt checks, and the level going down after an escape and back
   up after a wipe). About 23,720 checks. The mall generator is checked on every level from the ground floor to B4. One of them runs the Night Manager on its own: called to a far vending machine it walks there, and on level B4 it covers the same route 8% faster. The test engine also fails any run
   in which a model ends up at an invalid position.
   `python3 tools/run_tests.py /path/to/luau` runs it.

3. The place file is opened with rbx-dom, the Roblox file library Rojo is built
   on (`tools/rbxcheck`), which also writes the binary `Evermall.rbxl`.

4. `python3 tools/check_compile.py /path/to/luau` compiles every script with
   the real Luau compiler and reports how many more top-level names each one
   can hold. Luau allows 200 per function, the type checker does not check it,
   and the client script once went over (the playthrough caught it before it
   reached Roblox, where the script would not have run at all). New client
   code with many names of its own goes in a `do` block or a module.

5. `python3 tools/run_tests.py /path/to/luau tests/soak.luau` is the soak
   test. The playthrough checks each feature on its own, with most of the
   others switched off; the soak has every feature on, as it ships, and four
   bots doing random things for twenty minutes of game time: walking anywhere,
   using anything with a prompt, pressing every HUD button, sending the server
   every kind of message with sensible and with nonsense arguments, getting
   caught, leaving, coming back, respawning. It checks one thing: that no
   script errors. It prints which features the run reached. Change `SEED` at
   the top for a different twenty minutes; a run takes about 25 seconds. It is
   not part of the standard check because it is random: run a handful of seeds
   after adding a feature.

What that cannot tell you: how it looks and sounds, how the character physics
feel, whether the Night Manager is too fast or too slow for real players, and
how the HUD is laid out on a real screen (the tests press its buttons, they do
not look at it).

**Testing in Studio.** When the game runs in Roblox Studio a test panel
appears on the left of the screen: open the doors now, stamp the next puzzle,
add tokens, call the Night Manager, get caught, close the mall, and pin the
next dream's level, modifier and puzzle set. The server only honours it in
Studio. `docs/PLAYTEST.md` is the checklist for the first run. If a script
error happens during a dream, it is logged, shown on screen in Studio, the
dream is closed down and the next one starts.

**Place file settings.** `tools/build_place.py` turns streaming off (the
client scripts expect the whole mall to be loaded) and asks for Future
lighting. The big ceiling lights cast shadows so their light stops at walls;
`Config.LIGHT_SHADOWS = false` turns that off. `tools/rbxcheck` reads the
binary place file back after writing it.

Known rough edges: the Night Manager is moved by the server every frame, so it
may look slightly steppy on a slow connection, and when it chases someone
inside a room it goes straight at them, through shelves.

## Files

```
src/ReplicatedStorage/Shared/Config.luau     every number, name, price and ID
src/ReplicatedStorage/Shared/Layout.luau     the mall grid, doors, shutters, path-finding
src/ServerScriptService/Evermall/Main.server.luau   rounds, puzzles, players
src/ServerScriptService/Evermall/Mall.luau   builds the mall from parts
src/ServerScriptService/Evermall/Manager.luau the Night Manager
src/ServerScriptService/Evermall/Data.luau   saving, passes, products, shop
src/ServerScriptService/Evermall/Lobby.luau  the parking lot
src/ServerScriptService/Evermall/Build.luau  part helpers
src/StarterPlayer/StarterPlayerScripts/Client.client.luau   HUD, shop, keypad, effects
```
