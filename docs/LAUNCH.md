# EVERMALL launch kit

What "launch ready" means for this game, where it stands today, and everything
to paste into Roblox on the day. Tick the gates in order; each one can send you
back to fix something.

## Where it stands (26 Dec 2026)

| | Status |
| --- | --- |
| Game code | Complete for a first release |
| Automated checks | Passing: strict type check against the Roblox API, bots playing full rounds in a simulated engine, place file opens in the Rojo file library |
| Run in real Roblox | **Yes, briefly.** Jeremy ran it in Studio on 26 Dec (account CptNopeTech) and reported it "working pretty good". No detailed notes yet on look, sound or feel |
| Ownership and revenue | Jeremy and Chloe split revenue 50/50. Not public yet. Plan: create a Roblox group for the two of them (100 Robux), transfer the experience to it before going public (free, one-way), and set a 50/50 recurring split on the experience. The account's email must be verified before Roblox allows a transfer |
| Published | **Privately, 26 Dec**, under CptNopeTech. Experience ID 10795299187, place ID 131149127876863. Game access and audience are both Private. The place on Roblox carries the build with all nine badge IDs and the HUD fixes (checked in Studio at 9:20 PM) |
| Account | Roblox locked the account for "suspicious activity" on the evening of 26 Dec, after automated work in the browser (Creator Hub forms and a browser playtest). Jeremy unlocked it with the human check. Do playtests through Studio's built-in MCP server, not the browser, and keep Creator Hub automation to a minimum |
| Studio MCP | Connected to Claude Desktop 26 Dec. Opening a place through it leaves Studio without its Save and Publish menus, so only use it on a place Jeremy opened himself |
| Phones and tablets | **Layout done and checked in Studio's HUD preview 26 Dec** (phone sizes 844x390, 667x375, 640x360): thumb buttons for the light and running beside jump, a loyalty card that folds to its three stamps, panels sized to fit. **Not yet tried on a real phone**: touch feel, the notch, and frame rate with the mall's lighting are unknown |
| Art | **Visual pass 26 Dec, seen in Studio.** Still built from blocks, now dressed: violet dark and fog instead of black, pale ceilings with beams, floor inlays, wall trim and teal cove lights, each store with a lit sign, lit windows with stock and a door mat in its own colour, strange signs on the walls and hung from beams (Chloe's idea; 5 on the ground floor, 3 more per level down), a scrolling ticker, a slowly turning atrium sign, failing ceiling tubes, dust under the lamps, the Night Manager's glowing eyes and smile on a face in shadow, and neon plus a lit canopy on the mall's front. All values are in `Config.LOOK`. On touch screens the ceiling lights cast no shadows and the dust is off. **Frame rate on a real phone not measured** |
| Chloe's ideas | In the game: arcade puzzle, Dream Soda, her product names, flash floods, restrooms, hospital and school wings, dream map pieces, coins, strange signs, and as of 26 Dec the jump-scare button (60 Mall Tokens each; 45 s cooldown; nobody scared twice inside 90 s; anyone can switch scares off for themselves and then nothing is spent), an overgrown airport gate from level B3 down, and the dream map as a hand-drawn sheet the character holds up. The sheet has a floor plan side that draws itself as the player walks: squares they have stood in are inked, shops they have passed are pencilled in by name, and it starts blank every dream. Left out: one product name; a second one is held back |
| Sound | **First pass 26 Dec, not yet listened to by a person.** Tube hum as ambience ("Light Bulb Buzz 2 (SFX)", Pro Sound Effects), slowed bossa nova from the atrium sign that fades with distance ("Prima Bossa Nova", APM Music), and a stinger when caught ("Beautiful Horror - Stinger 1", APM Music): all free Creator Store audio from the libraries Roblox licenses for experiences, all confirmed to load in Studio. A looping heartbeat ("HEARTBEAT 01 96BPM", APM Music) replaces the built-in thump and quickens as the Night Manager closes in. Since 27 Dec the Night Manager's ring of keys jingles from his belt ("Coins Or Keys Jingle 3 (SFX)", Pro Sound Effects): heard from where he is out to 85 studs, near silent while he stands still, played 1.3x faster while he hunts; confirmed to load and play in Studio. Stamp and mall-shift still use built-in effects: nothing better turned up in the licensed libraries. Levels are in `Config.SOUND` |
| Friends | **Added 27 Dec.** An INVITE button in the wallet while out in the lot opens Roblox's own invite window (shown only when Roblox says the player may send invites; it showed in Studio, the window itself has not been opened on a live server). A dream shared with someone on your Roblox friends list pays both players 15% more Mall Tokens (`Config.FRIENDS`), with a one-line notice. Checked in the simulated playthrough only: it needs two real friend accounts in one server to see for real |
| Rewards Club | **Added 27 Dec, seen in Studio.** A season of 30 tiers climbed with Club Points (stamp 10, waking up 25, lost property 10, memo 5, map piece 5, consolation 5; 100 a tier). Every tier pays a free row to everyone at once (40 Mall Tokens, plus Wake-Ups, jump scares, a title, a beam and a trail at tiers 5 to 30); a Gold row (100 tokens a tier plus its own cosmetics) pays for players who bought the season's Gold Card, tiers already passed included. Nothing is random. The shop shows the tier, the next reward on each row and the card; the receipt shows the points a dream earned. A new season is `Config.SEASON.id` plus one. **The Gold Card has no product yet**, so the shop shows SOON |
| Wake Everyone, Welcome Pack | **Added 27 Dec, simulated only.** Wake Everyone brings back every player at Lost & Found, the buyer included; bought with nobody there it is kept as a charge. The Welcome Pack (500 tokens, 3 Wake-Ups, 2 jump scares, a beam) can be bought once per player and is offered on the receipt until it is. **Neither has a product yet.** To switch the three on: create Developer Products named Wake Everyone, Welcome Pack and Gold Card (suggested 59, 79 and 199 Robux), paste the IDs into `Config.Products`, and take the names off the not-created-yet list at the top of `tests/playthrough.luau` |
| Jobs | **Added 27 Dec.** Five jobs in the shop, bought with Mall Tokens and switched only out in the lot: Shopper (free, no perk), Runner (stamina lasts 1.5 times as long), Electrician (battery drains at 70%), Lookout (hears the Night Manager from 1.4 times as far), Medic (shoppers they claim are safe twice as long and each pays 20 tokens, shown on the receipt as RESCUE FEE). Numbers in `Config.JOB`. The Runner, Electrician and Medic perks are checked in the simulated playthrough; the Lookout's is a one-line change to the heartbeat distance that no test measures |
| Collections | **Added 27 Dec.** Three sets filled in by playing: the Lost Property Catalogue (5 items the team returns to the desk), Every Floor (waking up on each of the 5 levels) and Tonight's Specials (waking up during each of the 4 specials). Each new entry pays 15 to 25 Mall Tokens once; a finished set pays 300 to 400 and a cosmetic that cannot be bought. The shop shows each set's count and what is missing. Nothing is random |
| Weekly rotation | **Added 27 Dec.** Each UTC week one of tonight's specials is featured (three times as likely to be drawn, and a dream running it earns 1.5 times the Club Points), and one of four cosmetics is on sale for that week only, with the days left shown in the shop; it comes round again four weeks later. `Config.WEEKLY`; `shift` moves the rotation for testing or events |
| The ending | **Added 27 Dec, simulated only.** There is now a level B5, the last floor: two Night Managers are always on it, and a server reaches it after five dreams in a row that somebody wakes up from. Everyone who wakes up from it gets 500 Mall Tokens (THE LAST FLOOR on the receipt), the title Went All The Way Down, a closing line of their own, and an announcement to the server; the next dream is back on the ground floor. **The LastFloor badge has no ID yet** (`Config.Badges.LastFloor`): create it in Creator Hub and paste the ID. `Config.FORCE_DEPTH = 5` pins a server to B5 for testing |
| Weekly depth board | **Added 27 Dec.** A second board on the front of the mall, DEEPEST THIS WEEK, lists the eight players who woke up from the deepest level this UTC week and how many times. It fills from saved profiles, so a wake-up shows after the next save (every two minutes, or on leaving) |
| The night shift | **Added 27 Dec, simulated only.** A player signs up in the shop, out in the lot, to work the next dream as Assistant Night Manager alongside the real one: 150 Mall Tokens, taken only from the one player drawn for the shift when the doors open, and only with at least two players. They wear a dark silhouette with a red edge, a red glow, the jingling keys and an ASSISTANT MANAGER tag, wait out a 10 s head start, then walk at 15 (shoppers walk at 16) and send any shopper they touch to Lost & Found for 25 tokens each; hiding in a booth is safe from them. Shoppers are told who is on shift and earn 25% more that dream. Settings in `Config.NIGHTSHIFT`. It needs two real players, so nothing of it has been seen in the engine: the costume, the speed and how it feels to play both sides all want a session with a second person |
| Staff training | **Added 27 Dec, seen in Studio.** Five first goals, each paid once ever: flashlight on (10 Mall Tokens), run (10), hide in a photo booth (15), earn a loyalty stamp (15), wake up (50). Finishing all five pays 100 more and the title Passed Orientation. The step still to do is pinned above the messages inside a dream (with the key, or the thumb button on a phone) and the shop lists all five until they are done. Players who joined before this get it too. The pay shows on the receipt as STAFF TRAINING. Seen in Studio: the shop rows and the pinned line, on desktop and in the 844x390 phone preview. The steps themselves were run only in the simulated playthrough, so Jeremy's own training is untouched. Switch: `Config.TRAINING.enabled` |
| Payday | **Added 27 Dec, seen in Studio.** Mall Tokens for time in the game today (UTC), in the lot or in a dream, carried over if the player leaves and comes back the same day: 5 minutes 15, 10 minutes 50, 20 minutes 50, 30 minutes 75 and a Wake-Up Token (190 a day). The 10-minute packet is the big early one because Roblox counts a paying player towards Creator Rewards only after ten minutes of play that day. Packets pay themselves with a message; out of a dream the line under the clock counts down (PAY IN 4:41) and the shop names the next packet. Seen in Studio: the countdown and the shop row. A packet landing was run only in the simulated playthrough. Switch: `Config.PAYDAY.enabled`; amounts in `Config.PAYDAY.packets` |
| Scratch cards | **Added 27 Dec.** Every wake-up receipt has a scratch card stapled on in place of the foot line. The prize is drawn and handed over on the server as the receipt is sent; tapping the card only reveals it, and putting the receipt away unscratched shows it as a message. Prizes and odds: the Lucky Ticket Trail 0.5% (500 Mall Tokens for anyone who already has it), 250 Mall Tokens 1.5%, a Wake-Up Token 4%, a jump scare 9%, 50 Mall Tokens 25%, 20 Mall Tokens 60%. From level B3 down a card is drawn twice and the better prize kept. The two best prizes are announced to the server once the winner has scratched. Card prizes are paid exactly as printed (no membership or friends multiplier). The shop lists every prize with its odds. Cards are earned by playing and cannot be bought, with Robux or with Mall Tokens, which keeps them outside Roblox's rules for paid random items: do not add a way to buy one without adding the odds disclosure and the PolicyService check those rules ask for. Switch: `Config.SCRATCH.enabled`; `Config.SCRATCH.force` pins the draw for testing |
| Holding the elevator | **Added 27 Dec.** When nobody wakes up from a dream below the ground floor, the next dream goes back to the ground floor as before, but until it starts any one player can pay Mall Tokens to start it on the level just lost: 100 a level (level B3 costs 300), one payment for the whole server. Everyone is told about the offer and about who held it; the line under the clock in the lot says SHOP: HOLD LEVEL B3 and the shop has the row at the top. Not offered after a dream somebody woke from, after the last floor, or while a level is pinned. Seen in Studio as a mock-up of the row and the line only (the offer state was set by hand); the purchase ran in the simulated playthrough. Switch and price: `Config.ELEVATOR` |
| Security cameras | **Added 27 Dec, seen in Studio.** From level B1 down (none on the ground floor), corridor ceilings carry cameras that sweep a red light across the floor: 2 on level B1 and one more each level, 6 on level B5. A shopper who stays in the light for 1 second is reported: the Night Manager walks to that spot, the shopper is told, and that camera goes dark for 12 seconds. Crossing the light quickly is safe, stepping out restarts the count, and a shopper hidden in a photo booth is not seen. A PA line names the cameras a few seconds into any dream that has them. The sweep is worked out from the server clock on both sides, so the light on screen is where the server is looking; the red pool is a little larger than the area that counts. Cameras draw from their own random generator, so malls are laid out the same with or without them. Seen in Studio on level B1: the red pool sweeping, not reported beside the light for 2.5 s, reported after 0.9 s inside it, the camera going dark, the message. Not seen: the Night Manager arriving because of a camera (the test player was hidden again straight away). Switch and numbers: `Config.CAMERAS` |
| The photo puzzle | **Added 27 Dec, seen in Studio.** An eighth stamp puzzle, drawn like the other seven. Three lit photo booths (a glowing PHOTOS sign on top) stand in corridor corners, and the team has to sit in each one. A lit booth hides a shopper like any booth, takes one picture, its sign goes dark, and the flash sends the Night Manager to it, so whoever is inside waits him out. The third picture stamps the card. The loyalty card counts the pictures, the new-player guide points at the next lit booth, and the Studio test tool "next puzzle set" has a set with it. It is kept out of `Config.Objectives` so it can be switched off alone (`Config.PHOTOS.enabled`); its booths use a random generator of their own, so the rest of the mall is laid out the same either way. Seen in Studio: the booths and signs, one picture taken with a real key press (count, dark sign, message, card line). The stamp itself and the Night Manager walking over ran in the simulated playthrough only |
| Shop tabs | **Added 27 Dec, seen in Studio.** The shop had grown to eighteen sections in one scroll, with the Robux items in the middle. It now has four tabs: EARN (staff training, payday, shift tasks, Rewards Club, collections, scratch card odds), STORE (Welcome Pack, Wake-Up Tokens, jump scares, Mall Tokens, passes), SHIFT (the night shift, jobs) and LOOKS (this week, beams, titles, trails). The elevator offer shows in every tab. The shop reopens on the tab it was left on; the membership offer on a receipt opens it on STORE. The training line under the clock hides while the shop is open, because they share that strip of screen |
| The form (Lost & Found lets you out) | **Added 27 Dec, seen in Studio.** A shopper helped to Lost & Found is let out by themselves after 40 seconds, once per dream, back in the atrium with the usual moment of safety. The Lost & Found panel counts the wait down. A teammate at the desk or a Wake-Up Token is still the quick way out and does not use the form up; after the form has been used they are the only way. While any form is being processed the dream does not end for want of shoppers. Why: a new game mostly has one to three players a server, and until now a player on their own had one life and then 15 seconds to spend a Wake-Up Token before the dream ended. Seen in Studio with one player: caught, the countdown, let out after 40 s, the dream still running and the end-of-dream grace never starting. Being caught a second time and the dream then ending ran in the simulated playthrough. Switch and numbers: `Config.PAPERWORK` |
| What's new notice | **Added 27 Dec, seen in Studio.** A short panel shown out in the lot to players who have been in the mall before, until they press GOT IT. It lists the latest additions (now: cameras, the photo puzzle, the form, scratch cards, payday, the Night Shift, holding the elevator). Brand-new players are not shown it. **To announce a later update:** edit `Config.NEWS.lines` (each under 58 characters) and raise `Config.NEWS.id` by one; everyone who has not seen that number gets it once. It hides behind the shop and a receipt. Switch: `Config.NEWS.enabled` |
| On-camera warning | **Added 27 Dec, seen in Studio.** A shopper standing in a camera's light now gets a warning before being reported: a red ON CAMERA bar pinned above the messages that fills as the camera makes up its mind, with a fast tick. It is worked out on the player's own screen from the same sum the server reports on (`Config.cameraSees`). The Electrician job now also doubles the time a camera needs (`Config.JOB.cameraSlow`), and their bar fills at half speed. A photo taken in the photo puzzle plays a shutter click for everyone. Seen in Studio: the bar part-filled while standing in the red pool, gone when out of it or hidden, and no report after nine seconds of stepping in and out. The tick and the shutter have not been listened to |
| Employee of the Night | **Added 27 Dec.** When a dream that two or more shoppers came into ends, whoever did the most jobs themselves is named to the whole server and paid 25 Mall Tokens. A job is a step somebody personally did: a fuse found, the breaker thrown, a phone answered, a clock punched, a parcel returned, a cabinet beaten, a photo taken, the checkout, the security desk, the lost property handed in; a rescue counts double per shopper claimed. The winner needs at least 2 jobs; a tie names everyone on the top score. The fifth award earns the title Employee of the Year, and the shop's title row counts the awards. Needs two players, so it has run only in the simulated playthrough. Switch and numbers: `Config.AWARD` |
| Sitting out | **Added 29 Dec, seen in Studio.** Out in the lot, the SHIFT tab of the shop has "Sit this one out". A player who presses it stays in the lot when the doors open, with SITTING OUT under the clock, and can shop, change jobs or wait for a friend; they can still walk in through the doors while the dream is young, as a late arrival can. JOIN IN puts them back. If everyone on the server is sitting out, no dream starts: the board over the doors reads EVERYONE IS SITTING OUT for a moment and the countdown begins again. It is not saved, and it does not stop the Night Shift: a player picked as Assistant Night Manager goes on shift. Switch off with `Config.SITOUT.enabled` |
| Private server host | **Added 29 Dec; the shop row seen in Studio, a real private server not tried.** The owner of a private server is its host. Their shop has a row on the SHIFT tab, "Tonight's special", and CHANGE steps through regular hours, each special (Back Rooms included) and back to the usual draw. The choice applies to everyone from the next dream, is announced over the PA, lasts while the host is on the server and is not saved. Guests cannot change it; public servers have no host; a reserved server has no owner and so no host. **To use it:** switch private servers on for the experience in Creator Hub and set their price there, then set `Config.HOST.advertise = true` so everyone else sees a line about it in the shop. In a Studio playtest the player counts as host so the row can be tried (`Config.HOST.studio`) |
| Back Rooms special | **Added 29 Dec, seen in Studio.** Chloe's idea (she posted a back-rooms screenshot on 28 Dec). A sixth entry in tonight's specials: when it comes up, the whole level becomes the mall's staff corridors. Every wall is the same yellow wallpaper, every floor the same carpet, every ceiling light is on and the same warm colour, and the neon round the doors and atrium turns the same. Store signs, stock and puzzles are untouched, so the signs are all there is to steer by. It pays 25% more Mall Tokens (`Config.BACKROOMS.pay`). Ten walls carry a line in marker pen, on both sides (`Config.BACKROOMS.scrawls`; EVERMALL's own lines, add or change them freely). Its own hazard: 35 to 60 seconds in, and every 50 to 90 seconds after, every ceiling light but the atrium's cuts out for 8 seconds with a line over the PA, so a level that needs no flashlight suddenly does (`Config.BACKROOMS.outage`; seen in Studio 29 Dec). It comes up as often as the other specials on any level; `Config.FORCE_MODIFIER = "backrooms"` runs it every dream for an event, and `Config.BACKROOMS.enabled = false` takes it out of the draw. It is EVERMALL's own look built from the mall's existing parts, not a copy of any other game's rooms. Seen on the ground floor and on level B3, where it still reads as yellow under the dimmer lights |
| Daily deal | **Added 28 Dec, seen in Studio.** Each UTC day every shopper is offered one thing at 40% off, once: a beam, trail or title that is always in the shop and that they do not own yet (someone who owns them all is offered a Wake-Up Token at 90 instead of 150). It heads the STORE tab with the time it has left, the same thing is marked down on the LOOKS tab, and the SHOP button carries a small DEAL tag out in the lot until it is bought. The server only sells the deal it was asked for if that is still the player's deal today, so nobody is charged a price they were not shown; a second thing the same day costs the ordinary price. It is a Mall Tokens sink, not a Robux item: it gives tokens somewhere to go each day and a reason to top up. Sales go to analytics as `deal_<id>`. Tune with `Config.DEAL.off`, or switch off with `Config.DEAL.enabled`. Not bought on the live account: the test player's tokens were left alone |
| One-tap feedback | **Added 27 Dec, seen in Studio.** Every receipt has four buttons under it: FUN, TOO HARD, TOO EASY, CONFUSING. One tap, nothing to type, one answer per player per dream. Each answer is added to a count kept in a data store of its own (`Evermall_Feedback_v1`, shared by every server) and sent to Roblox analytics as a custom event `Feedback_fun`, `Feedback_hard`, `Feedback_easy` or `Feedback_lost`, valued with the level the server is on. The owner of the game is shown the running count as a message nine seconds after joining. Built for the playtest with Chloe and her friends; it can stay on after launch as a read on difficulty, or be switched off with `Config.FEEDBACK.enabled`. Seen in Studio: the fullest possible receipt (nine lines, club points, friends line, scratch card, feedback buttons) still fits the 844x390 phone preview. No answer has been given on the live count: it starts at zero |
| Calling out | **Added 27 Dec.** Q, or a CALL thumb button on touch screens (shown when someone else is in the dream), puts an OVER HERE marker with the caller's name over their head for 6 s, drawn through walls, and tells teammates who called. A Night Manager within 50 studs comes to look, so it has a price. 8 s between calls. Settings in `Config.CALL`. The phone layout moved the battery and stamina bars left on narrow screens to make room. In Studio the marker exists and its text fits, and the Night Manager was seen walking in after a call; the marker itself has **not been seen drawn** (Studio's capture tool did not show it, nor a test marker), and the CALL button needs a second player to appear, so both still want a look with real eyes |
| Receipt | **Added 27 Dec, seen in Studio.** When a dream ends for a player (waking up, or closing time) a till receipt lists what it paid them line by line: stamps, loose change, memos, map pieces, lost property, the wake-up reward. Players who do not own Lifetime Member also see what a member would have been paid for the same dream (worked out reward by reward, not estimated) and a SEE MEMBERSHIP button that opens the shop. It puts itself away after 16 s or when the next dream starts. Checked at phone size in Studio's 844 x 390 preview: it fits with every line printed. Settings in `Config.RECEIPT` |
| Passes and products | **Created 26 Dec**, on sale at the prices below, IDs in `Config.luau`. Managed pricing is off on all seven |
| Badges | All nine created (five on 26 Dec, four after the quota reset at midnight GMT); IDs in `Config.luau` |
| Store page | Description saved. Genre set to Survival > Escape on 26 Dec (Roblox shows it locked until 25 Jan 2027). Studio access to API services is on. **Icon and three thumbnails uploaded 26 Dec** (made from Studio captures, copies in `store/`; one thumbnail was still in Roblox's review queue that night). The separate Home Page thumbnail slot is empty. No content rating yet |
| Purchases and saves in the real engine | **Partly tested 26 Dec on a live private server:** the shop offers the Robux items, BUY opens Roblox's purchase prompt for the right item and price, and tokens and wake-ups survive leaving and rejoining. A purchase carried through to the end is still untested (free in Studio, real Robux on a live server) |

So it is not launch ready yet. Gates 1 and 3 are passed. Still open before
going public: republish the build with the IDs, test a purchase and a save in
Studio, content rating, genre, icon and thumbnails, sound, and the group
transfer for the 50/50 split.

## Gates

1. **It runs.** Install Roblox Studio, sign in, open `build/Evermall.rbxl`, press
   Play. Finish one round solo. Then Test > Start (2 players) and have one
   player get caught and claimed from Lost & Found. Read the Output window for
   red errors.
2. **Fix what that finds.** Expect some: layout of the HUD on a real screen,
   Night Manager speed, lighting levels and the built-in sound names are the
   likeliest.
3. **Publish privately.** File > Publish to Roblox, keep it Private. Game
   Settings > Security > Enable Studio Access to API Services. Play, quit, play
   again: tokens and unlocks should still be there.
4. **Money plumbing.** Create the passes, products and badges below, paste the
   IDs into `src/ReplicatedStorage/Shared/Config.luau`, run
   `python3 tools/build_place.py`, publish again. Buy each one in Studio (test
   purchases cost nothing) and check it is granted.
5. **Sound.** Confirm the placeholder effects play. Add an ambience loop to
   `Config.Sounds` from audio you have rights to. A horror game without a
   soundscape will not hold players.
6. **Store page.** Icon, thumbnails, description, and the content rating
   (below).
7. **Phone.** The HUD has a phone layout (`HudLayout.luau`), and the Studio
   test panel's "Preview: phone layout" button shows it at phone sizes without
   a device. Still to do on a real phone, or at least Studio's device
   emulator: play a round by touch, check the frame rate, and check nothing
   sits under the notch.
8. **Soft launch.** Set it Public, invite the Discord, watch the analytics
   below for a few days before spending effort on promotion.

Going Public is the one step that cannot be taken back quietly. Do it yourself
or say so explicitly.

## Store page copy

**Name:** EVERMALL
(Check the name is free on Roblox before making art for it. Fallback:
EVERMALL: Closing Time.)

**Description:**

> You fell asleep in the parking lot. Now you're inside the mall everyone
> dreams about, and it closed years ago.
>
> 🛒 1-6 players. Collect three stamps on your loyalty card and reach the EXIT
> before closing time.
> 🔦 The Night Manager is still on shift. It sees your flashlight. Run, or
> hide in the photo booths.
> 🧩 Seven puzzles, three per dream: riddle shopping lists, door codes on sale
> tags, ringing pay phones, blown fuses, staff time clocks, parcels to return,
> and an arcade with a claw machine that still works.
> 🏬 The mall rearranges itself. The roof leaks. The mannequins move when the
> lights flicker.
> ⬇ Every escape takes the next dream one level deeper: darker, faster, with
> restrooms, a hospital ward and a school hallway that should not be there.
> 🗺 Collect staff memos and torn pieces of the dream map.
> 🤝 Caught? Your team can claim you from Lost & Found.
>
> No two dreams have the same floor plan.
>
> ⚠ Flashing lights and scary moments. No blood or violence.

**Genre:** horror (survival horror if the list offers it).
**Players per server:** 6. **Private servers:** on, 50 to 100 R$ a month.

**Icon** (square, at least 512 x 512): a single flickering EXIT sign reflected
in a polished mall floor, one tall thin silhouette under it. Dark, one accent
colour (the pink of the mall sign). No text beyond the name; it has to read at
150 px.

**Thumbnails** (16:9, ideally 1920 x 1080, under 3 MB each):
1. The supermarket aisle, over-lit, a figure at the far end.
2. Three players' flashlights in a dark corridor, shutters half down.
3. The atrium directory with the four coloured squares, mannequins nearby.

## Things to create in Creator Hub

You receive 70% of the Robux spent on passes and developer products.

### Game passes

| Config key | Name | Description | Price | ID |
| --- | --- | --- | --- | --- |
| `VIP` | Lifetime Member | Double Mall Tokens forever, a gold title over your head, and the Rose, Gold and Gilded cosmetics. | 299 R$ | 2133548171 |
| `LightSleeper` | Light Sleeper | The first time the Night Manager catches you in each dream, you wake straight back up in the atrium. | 199 R$ | 2133916859 |

### Developer products

| Config key | Name | Description | Price | ID |
| --- | --- | --- | --- | --- |
| `Revive1` | 1 Wake-Up Token | Get back up after the Night Manager catches you. | 25 R$ | 3753135854 |
| `Revive5` | 5 Wake-Up Tokens | Five wake-ups for the price of four. | 99 R$ | 3753136180 |
| `Tokens250` | 250 Mall Tokens | Spend on flashlight beams, titles, trails and the vending machines in the mall. | 49 R$ | 3753136513 |
| `Tokens1000` | 1,000 Mall Tokens | Best for a trail and a beam. | 149 R$ | 3753136798 |
| `Tokens3000` | 3,000 Mall Tokens | Everything in the shop, with change. | 399 R$ | 3753137100 |

Prices are starting points, not research. Change them after a week of data.

### Badges

Roblox allows five free badges per experience per GMT calendar day; more than
that cost 100 Robux each. The quota resets at midnight GMT (7 PM Eastern in
winter): the sixth badge was free minutes after the reset.

| Config key | Name | Description | ID |
| --- | --- | --- | --- |
| `FirstDream` | Doors Open | Walked into the mall for the first time. | 2968284675216640 |
| `FullCard` | Full Card | Was inside when the third stamp was collected. | 1128313141418883 |
| `FirstEscape` | Woke Up | Reached the exit. | 1344018645959089 |
| `Sleepwalker` | Sleepwalker | Reached the exit ten times. | 1853322518055405 |
| `Rescuer` | Claimed | Collected a teammate from Lost & Found. | 992424473116811 |
| `CustomerService` | Customer Service | Was helped by the Night Manager. | 3872735587002055 |
| `Basement` | Basement Level | Reached the exit on level B2 or deeper. | 3459397922979224 |
| `Archivist` | Read And Understood | Found every staff memo. | 1555623751119121 |
| `Cartographer` | Cartographer | Found every piece of the dream map. | 3994500618648241 |

### Other settings

- `Config.GROUP_ID`: your Roblox group, if you make one for the game.
- `Config.FORCE_DEPTH`: set 1 to 4 to pin every dream to a basement level for
  an event ("Basement weekend"); leave at -1 for normal play.
- `Config.Codes`: `WELCOME` and `MALLWORLD` exist. Put `WELCOME` in the
  description; save `MALLWORLD` for a Discord or TikTok post.

## Content rating (drafted 26 Dec 2026, check against the live form)

Roblox calls this Content ratings now. A game with no rating cannot be played
by anyone once it is public, so this comes before the soft launch.

Where: Creator Hub > EVERMALL > Publish settings > Content ratings > Get a
rating. Name, description and genre are already filled in, which the form
needs. Allow 15 minutes to an hour. If the account is not age-verified as 18+
the result can take a few days to appear.

How it goes for a new game:

1. App type: Game.
2. The age-restricted content question. EVERMALL has none of what Restricted
   covers (strong violence, realistic blood, alcohol, romance, strong
   language), so the honest answer is no. Roblox's page says that answer alone
   makes the game available to players aged 16 and over.
3. To reach younger players the game also has to meet Roblox's Kids and Select
   publishing requirements; Roblox's reviewers then look at it and assign the
   regional (IARC) ratings for you to accept. Minimal and Mild games can be in
   Kids (5 to 8) and Select (9 to 15); Moderate games in Select and 16+. Plan
   on launching to 16+ first and the younger audience following review.

Draft answers for the full questionnaire, for what is actually in the game:

| Topic | Answer | Why |
| --- | --- | --- |
| Violence, blood | None | Nobody is hit or hurt. Being caught is a fade to a text screen |
| Fear: scary elements | Yes, very often | Darkness, a pursuer, lights that stutter, strange signs |
| Fear: horrifying elements | Yes, often | Roblox's page counts jump scares and sustained tension as horrifying, not merely scary. The Night Manager's chase is sustained tension, and the jump-scare button is a jump scare by name. No wounds, gore or disfigurement anywhere |
| Crude humour | None, or mild at most | Deep levels have restroom stalls; nothing happens in them |
| Gambling | None | The arcade is a timing game played with free in-game tokens; it pays nothing of value |
| Paid random items | None | Every shop row says exactly what you get |
| Alcohol, romance, strong language | None | |
| Social features | Yes | Any game where players can chat counts. EVERMALL adds nothing beyond Roblox's own chat, blocking and reporting |
| Social hangout, free-form creation, media sharing | No | It is a round-based escape game |
| Flashing lights | Yes | The lights stutter when the mall shifts. The jump-scare face swells once and fades; it does not strobe |

Expect Mild or Moderate. Which one decides whether the youngest group (Kids,
5 to 8) can ever play, so two honest levers exist if Moderate is not wanted:
`Config.SCARE.enabled = false` removes the jump-scare button, and the
Night Manager's chase can be made shorter. Do not understate the fear to get a
lower label: Roblox reviews the answers and can pull the rating.

## Who can play, and what it takes (checked 26 Dec 2026)

Roblox now releases new games in two stages. This decides the launch plan.

**Stage 1: players aged 16 and over.** Free. Needs:

- an account in good standing and at least 2 days old;
- an age check on the owner's account (face estimate or government ID);
- the age-restricted content question answered (above).

If EVERMALL is owned by the group by then, it is the group's owner (Jeremy)
who has to meet these.

**Stage 2: under-16s (Roblox Select, 9 to 15, and Roblox Kids, 5 to 8).** Needs
all of the above plus:

- government ID verification for an adult owner, and 2-step verification;
- the full questionnaire, landing on Minimal or Mild for Kids, or up to
  Moderate for Select;
- either a Roblox Plus or Premium subscription held for 2 months in a row, or
  a one-time refundable fee per game (announced as 1,000 Robux; refunded 90
  days after the game becomes eligible);
- passing Roblox's evaluation while the game is live for 16+: 100 unique plays
  by "highly engaged" age-checked players inside a 60-day window, plus a
  safety review. Progress shows under Publish settings > Manage audience.
  There is a 50,000 Robux expedited route that skips the wait.

What this means for EVERMALL: the soft launch reaches age-checked players of
16 and over only. Most of Roblox's horror audience is younger, so the first
100 engaged players have to come from somewhere deliberate: the Discord,
friends, and anyone Chloe can bring. Start the ID check, 2-step verification
and (if going the subscription route) the two-month clock early, because
they are the slow parts.

## The group and the 50/50 split

Do this before going public, in this order. Steps 1 to 3 are Jeremy's; none
of it can be done from the game's code.

1. **Verify the account's email** (Roblox.com > Settings > Account Info).
   Transfers need it. Turn on 2-step verification while there.
2. **Create the group**: Roblox.com > Communities > Create. Costs 100 Robux.
   Jeremy owns it.
3. **Chloe joins the group** (she has to request or be invited by her Roblox
   username, which she has not posted yet). Give her a role. She does not need
   publish or revenue-management rights to be paid; granting the
   revenue-management right would also require 2-step verification on her side.
4. **Transfer EVERMALL to the group**: Creator Hub > EVERMALL > Overview,
   scroll to Initiate ownership transfer, pick the group, type the game's name
   to confirm. It is free and it cannot be moved back to a personal account.
   Saved player data moves with it.
5. **Check the game after the transfer**: I could not confirm from Roblox's
   pages what happens to passes, products and badges, so open the shop in a
   Studio playtest and confirm BUY still opens the right prompts, and that a
   badge still awards. If any ID changed, it goes in `Config.luau`.
6. **Set the split**: Creator Hub > the group > Finances > Payouts. Add a
   recurring split for EVERMALL of 50% to Chloe and 50% to Jeremy. The page
   can be locked on a brand-new group (Roblox cites the group's age or having
   no funds yet); if so, set it as soon as it unlocks and until then pay out
   by hand with a one-time payout.
7. **Put the group's ID in `Config.GROUP_ID`** and republish, so members get
   the daily bonus the game already supports.

Two things to know about the money:

- A bug report from autumn 2026 says each member's cut of a sale is rounded
  down to a whole Robux (it may have been fixed since). If so, on the
  cheapest item (25 Robux, about 17 after Roblox's share) a 50% split pays 8
  to each and leaves 1 in the group's balance. It adds up correctly over time
  only if the leftover is paid out now and then.
- A split pays members only while they are in the group. If someone leaves,
  their share goes to the group's balance instead.

## What to watch after launch

Creator Hub > Analytics, all logged by the game with no extra setup:

| Look at | Healthy sign | If not |
| --- | --- | --- |
| Onboarding funnel: Joined > Entered first dream > First stamp > First escape | Most players who enter get a first stamp | Big drop before the first stamp: the puzzles are unclear. Add tips, shorten the intermission (`Config.INTERMISSION`) |
| Custom events `DreamEnded_Escaped / _Lost / _Active`, valued by stamps | A real share of dreams end in an escape | Almost none: slow the Night Manager (`Config.MANAGER.chaseSpeed`) or lengthen the dream (`Config.ROUND_LENGTH`) |
| Custom event `Caught` | Rises with player count | Flat and tiny: it is too easy, speed it up |
| Economy, MallTokens: sources vs sinks | Players earn and spend | Balances pile up unspent: add things to buy. Nobody can afford anything: raise `Config.REWARD` |
| Monetization: which product sells | Wake-Up Tokens lead | Nothing sells: the revive prompt is the first place to look, it appears exactly when a player wants one |

## Sources for the figures above

- 70% share on passes and developer products: https://create.roblox.com/docs/get-started/monetization
- Icon size: https://create.roblox.com/docs/production/publishing/experience-icons
- Thumbnail size and limit: https://create.roblox.com/docs/production/promotion/thumbnails
- Maturity labels: https://create.roblox.com/docs/production/promotion/content-maturity
- Content ratings, the questionnaire and the 16+ start: https://create.roblox.com/docs/production/promotion/content-ratings
- Kids and Select publishing requirements and the evaluation: https://create.roblox.com/docs/production/publishing/kids-and-select
- The 1,000 Robux fee: https://devforum.roblox.com/t/alternate-publishing-requirements-for-roblox-kids-and-select/4630944
- Groups, the 100 Robux fee and payouts: https://create.roblox.com/docs/projects/groups
- Ownership transfer: https://create.roblox.com/docs/projects/experience-ownership-transfer
- Split rounding: https://devforum.roblox.com/t/recurring-group-payouts-can-pay-0-robux-per-sale-when-automatic-payout-is-less-than-100/4909344
