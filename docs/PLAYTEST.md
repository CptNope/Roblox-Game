# EVERMALL: first playtest in Roblox Studio

The game has passed its automated checks but has never run in the real engine.
This is the list for the first time it does. About 20 minutes.

## Before you start

1. A Roblox account (roblox.com, free). Verify the email.
2. Roblox Studio installed: run `RobloxStudioInstaller.exe` from Downloads and
   sign in.

## Open and run

1. In Studio: File > Open from File > `Downloads\Evermall.rbxl`.
2. Press **Play** (F5). You should appear in a parking lot at night in front
   of a mall, with a wallet top right and a **STUDIO TEST TOOLS** panel on the
   left. That panel only exists in Studio; players never see it.
3. Open View > **Output**. Yellow warnings about data stores, badges or
   analytics are expected in an unpublished file (nothing is saved yet). Red
   errors are not expected.

## Things to try, in order

Use the test panel to skip the waiting.

| # | Do this | It should |
| --- | --- | --- |
| 1 | Press "Open the doors now" | Fade, then you are in the mall atrium with a loyalty card on the right listing three puzzles |
| 2 | Press F, then hold Shift while walking | Flashlight on and off, battery meter moves. Shift runs, the stamina bar drains, and you slow down when it is empty |
| 3 | Walk to the on-screen guide marker | Reach the place it names (register, security door, breaker...) |
| 4 | Press E on anything with a prompt (some need holding) | Prompts appear when you are close, and do what they say |
| 5 | Press "Call the Night Manager", then stand still | It walks to you, the screen reddens, it catches you, and the Lost & Found panel opens |
| 6 | Press "USE WAKE-UP TOKEN" on that panel | You are back in the mall, one Wake-Up Token fewer |
| 7 | Press "Stamp the next puzzle" three times | A message says the EXIT is open and the guide points to it; walk into the exit light to escape |
| 8 | Back in the lot, press B | The shop opens; "+500 Mall Tokens" then buy and equip a flashlight colour |
| 9 | "Next dream: one level down", then "Open the doors now" | The next dream says LEVEL B1 and the lights are greener and dimmer |
| 10 | "Next dream: next puzzle set", play a dream, and repeat twice more | All seven puzzles get seen: groceries, security, fuses; then phones, time clocks, returns; then the arcade |
| 11 | In the arcade dream, take tokens from the dispenser and play all three cabinets | Cabinet 1: stop a moving marker in the green zone. Cabinet 2: drop the claw over the prize. Cabinet 3: press when the lamp turns green |
| 12 | Press "Start a flash flood" | Rain in the atrium, blue puddles in the corridors, and walking through one is slower |
| 13 | Buy a Dream Soda from its vending machine | For 15 seconds puzzle pieces glow through walls and the view goes blurry and swims |
| 14 | Press "Next dream: one level down" twice, then open the doors | On B2: a store called RESTROOMS with a row of doorless stalls, one corridor that is a hospital ward and one that is a school hallway |
| 15 | Pick up the pale blue sheet in a store, then press M | A nine-tile dream map opens with one tile filled in |
| 16 | Walk over a gold coin on a corridor floor | +5 Mall Tokens |

Also buy from a vending machine and pick up a staff memo (a pale sheet of
paper on a corridor floor) when you pass them.

## What to look at, because no test can

- **Can you see?** Too dark, too bright, anything glaring. The place file
  asks for Roblox's best lighting mode and the ceiling lights cast shadows,
  so light should stop at walls. If the frame rate is poor, set
  `Config.LIGHT_SHADOWS = false` in ReplicatedStorage > Shared > Config.
- **The HUD.** Anything overlapping, cut off or too small.
- **The Night Manager.** Does it look right moving, and is it scary or silly.
- **Speed and size.** Does the mall feel too big or too small on foot.
- **The rain.** It uses Roblox's default particle, so it may look like
  falling sparkles rather than rain.
- **Sound.** The game uses a handful of sounds built into Roblox, and has no
  background ambience yet. Proper sounds are picked from Studio's Toolbox
  (Audio, by Roblox), which needs Studio open and signed in.
- **Anything you walk through, or cannot walk through, that looks wrong.**

## Two players

Test tab > Clients and Servers > 2 players > Start. Check that one player can
claim the other from Lost & Found, and that with four players a second Night
Manager appears.

## When something breaks

A red line in Output is what matters: copy it and the few lines under it. If
a script error happens mid-dream, the game shows it on screen in Studio, ends
that dream and carries on, so one bug does not stop the test.

Or leave Studio open with the game running and say so: Claude can look at
Studio directly and read the Output window.
