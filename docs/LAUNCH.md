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
| Sound | **First pass 26 Dec, not yet listened to by a person.** Tube hum as ambience ("Light Bulb Buzz 2 (SFX)", Pro Sound Effects), slowed bossa nova from the atrium sign that fades with distance ("Prima Bossa Nova", APM Music), and a stinger when caught ("Beautiful Horror - Stinger 1", APM Music): all free Creator Store audio from the libraries Roblox licenses for experiences, all confirmed to load in Studio. Stamp, mall-shift and heartbeat still use built-in effects. Levels are in `Config.SOUND` |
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
6. **Store page.** Icon, thumbnails, description, and the Maturity & Compliance
   questionnaire (below).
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

## Maturity & Compliance questionnaire

Answer for what is actually in the game:

- Fear: yes, repeated scary moments (a pursuer, darkness, flickering lights,
  a caught screen). Not gory or graphic.
- Violence, blood, gambling, alcohol, romance: none. The arcade's claw machine
  is a skill game played with free in-game tokens and gives no prize of value,
  so it is not gambling and not a paid random item.
- Crude humour: at most mild. Deeper levels have restrooms (stalls, toilets, a
  spill on the floor); nothing is shown happening in them.
- Paid random items: none. Everything in the shop says exactly what you get.
- Flashing lights: yes (the lights stutter when the mall shifts).

That should land on a Mild or Moderate label. Do not understate the fear to get
a lower one; Roblox reviews answers and can pull the label.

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
