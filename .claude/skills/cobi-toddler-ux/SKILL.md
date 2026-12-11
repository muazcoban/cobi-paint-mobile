---
name: cobi-toddler-ux
description: Use for ANY user-facing change in Cobi Paint (screens, buttons, palette, gestures, sounds, animations, dialogs, coloring pages, store screenshots). The primary user is a 3-year-old who cannot read; every change must pass the toddler checklist, Apple's Human Interface Guidelines and App Review rules for the Kids Category before it is done. Triggers: "ekran", "buton", "tasarım", "UI", "UX", "arayüz", "palet", "jest", "boyama sayfası", "kids", "toddler", "3 yaş", "HIG".
---

# Cobi Paint toddler UX

The first question for every change: **can a 3-year-old use it?** The second: does it follow
Apple's Human Interface Guidelines (read the current pages; HIG changes every WWDC) and App Review
1.3 / 5.1.4 for the Kids Category? Report each check as COMPLIANT, JUSTIFIED DEVIATION or GAP
(with file:line and a fix). A GAP blocks "done".

## Toddler checklist (Ç1-Ç10)

| # | Rule | Measure |
|---|---|---|
| Ç1 | No reading needed | Every control is an icon plus sound; the flow works with all text hidden |
| Ç2 | Huge targets | Phone: primary controls 80-84 pt, palette dots 68-72 pt; tablet 112-120 pt. On a 375 pt phone the dots shrink to about 61 pt, but each dot takes taps across its whole grid pitch (about 73 pt). A hit area is never under 64 pt in Minik mode (HIG minimum 44 pt applies everywhere) |
| Ç3 | No pinch, two-finger or double-tap requirement | Zoom only in Büyük mode |
| Ç4 | Forgiving taps | A finger that slides still taps if it lifts within 12 lp of the control (`ForgivingTap`), unless the slide scrolled the list around it by more than 12 lp: a swipe on a card scrolls, it never opens the card; the palette picks the dot under the lifted finger |
| Ç5 | Palms and extra fingers do nothing | The first finger owns the canvas (`CanvasGestureMachine`) |
| Ç6 | Nothing is lost | Autosave 400 ms after a change, on leaving and on going to the background; no Save button |
| Ç7 | Undo always visible; no clear-all button | If a clear-all is ever added, it goes behind the parental gate |
| Ç8 | Instant feedback | Fill on finger down, reveal 220 ms, sound and light haptic |
| Ç9 | No way out of the app for the child | Sharing, saving to the gallery, printing, settings, deleting, links and purchases only behind `showParentalGate`; Android immersive; home ignores system back |
| Ç10 | No error text for the child | Sad face and the home button; text only in grown-up areas |

## HIG and App Review points that keep coming up

- Contrast: text at least 4.5:1 (3:1 for 18 pt+ or bold), icons too. Never tint an icon with the
  selected paint colour; use `KidButton(badgeColor:)`. Light palette dots keep a dark rim.
- Reduce Motion: use `reduceMotion(context)` from `lib/widgets/motion.dart` (iOS reports it only
  through `PlatformDispatcher.accessibilityFeatures.reduceMotion`). Skip confetti, reveals, shakes.
- Sound: effects use the ambient audio session (they follow the Silent switch and mix with music).
- Text: scaling is clamped at 200% app-wide (`lib/main.dart`); layouts must survive it. A short
  label that must stay whole (a card's name, a screen's title) uses `OneLineLabel`: one line, no
  ellipsis, no break inside a word; it shrinks only when it no longer fits, so the parent's text
  setting never moves or resizes the child's cards. Running text wraps. Fixed-size keys may cap
  their own digits (the gate's keypad: 1.5x); a dialog that can outgrow a small phone scrolls.
  `test/large_text_test.dart` walks every screen at the cap and fails on overflow or cut-off text.
- System edges: a screen where the child draws or drags defers the iOS edge gestures with
  `SystemGestures.deferEdgeGestures(true)` in initState and `false` in dispose. The calls are
  counted, so a screen that replaces another keeps the deferral.
- Layout adapts to the space it gets, not to the device type: check 320, 375, 393 and 430 pt
  wide, landscape phone and iPad split view. `KidPalette` sizes cells from its constraints;
  drawing and hit-testing use the same grid.
- The canvas card is exactly the page's aspect ratio: every white spot the child sees takes paint.
- VoiceOver: every custom control has a label, the button trait and `onTap`; colours have names
  (`colorNames` in the ARB files).
- Kids Category: no ads, no analytics, no external links or purchases without the gate; the
  privacy policy is inside the app (Parents area).
- Money (council decision, 3 Nov 2026): one non-consumable "Full Version" unlock, nothing else.
  The only price on screen is on `FullVersionScreen` behind the gate, read from the store. The
  child's screens are identical before and after the purchase: no lock, badge, "more" tile,
  countdown or changed card order. The free subset is fixed in `tool/pages/catalog.json`
  (`free: true`); a page that was free stays free. All of it is off unless the app is built with
  `--dart-define=COBI_IAP=true`.
- iPad: pass `sharePositionOrigin` to every share, or the popover crashes.
- Ratings (owner decision, 8 Nov 2026, `lib/services/rating_prompt.dart`): only the system's
  sheet (`in_app_review`, App Review 5.6.1), asked from My Artworks right after a grown-up passed
  the gate and finished a share or a gallery save; `RatingPolicy`: at least 3 days after the first
  launch, at least 3 saved pictures, at least 14 days between asks. The Parents area keeps a
  permanent "Rate the app" row (a link out, so behind the gate). Never on a child's own tap, never
  a custom "do you like it?" dialog, never mentioned in release notes (5.6.3). The sheet does
  nothing in TestFlight and shows every time in a debug build.
- System undo (3 Nov 2026): only Büyük hands the picture's undo stack to the system
  (`UndoManagerClient` in the coloring screen, `UndoManager.setUndoState` on every document
  change), so the iPadOS three-finger gestures, a hardware keyboard's Cmd-Z and the Undo/Redo
  bubble work there. Minik never does: a palm with three fingers changes nothing (Ç5), and Minik
  has no keyboard bindings either. Büyük binds Cmd-Z / Shift-Cmd-Z on Apple platforms and
  Ctrl-Z / Ctrl-Shift-Z / Ctrl-Y elsewhere (`_keyboardUndo`). Shake-to-undo stays off for
  everyone (`applicationSupportsShakeToEdit = false` in AppDelegate): a child shakes the device.
- Colour again (council, 5 Nov 2026): a grown-up long-presses a picture in My Artworks, passes the
  gate and taps "Colour this page again": the page opens blank and not tied to the artwork; the
  first touch saves a new copy, an untouched copy is never saved, nothing is deleted. Never put a
  reset or clear control on a child's screen (Ç7). Category cards open the newest copy (updatedAt);
  the automatic level counts different pages. A child's own "new paper" path needs its own vote.
- Auto-complete (council, 5 Nov 2026, `lib/engine/document/auto_complete.dart`): only the marker on
  a coloring page; one colour over at least 85% of the region's measurable area (8 px clear of the
  lines); no other brush paint in the region, each brush counted as far as its paint reaches (spray, glitter,
  pastel grain and neon glow go well past half the size), and no second colour; no white gap of a fingertip
  (1% of the page) left. Same reveal, sound and haptic as a tap fill; one undo step with its stroke;
  an undone completion is not repeated while the page is open (redo lifts that hold). Parents switch, on by default.
- Apple Pencil pressure (council, 5 Nov 2026, `lib/engine/render/pressure_outline.dart`): only
  Büyük, only a stylus on iOS, only the marker, the pastel and the neon. The third value of every
  point is the force / 2 rounded to the tenth (0.5 = a finger, so an average touch is the finger
  width); width factor 0.35 at the lightest touch to 1.65, smoothed along the line. A stroke with
  pressure is one filled outline per layer, so the neon keeps its 14 draw calls. Minik, fingers and
  the other brushes store 0.5 and draw as before. No button, menu, slider or setting for it; a new
  brush only replaces a Büyük state as a concrete candidate with its own vote.
- Scene mode, "Manzara" (council, night of 5-6 Nov 2026, `plan/kurul-2026-11-05-manzara.json`): passed
  5/5 with conditions, not in 2.2.0. One card after Clothes, both modes, not behind the gate; a tray
  between canvas and palette; a tap places a piece on its fixed slot (drag also works, nearest free
  slot); a placed piece never moves, undo takes it back, the eraser never removes it; colouring as on
  a page. The word plays when a piece is placed, when it is finished and when sky, grass or river is
  first coloured: "Çiçek… flower!" in Turkish, "Flower!" in English. No written word, no quiz, no
  score, no microphone in any version. Recorded human voice only (20 clips); behind `COBI_SCENE`, the
  card shows only when the clips are bundled. The store says what happens, never "teaches English".
- Scene prototype (6 Nov 2026, branch `faz12/manzara-prototip`, `lib/screens/scene_screen.dart`):
  placement only, for the first observation round. `COBI_SCENE` empty = no card (every App Store
  build); `true` = card only with all 20 clips (`lib/data/scene_gate.dart`); `observation` = card
  without clips, never for the App Store. Slots and pieces come from `tool/scenes/scenes.json` via
  `tool/scenes/build_scenes.py` (pieces re-outlined at slot size with the pages' line width, white
  inside, transparent outside); never edit `lib/data/builtin_scenes.dart` or the scene PNGs by hand.
  When every slot is full, the scene is composed into one page (the child's arrangement) and today's
  coloring screen opens it from the app's `scenes` folder; a stale iOS container path is resolved by
  file name. No words are played in the prototype: a grown-up says them.
- Pen versus palm (5 Nov 2026, `CanvasGestureMachine`): a pen takes over from a palm or finger that
  landed first and drops what it started; while the pen draws every other touch is ignored; two
  fingers still pinch. Stroke points go in on the tenth-pixel grid the saved file keeps, because the
  scatter of the pastel, spray and glitter is seeded by the first point.
- Rejected on 5 Nov 2026: partly coloured pages (3/5), step-by-step drawing (0/5, veto for Minik;
  a Büyük-only proposal may come back), advertising for users without the Full Version (0/5, five
  vetoes: Kids rule 1.3, the "no ads" promise, the network-free design).
- Exports (3 Nov 2026): Android's share sheet has no Print or Save, so behind the gate My Artworks
  offers Save to gallery, Print and Print blank page through `ExportService`
  (`lib/services/export_service.dart`, channel `cobi.paint/export` in `MainActivity.kt`: MediaStore
  from Android 10 without any permission, `PrintHelper` for the system print dialog). iOS keeps the
  share sheet, which has both. The capabilities come from the platform, so iOS and the tests see the
  plain sheet; the privacy text (ARB and `docs/privacy_policy.html`) names both actions.
- Finished picture, "canlanma" (council P8, 8 Nov 2026, `plan/kurul-2026-11-08.json`, 5/5 with
  conditions): when every finger-sized area has paint, the child's own canvas card takes two small
  breaths (scale 1.00 → 1.03 → 1.00 twice, at most ±1.5°, 2.0 s, the pure `livelinessPose` in
  `lib/widgets/liveliness.dart`, no randomness), starting 220 ms after the last fill's reveal, together
  with today's confetti and `success.mp3`. Nothing else moves and nothing is drawn: no ready-made
  animation or character (3 Nov veto), no praise sound, no badge, counter or "next page". The first
  finger anywhere on the screen settles the card in 120 ms and does what it came for; the card is
  clipped to its slot (`ClipRect`) so it never covers a button. Only in `_onFilled`, once per open
  page; never on the way home (`_goHome` keeps its confetti), never on the Draw page. Reduce Motion:
  no motion and no confetti, instead a still 6 pt amber ring (`Liveliness.ringKey`) fades in and out
  once in 600 ms; sound stays. VoiceOver hears `pageFinished` once. No parents switch, no new haptic,
  no new saved field. Store text says "kıpırdar" / "wiggles", never "canlanır" or "comes alive".
  The spoken page name at the finish (2c) became the word strip below (owner decision, 10 Dec 2026).
- Word strip and My Words (owner decision, 10 Dec 2026; the owner's request, not a council vote, so
  it overrides "no written word", "recorded human voice only" and "nothing counted at the finish"
  for this one feature): 1.1 s after the confetti of a finished bundled page, a white strip on the
  bottom edge of the picture (88 pt phone, 128 pt tablet, `lib/widgets/word_card.dart`) shows the
  page's English word big and, in a Turkish app, the Turkish name under it, both in lower case as
  early reading books print them ("elephant" over "fil"; `WordCard.wordOf`, proper nouns such as
  T-Rex and Earth keep their capital; second round of 10 Dec 2026, was title case from the owner's
  "Elephant"). The device's offline English voice says it once (`WordVoice`: a
  bundled `word_<word>` clip first, then `SpeechService` on the `cobi.paint/speech` channel, iOS
  AVSpeechSynthesizer, Android TextToSpeech with installed offline voices only; no voice: the word
  only). The whole strip says it again; no close button, no timer; the first touch anywhere else
  closes it and still does what it came for (`TapRegion`), so undo, home and the palette never wait.
  An undo before it shows means no strip; VoiceOver's undo, redo and palette close it too.
  With VoiceOver on the strip is announced (in VoiceOver's own language: an announcement carries no
  language) and the strip itself reads the word in an English voice (`LocaleStringAttribute`),
  never with the device voice at the same time. The word joins My Words
  (`learned_words`, page ids, newest first; an update starts it from finished artworks): a white
  card after the last category, only once a word exists, one tile per English word on the child's
  own picture, a tap says it. No total, no empty slot, no "words left", no badge, no quiz (the one
  bounded exception is Büyük's listen and find, below), no locked-page word. A Parents switch (`wordCard`, on by default) turns off both. Page names are
  short everyday words, checked one by one (`plan/olgunlasma-2026-12-10.html`, test in
  `test/builtin_images_test.dart`). Store text says the child "sees and hears the English name",
  never "teaches English". Google's Teacher Approved program takes neither language-learning apps nor
  apps designed to be used with an adult: no "learn English" positioning, no "english" store keyword,
  and the store text does not sell the parents' list as "use it together with your child".
- Learning, second round (10 Dec 2026; the plan with sources is `plan/ogrenme-2026-12-10.html`):
  - Spaced repetition: each word keeps, on the device only, the day it was last heard on time and
    its step (`word_reviews`, `lib/models/word_review.dart`); it is due 1, 3, 7, 14, then every 30
    days later, and an early hearing changes nothing. The child never sees it: no count, calendar,
    streak or "words left". It only orders the ear button's pick and the parents' list.
  - Listen and find (My Words): the child starts it with the ear button (top right, 82 pt, shown
    only when a word can be heard); nothing plays on opening. The button says one word, a due one
    first, never the same twice in a row, and scrolls its picture into view; a press within 800 ms
    of the last one does nothing. Minik never asks a word without showing its picture: the picture
    is ringed at once (naming, errorless). Büyük: the ring waits for a second press of the ear, so
    the child can look first (retrieval); meanwhile the ear button shows a selected state, so the
    press is visible with the Silent switch on. That wait is the only place the council's "no
    quiz" rule bends (the Scene decision vetoed the question itself, "Which one is flower?"): it is
    not a council vote, it holds for this feature only, the reason is section 6 of the plan, and it
    waits for the owner's answer in the PR (if no, Büyük rings at once like Minik, one line in
    `_listen`). Every picture says only its own word; the asked one grows once (with Reduce Motion
    the ring shows briefly instead). A picture that is not the asked one gets nothing but its own
    word: no extra sound, text or mark, no score, no round, no timer, no next question by itself.
  - Say Together (Parents, behind the gate): the words to say with the child, due ones first, a
    play button each, one suggestion for the parent. No number, date, chart, export or "learned".
- Bucket patterns (council P9, 8 Nov 2026, 5/5 with conditions): the bucket cycles like the brush,
  the first tap only picks it. Minik toggles plain ↔ dots (the mirror pattern); Büyük cycles plain →
  dots → stripes → rainbow (`_tapFill`, `_patternFor` falls back to plain when the mode drops to
  Minik). At most four patterns, never hearts, stars or checks; a new one only replaces a state with
  its own vote. `RegionFill.pattern` (`FillPattern`, JSON key `p` by name, absent for plain; an
  unknown name reads plain) keeps `c` as the child's colour even under the rainbow, so 2.2.0 shows a
  flat colour and the region counts as coloured. The same colour and pattern again is not a step; a
  new pattern in the same colour is one (`wouldChange`). The maths lives in
  `lib/engine/render/fill_patterns.dart` and runs only in `PageLayers._paintFills` (word writes):
  the ground is always the child's colour; dots and stripes use `markTone` (light (2c+765)/5 for luma
  < 160, dark 2c/3 above; every palette colour differs by ≥ 50 luma and ≥ 1.5:1, tested); dot step =
  short side / 21 (48 px), radius 28% of the step (marks under a quarter), one-pixel blend ring,
  staggered rows anchored to the page so neighbours line up; stripes 45°, period = short side / 8
  (128 px), two fifths mark, at most eight pairs per page; the rainbow is one smooth run of the first
  six Minik colours down the region's height (`rainbowRows`, one word per row), region-anchored,
  colour ignored. The button shows the state by shape (`FillGlyph` for dots and stripes, the rainbow
  badge for the rainbow), the colour stays in the badge; VoiceOver names `fill`, `fillDots`,
  `fillStripes`, `fillRainbow` and hears the new name on every cycle. Clips `fill_dots` and
  `fill_stripes`; the rainbow reuses `rainbow`. The eraser, undo, auto-complete (always plain) and
  `PageProgress` are unchanged; the app never puts a pattern on a region by itself. Store copy says
  "benekli dolgu; Büyük modda çizgili ve gökkuşağı da", screenshot 5 is taken in Büyük.
- Palette (8 Nov 2026): Minik 9 colours, Büyük 18 (`littlePalette`, `bigPalette` in the coloring
  screen); the two newest, caramel `0xFFD9A066` and cocoa `0xFF5D4037`, give every child the colours
  of the people they know next to peach and brown, and are named after food, never "skin". Both modes
  use five palette columns in the tall layout, so the nine Minik colours keep their places when a
  child moves to Büyük (18 colours, eraser and brush size are four full rows); the wide layout uses
  two columns in Minik and four in Büyük (three would shrink Büyük's cells under 44 pt on a landscape
  phone). `colorNames` in every ARB file and `color_<n>` in `tool/voice/README.md` follow the order.
- Mirror drawing (council decision, 3 Nov 2026): only on the free drawing page, where it takes the
  fill button's place (a fifth 82 pt button does not fit a 375 pt phone, and a bucket on a blank
  page only recolours the paper). Minik has one switch: four-way on or off. Büyük cycles off, 2,
  4, 6 on the same button, no menu. A stroke carries its symmetry (`Stroke.symmetry`, JSON key
  `m`); copies are drawn by `PageLayers.paintStroke`, never stored, so one stroke is one undo step
  and the eraser mirrors too. `MirrorGlyph` shows one petal and its copies; the faint mirror lines
  on the canvas are not part of the saved picture.
- Stickers (council decision, 3 Nov 2026): no sticker button and no picker. The brush button's
  cycle ends with the sticker mode (marker, rainbow, crayon in Büyük, sticker); every stamp is the
  next of the 16 stickers in `lib/data/stickers.dart` (generated by
  `tool/stickers/build_stickers.py` from Fluent UI Emoji), and the button shows which one comes
  next. A finger down stamps one, a drag leaves a trail, one finger is one undo step, the eraser
  peels the stickers it runs over and the mirror copies stamps too. Stickers live in
  `ColoringDocument.stickers` (optional JSON key `stickers`), draw above the line art and never
  count towards finishing a page.
- Brushes (council decision, 3 Nov 2026; the extra brushes waited for incremental baking): marker,
  rainbow, crayon, spray, glitter and neon, all drawn by `drawStroke` in
  `lib/engine/render/page_layers.dart`. Minik cycles marker, rainbow, spray, glitter, sticker;
  Büyük adds the crayon after the rainbow and the neon pen after the glitter (`_bigOnlyBrushes` in
  the coloring screen). No menu: the button's glyph changes with every state (`SprayGlyph`,
  `NeonGlyph`, the sparkles icon for glitter), the badge keeps the colour and VoiceOver reads the
  name. Every brush is deterministic: the scattered ones seed their randomness from the stroke's
  first point and size (`_seeded`), so a saved or mirrored stroke looks the same everywhere. No
  blur filters, no animation, and a tap with any brush leaves a mark. The picture under the finger
  is a Fluent UI Emoji tool in `assets/images/tools/` (paintbrush, crayon, extinguisher, wand,
  flashlight) with its tip at the finger.

## Coloring pages

A page works for a toddler when it has closed areas a fingertip can hit. The bundled pages are
generated, never hand-edited: `tool/pages/catalog.json` lists the subjects (Fluent UI Emoji,
MIT, pinned commit) with Turkish and English names, and `tool/pages/build_pages.py` downloads,
renders, outlines, measures and writes `assets/pages/<category>/<code>.png` plus
`lib/data/builtin_images.dart` with each page's level:

```bash
python3 tool/pages/build_pages.py --work /tmp/cobi-pages --dart ~/flutter/sdk/flutter/bin/dart
```

Levels come from the page check (same rule in `PageCheck.level` and `level_for`): 1 = up to
4 finger-sized areas and 10 regions, 3 = 8+ finger areas or 16+ regions, else 2. Pages are never
locked; a category lists the child's current level first (`lib/data/page_order.dart`).

Catalog rules (5 Nov 2026; ten categories, 336 pages on 8 Nov; eleven categories, 467 pages on 11 Dec; fourteen
categories, 565 pages and 544 words after the second batch and its two reviews the same day): an entry that
cannot ship keeps `"skip": "<reason>"` and `test/builtin_images_test.dart` keeps the catalog and the bundle
identical. A page id is `<category>_<code>` and saved artworks store it with the asset path, so a shipped
page never changes category. A new category goes last on the home screen (children find cards by
place), needs about 16 pages on its card (its own and lent ones), gets exactly 8 free pages, mostly
level 1, and a spoken-name row in `tool/voice/README.md`. School and Sports did not become cards
because they were under this 16-page bar. Body is the one exception, with 10 pages: body words (ear,
nose, mouth, eyes, foot) are core vocabulary for 2-5 year olds, and the page test checks Body at its
real size.
Passing the page check is not enough: look at the new pages and drop the ones a 3-year-old would not
recognise (abstract tiles, text inside the art, near-duplicates of a page already in the app). A page
may share a subject with another page only when the outline is clearly different; a near-copy is
dropped even when its word is new.
On 6 Nov the owner had 13 subjects this rule had dropped added anyway (Milky Way, desert, mountain
lake, snowy mountain, umbrella in the rain, leaves in the wind, Ferris wheel, roller coaster,
joystick, game controller, necktie, lab coat, horn); they ship, do not remove them.

Celebrations (8 Nov 2026, Dalga 1): the tenth card, `celebrations` 🎉, last after Clothes (the scene
card, when built, still comes after it). It is the permanent home of the seasonal packs (winter and
New Year first; Ramazan Bayramı, 23 Nisan and Mother's Day follow in later releases, each shipped by a
release, never by a date rule in the app). A pack is new pages with `category: celebrations` plus
pages the older categories lend through `"also": ["celebrations"]` in the catalog (`ColoringImage.alsoIn`,
generated): the lent page keeps its id, its folder and its own category, so saved artworks never move,
and it is free or not where it lives; the 8-free rule counts only the category's own pages.
`getImagesForCategory` lists the own pages first, then the lent ones. The three subjects dropped on 8 Nov
(sparkler, confetti ball, disco ball) keep their `skip` reasons.

At Home (11 Dec 2026): the eleventh card, id `house`, 🛋️ (Ev / At Home), last after Celebrations: things
in a house (bed, door, spoon, toothbrush, toilet, tools). The id is `house` because `home` is already the
Home button's l10n key and VoiceOver label, and every draft language names a category under its id. The
English name is At Home and the icon a sofa, so neither repeats the Home button's house; the house page
(`things_1f3e0`) is lent to the card. School things (book, pencil, ruler, scissors) went to Things, because a
School card would have had fewer than 16 pages. That round added 131 pages and 131 new words (318 to 449),
each reviewed one by one: the word a parent says to a 3-year-old (alarm clock became clock, ox became bull,
brick became wall), no word the catalog already has, no near-duplicate of a page in the app. A later review
dropped lime (reads as the lemon), kebab (unreadable, and a kebab is not a döner) and fan (25 dense regions,
ambiguous word), renamed juice box to juice and shopping bag to shopping bags, and swapped the one-tap free
pages door, key and toothbrush for television, box and plate. A few pages keep dashed inner detail lines
(light bulb filament, cheese holes), like the older fries and medal pages; their outer outlines are closed
and they pass the page check. `fluent_urls` also finds a skin-tone subject's default art
(`Default/Flat/..._flat_default.svg`); a skin-tone folder is a person or a body part, and only body parts
are allowed.

Second batch (11 Dec 2026): the owner wanted the words at least doubled (318 to 636) and allowed the weaker
Fluent subjects (score 2) plus body parts, numbers, shapes, tools, sports equipment, buildings and a few
non-human faces (robot, alien, ghost, pumpkin, sun and moon faces). Not allowed: hand gestures, animal
faces, weapon-like things (karate, boxing glove, target), frightening animals, medical objects (the hospital
stays as a building), underwear and cosmetics, alcohol, pork. 293 rows were reviewed one by one, 110 pages
and 106 words kept. An independent review the same day dropped eight of them (rope, ram, buffalo, sunset,
fog, lungs, train station, Japanese castle; each keeps its reason in `skip`), which leaves 102 pages and 99
words. The rule both reviews used, the same as the catalog's: a page may share a subject with another page
only when the outline is clearly different. Envelope (next to letter), subway (next to train) and cup (next
to drink) came back from the batch 1 drops on that ground; ram (88-94% the sheep's outline) and buffalo
(72-74% the bull's) stayed out although their words were new. Three pages share a word the catalog has
because the outline is clearly different (sun and moon with a face, desk bell). A second review dropped
the night page from batch 1 (`nature_1f303`): its skyline is the city page's, only the sky differs.
Letters on a building's sign (the shop's 24 H, the hotel's H), digits on the number keycaps and the 8 on
the pool ball are part of the picture's shape, not words to read, so those pages stay; the shop is not
free. The pool ball is an open question for the owner: the 5 Nov plan had dropped it as a gambling hint.
Three cards came after At Home: Numbers & Shapes 🔢 (`numbers`: 0-10 on keycaps, circle, square, triangle,
rhombus, arrow, spiral; borrows the heart and the star), Body 👂 (`body`: ear, nose, mouth, tooth, eyes,
foot; 10 pages, the exception to the 16-page bar above) and Places 🏙️ (`places`: hut, bridge, hospital,
museum, shop; borrows the house, the school and the castle). The free numbers pages are 0-5, ten and the
arrow: circle, square and triangle are one-tap pages (one finger-sized area), so they left the free set
like door, key and toothbrush in At Home, and the nose in Body gave its free place to the footprints;
the page test holds every free page of the four new cards to at least two finger-sized areas. Places
has only two level-1 pages (buildings have many windows), so its 8 free pages are the easiest ones
without text in the picture (the shop's sign says 24 H): hut, fountain, tower, hospital, building,
museum, post office, stadium. Sports equipment stayed in Things with the older balls: a Sports card
would have had 7 pages of its own. Fluent UI Emoji has no more subjects that pass these rules: the rest are people, hand gestures, flags, money, weapons or abstract symbols, so 636
words needs a second art source.

For hand-drawn art, run the check before adding a page:

```bash
~/flutter/sdk/flutter/bin/dart run tool/page_report.dart <page.png>
```

Use the Flutter SDK's own `dart`; an older Homebrew `dart` on PATH cannot run the tools.
`PROBLEM` blocks the page; `weak` means redraw when there is time. The built-in page test keeps
the list of failing pages (`_pagesToRedraw` in `test/engine/region_builder_test.dart`) exact and
checks every catalog level against the page check.

## Building blocks in the code

- `KidButton`, `PressableCard`, `ForgivingTap`, `EraserGlyph`: `lib/widgets/kid_button.dart`
- `KidPalette`: `lib/widgets/kid_palette.dart`
- `showParentalGate`: `lib/widgets/parental_gate.dart` (four number words, growing lockout,
  20 s idle close unless assistive navigation is on)
- `showCelebration`: `lib/widgets/celebration.dart`; `Liveliness`, `livelinessPose`: `lib/widgets/liveliness.dart`
- Fill patterns: `FillPattern` in `lib/engine/document/coloring_document.dart`, the maths in
  `lib/engine/render/fill_patterns.dart`, the glyphs `FillGlyph` in `lib/widgets/kid_button.dart`
- Control sizes: `KidMetrics` in `lib/widgets/kid_metrics.dart` (coloring and scene screens)
- Short labels that stay whole: `OneLineLabel` in `lib/widgets/one_line_label.dart`
- Page quality: `PageCheck` in `lib/engine/region/page_check.dart`
- Store screenshots: the walk `integration_test/store_shots_test.dart` (frames shot by
  `tool/store/take_screenshots.py`, captions and upload order in `tool/store/caption_screenshots.py`);
  `08_patterns` is the only Büyük frame, every other frame is Minik, the walk sets the mode itself

## Before calling a UI change done

1. `flutter analyze` and `flutter test`. The tests include the narrow-phone palette test and the
   tap target, label and contrast guideline checks (`meetsGuideline`, `test/accessibility_test.dart`
   covers home, category, coloring page, My Artworks, its sheet and dialog); add a guideline check
   for every new screen.
2. Run it: phone portrait and landscape, a 375 pt and a 393 pt wide phone, iPad, and a 320 pt
   Split View pane (the controls shrink to fit, never below 44 pt). Use only the
   separate `CobiPaint_Pixel` emulator (port 5580), never the Replay emulator (5554).
3. Check with Reduce Motion on, the Silent switch on, VoiceOver on and text size at maximum.
4. Write the HIG and App Review result per item (COMPLIANT / JUSTIFIED DEVIATION / GAP).

Sources: https://developer.apple.com/design/human-interface-guidelines ,
https://developer.apple.com/kids/ , https://developer.apple.com/app-store/review/guidelines/ ,
the reports under `plan/` in this repo.
