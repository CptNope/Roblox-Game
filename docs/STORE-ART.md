# EVERMALL store art briefs

Prompts for the images Roblox asks for, written for a local image model
(ComfyUI). Sizes are what Roblox wants uploaded; generate larger and scale down.

**One rule first.** The game is built from plain blocks. Art that promises a
photoreal mall will disappoint the first player who joins, and Roblox rejects
thumbnails that misrepresent gameplay. So: stylise. Chunky, low-poly, toy-like
shapes with moody lighting sells what is actually there. Once the game runs in
Studio, real screenshots (Studio's free camera) beat generated thumbnails.

No Roblox logo, no real brands or store names, no real people.

## Shared style block

Put this at the start of every prompt so the set matches:

> low-poly 3D render, chunky blocky toy-like geometry, abandoned shopping mall at
> night, liminal space, single cold fluorescent light, deep shadows, dark navy
> and charcoal palette with one hot pink neon accent, soft volumetric haze,
> clean shapes, no text

Negative, every time:

> photorealistic, people's faces, logos, brand names, watermark, text, letters,
> blood, gore, weapons, busy clutter, blurry, low contrast

## Game icon (square, upload at 512 x 512 or larger)

It is shown as small as 150 px, so one subject, centred, high contrast.

> [style block], a glowing green EXIT sign shape hanging in darkness, reflected
> in a polished tile floor, a tall thin faceless figure in a dark suit standing
> directly beneath it, strong pink rim light from one side, centred composition,
> square format

Add the name EVERMALL yourself afterwards in an image editor (models spell
badly): bold condensed sans, pink, bottom third.

## Thumbnails (16:9, upload at 1920 x 1080, under 3 MB each)

1. **The supermarket.**
   > [style block], wide shot down a supermarket aisle that is far too brightly
   > lit, shelves of plain colourful boxes, a tall thin figure in a dark suit
   > standing very still at the far end, everything beyond the aisle pitch black
2. **The corridor.**
   > [style block], three small blocky characters seen from behind holding
   > flashlights, beams cutting through haze down a dark mall corridor, a
   > security shutter half lowered ahead, storefronts outlined in thin neon
3. **The atrium.**
   > [style block], mall atrium from above, a directory board showing four
   > coloured squares, pale mannequins standing a little too close to it,
   > one overhead light flickering

## Pass icons (square, 512 x 512)

Simple emblem on a dark rounded square. Same pink accent.

- **Lifetime Member:** > flat emblem icon, a gold membership card with a star punched out of it, dark navy rounded square background, soft pink glow
- **Light Sleeper:** > flat emblem icon, an alarm clock with one eye open on its face, dark navy rounded square background, soft pink glow

## Product icons (square, 512 x 512)

- **Wake-Up Token (x1, x5):** > flat emblem icon, a single brass coin stamped with a ringing bell, dark navy rounded square background (for x5: a small stack of five)
- **Mall Tokens (250 / 1,000 / 3,000):** > flat emblem icon, pink plastic arcade tokens, dark navy rounded square background (a few, a handful, an overflowing paper cup)

## Badge icons (square, 512 x 512; Roblox shows them in a circle, keep the subject inside it)

| Badge | Prompt subject |
| --- | --- |
| Doors Open | sliding glass doors opening onto darkness |
| Full Card | a loyalty card with three ink stamps |
| Woke Up | a car windscreen at dawn, seen from the driver's seat |
| Sleepwalker | a pair of slippers walking on their own, ten small tally marks |
| Claimed | a paper luggage tag on a string |
| Customer Service | a name badge that says nothing, on a dark lapel |

Prefix each with `flat emblem icon,` and suffix with
`dark navy circular background, soft pink glow, no text`.
