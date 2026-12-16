# Rollout note

Manual place changes that a code publish doesn't carry. Newest first.

## 2026-11-26: Shop thumbnails

- Uploaded 23 shop thumbnails (assets/shop/, from `scripts/shop_thumbs.py`) as images under
  user 7089502211; ids are in `THUMBS` in src/client/ShopClient.luau. Nothing to do per place.
- [ ] Creator Hub: set the Party Animal pass (2100270141) icon to assets/icons/party_animal.png
  (the shop falls back to the drawn thumb until then).

## 2026-11-26: Front practice cameras (PLAYTEST)

- Moved PracticeCamera_Gym / PracticeCamera_Burgers in all 12 PLAYTEST homes to face the
  player from the garage door / outside the kitchen window (same as `scripts/build_scene.luau`).
  Production gets them when the scene script is run there.

## 2026-11-26: Party Tickets

- Uploaded via Studio MCP: ticket icon 96730617685238 and coin icon 117706289482395
  (assets/ui/). Party Animal pass icon is assets/icons/party_animal.png.
- [x] Party Animal game pass 2100270141 created in Creator Hub (149 Robux) and set in
  `Products.partyAnimalPassId`. (Open Cloud refused to create it from the PLAYTEST Studio.)

## 2026-11-25: Practice rooms (PLAYTEST)

- Rebuilt workspace.Homes in PLAYTEST from `scripts/build_scene.luau` (homes section only): each
  home now has an open garage gym and a kitchen behind a picture window, with
  PracticeSpot_Gym / PracticeSpot_Burgers and PracticeCamera_Gym / PracticeCamera_Burgers.
  Basketball keeps PracticeSpot / PracticeCamera on the driveway.
- Production still has the old solid homes: run `scripts/build_scene.luau` there before the
  next Production publish (the code falls back to the driveway if the room spots are missing).

## 2026-11-25: Production experience created
- Studio File > New, ran scripts/build_scene.luau, synced default.project.json with Rojo (port 34875).
- Published as a new experience owned by Flamingo Skies Pier (group 962391373):
  universe 10778958069, place 71858386860011. Private (only collaborators). Team Create on.
- Experience Settings > Security: Enable Studio Access to API Services on.
- Creator Hub: VIP pass 2100887538 (199, on sale); developer products 500 Huss 3736028510 (25),
  1,750 Huss 3736028729 (75), 5,000 Huss 3736028812 (199), Second Wind 3736028871 (15),
  Throw a Party 3736028927 (99). Managed pricing off on all (in-game prices are fixed).
- Creator Hub: developer product Huss Boost 3736030396 (29, managed pricing off).

## Before the first Production publish (checklist)

- [x] Game Settings: max players 12 (Production place serverSize 12, checked 2026-11-26).
- [x] Game Settings > Security: enable Studio Access to API Services (PlayTest). Saves tested 2026-11-26: bought a dance, rejoined, Huss and owned items persisted.
- [ ] Create the Roblox group; set `GROUP_ID` in `src/server/services/RewardService.luau`.
- [ ] Create the VIP game pass and 5 developer products (HP 500 / 1,750 / 5,000, Second Wind,
      Throw a Party); fill the ids in `src/shared/Products.luau`.
- [ ] Production place: run `scripts/build_scene.luau`, set max players, then publish from Rojo
      with `default.project.json`.
- [ ] Phone test with real players (touch layout was checked by maths only).
- [x] Own "huss" recordings (6 takes, assets/audio, IDs in StationFx).
- [x] Own "ahh almost almost" recording (assets/audio, ID in StationFx).
- [ ] Upload `assets/thumbnail.png` as the experience thumbnail (Creator Hub > Places > Thumbnails).
- [ ] Tag the published version (`v0.1.0`).

## 2026-11-24 - [PLAYTEST] place (121340921046411)

- Rebuilt the town with `scripts/build_scene.luau` for 12 players: workspace.Homes (Home1-12, six
  per side of the street) and the party house at the west end of the street (with side windows).
  Replaces the single workspace.Home. SpawnLocation moved to the street; players are placed on
  their home's PracticeSpot by code.
- Turned the party house 180 degrees so its front, guests and lawn face down the street
  (scene script fixed to match).
- To do in Game Settings: max players 12.

- Built the night town with `scripts/build_scene.luau` (Home with hoop, ball, practice camera;
  party house next door; street, lamps, moon; night Lighting). Baseplate recoloured, grid texture
  removed, SpawnLocation moved to the practice spot and hidden.
- Production: ran the same script there 2026-11-26 (12 homes, front cameras, lighting).
- 2026-11-25 Production social links: Discord https://discord.gg/rCDG7sVwAa ("Flamingo Skies Pier Discord"), Roblox Community 962391373 ("Join Flamingo Skies Pier (+50% Huss)"). Group bonus raised to +50% (Rewards.groupBonus 0.5)..
- 2026-11-25 Huss Boost icon added (assets/icons/huss_boost.png). Uploaded 2026-11-25 via Studio MCP (Open Cloud): VIP pass + 6 product icons, thumbnail as homepage thumbnail (asset 90884851085639, approved). Spare image asset 135196325607800 also uploaded, unused. Experience icon still missing.
- 2026-11-25 Production published as version 7: Huss Boost + group bonus +50% live.
- 2026-11-25 Experience icon set (image 135129487613355, Open Use) and detail-page thumbnail set (image 99786376501858, Open Use) via Assets API updateMask=icon/previews. Earlier non-Open-Use uploads 119525705898812 and 135196325607800 are unused.
- 2026-11-25 Uploaded via Studio MCP: beat kick audio 128535338677323 (assets/audio/beat_kick.wav, our own synth; was in moderation review at upload) and Settings icon 111747124734544 (assets/ui/settings.png). Night Huss is now practice points / 10 (Progress.hussPerPoint).
- 2026-11-26 Production: granted universe 10778958069 Use permission on 48 of our uploaded assets (sounds, shop thumbnails, icons) via asset-permissions API; beat kick, settings icon and new thumbnails were blocked before. Experience is now Public (needed for video upload).
- 2026-11-26 Production published (v0.1.0). Then found players with Burgers were walled into the kitchen (no exit). Cut a doorway at the back of the kitchen/garage Divider (DividerHeader above it) in all 12 homes, in PLAYTEST and Production Edit; build_scene.luau matches. Needs a Production republish.
- 2026-11-26 Production v0.1.3 published (menu/focus/friend bonus). Created badges 1-5 (Welcome, First Dawn, Party Starter, Life of the Party, Can't Resist) via Open Cloud, free; ids in Badges.luau, the rest queued in docs/badges.md (5 per day).
- 2026-11-26 Content rating questionnaire done (Global: Minimal). Regional pricing already on for passes. Auto-translation on (user).
- 2026-11-26 Created developer product Starter Pack (3736548404, 49 Robux, regional pricing requested, icon assets/icons/starter_pack.png) via Open Cloud. Uploaded shop thumb trail_starter (72024198992120) and granted it to the Production universe.
- Starter Pack moved to a game pass (2102291673, 49 Robux, same icon) the same day; the developer product 3736548404 is unused: take it off sale in Creator Hub. Referral Rewards banner published (user).
- 2026-11-26 Uploaded trailer (huss_trailer_30s_roblox.mp4, asset 78514678796498) rejected: Video Quality Guidelines (cinematic cut, caption cards, staged hero). Pending: a plain gameplay recording of the live game, cut with no added text. 2 of 3 uploads left until 26 Dec.
- 2026-11-27 Production v0.4.0 published (M1-M4 code). Badges 6-10 created (Rookie Baller, Rookie Lifter, Line Cook, Combo x50, Grinder); ids in Badges.luau, live with the next publish.
- 2026-11-27 Gallery images 1-4 (assets/gallery/) made for the detail page and ads (user uploads). Gameplay video take 3 (.trailer/huss_gameplay_v3.mp4, 29.5 s, Studio 16:9 emulation, game audio only, own avatar blurred) uploaded by the user; 1 of 3 video uploads left until 26 Dec. Production published as v0.4.2 (give-in banner order, Second Wind beside the focus bar, quest card fold on phones).
- 2026-11-27 Launch event (5 Dec) submitted for featuring (user). Detail-page gallery images 1-4 uploaded (user).
- 2026-11-27 Ads Manager campaign "Launch week" created (user): Plays, All players, daily budget, card, starts 2026-12-05 09:00 Jakarta for 7 days, creatives = main thumbnail + gallery images. Launch event also 2026-12-05 09:00.
- 2026-11-27 Production StarterGui.ScreenOrientation Sensor -> LandscapeSensor (set in Studio; also in default.project.json). Published as v0.4.3. Live check by user: badges award, phone layout OK.
- 2026-11-27 Production published as v0.4.4: AFK switch (side menu), Starter Pack button under the quest card (after-Dawn pop-up removed), phone layout (2-column side menu, Dusk hint under the title, Dusk title clear of Roblox's buttons). Live checks by user: quest banner, LAUNCH code, invite reward, friend invite, phone layout.
- 2026-11-28 Badges batch 3 created in Production: Baller, Gym Rat, Short-Order Cook, Bad Influence, Hype Crew (15/38).
- 2026-11-28 Production published as v0.4.5 (by Claude, on Edbert's request): badges batch 3 ids, Dawn results card fits phones, stronger Reduce flashing.
- 2026-11-29 Badges batch 4 created in Production: Full House, Locked In, Hooper, Iron Pumper, Grill Master (20/38). Not live until the next publish.
- 2026-11-29 Test data wiped (Edbert's go-ahead): PlayerData_v1 Player_7089502211 (wzhenh) and Player_11774352542 (mahjongmayhemtest1), their ReferralRewards_v1 keys, and all their LB_v1_* / LB_w2968_* entries. Done from a Studio playtest server (Open Cloud data store scopes were refused even when granted); verified gone afterwards. Badges and game-pass ownership unaffected.
- 2026-11-29 Launch moved earlier (meme timing): ad campaign "Launch week" adjusted by Edbert to start now; the 5 Dec event stays as a launch-weekend event.
- 2026-11-30 Badges batch 5 created in Production: Peer Pressure, All-Star, Powerlifter, Head Chef, Pro (25/38).
- 2026-11-30 Production published as v0.4.6 (by Edbert): second night x2, next-night goals on the Dawn card, Dusk 20 s / Dawn 15 s, mobile pink-beat fix, badge batches 4-5.
- 2026-12-01 Badges batch 6 created in Production: Hype Machine, Party Legend, MVP, Beast Mode, Executive Chef (30/38). Not live until the next publish.
- 2026-12-01 Analytics: game is "Ages 16+ and trusted friends" until 100 highly engaged players (3 now). New ad campaign "Kids & Select unlock" ($8/day, Qualify for Kids & Select goal) published by Edbert; "Launch week" to be paused.
- 2026-12-01 Game description: added the LAUNCH code line (redeem in Daily, 500 Huss until 13 Dec). Event renamed LAUNCH NIGHT -> LAUNCH WEEKEND PARTY (5-12 Dec, image unchanged).
- 2026-12-01 Event LAUNCH WEEKEND PARTY set to private (Edbert's call): hold the launch event until the game is open to all ages; then re-date it, make it public and extend the LAUNCH code.
- 2026-12-02 Badges batch 7 created in Production: Legend, Hall of Fame, Titan, Iron Chef, GOAT (35/38). Live with the next publish.
- 2026-12-02 Production published as v0.4.7 (by Edbert): forgiving first night (half temptations/drain until tutorial done), partier target tag + nearest-trainer hint + dawn countdown, badges batch 7. Synced into Studio by script edits (Rojo not connected).
- 2026-12-02 Production published as v0.4.8 (by Edbert): first-night 20 s grace + persistent beat hint, YOU LASTED UNTIL DAWN banner + 150 Huss first-night bonus, nights 120 s. Synced into Studio by script edits.
- 2026-12-03 Badges batch 8 (last) created in Production: GOAT Baller, Gym Legend, Master Chef. All 38 badges have ids; live with the next publish.
- 2026-12-03 Production published as v0.4.9 (by Edbert): badges batch 8 (38/38 live), first-night 84 bpm slow start, hit ring mint/pink feedback, favourite prompt + like ask for winners. Synced into Studio by script edits.
- 2026-12-04 Training music: 3 ElevenLabs Music tracks (Edbert's paid Starter plan, commercial licence; indie-game use allowed), cut to 32-bar 100 BPM loops (assets/audio/music_*.ogg). Uploaded by Edbert to the Flamingo Skies Pier group (Open Cloud audio upload refused "User not authenticated"): basketball 83928609767873 (Midnight Skid), gym 123830177190736 (Night Slide), burgers 117870652959833 (Memphis). Same owner as the universe, so no permission grant needed. Synced into Studio by script edits.
- 2026-12-04 Production published as v0.4.10 (by Edbert): difficulty modes (Easy x1 / Medium x1.5 / Hard x2, Medium/Hard 3-note bars), osu-style circles (keys spread and numbered, phone button shows one ring + xN), 2-key F/J lanes, station music (ElevenLabs), big PARTY TONIGHT flyer, fewer pink fakes + warning, slim bass-drop strip, flicker fix, quit-mid-night analytics (QuitFirstNight*/QuitNight*).
- 2026-12-05 Description rewritten in the style of the top huss games (hook line, emoji bullets, LAUNCH code, like/favourite ask). Server size kept at 12: the street has 12 homes, one per player; raise it only together with more homes.
- 2026-12-05 Studio only (not published): Mahjong's Rojo project had synced into the Huss place; removed its leftovers ReplicatedFirst.LoungeLoading and ReplicatedStorage.ModifierEffects. Huss code re-synced from this repo. Serve Huss with the project's own Rojo (rokit, 7.7.1) on 34872.
- 2026-12-05 Production published as v0.4.11 (by Edbert): first-workout bonus at 45 s, Dawn countdown, a coin per hit, button back to 2-beat rings with x2 only for doubles; partiers tag trainers (streak shield); Christmas Eve nights (snow, tree, Santa Hat) until 31 Dec; station hats at level 20 (Shop > Hats); nights 90 s; phones tap the circles on Medium/Hard.
- 2026-12-05 Feedback pipeline: Settings > FEEDBACK -> MemoryStore queue "Feedback" (filtered text, 30-day TTL) -> Vesper (flamingo-skies-discord-bot dd8c251) -> #feedback-inbox (ADMIN category). Needs an Open Cloud key with memory-store.queue:dequeue + :discard on this universe as ROBLOX_FEEDBACK_KEY in /opt/fsbot/.env, and GAMES with universe 10778958069.
- 2026-12-05 Production published as v0.4.12 (by Edbert): taps count on press (button and phone circles are buttons), focus-loss reasons, forgiving note matching, release-timed calibrations reset (Progress.migrate), first-night players untaggable, Christmas banner for mid-Dusk joiners, hats refit after avatar load, lighter snow, Settings > FEEDBACK (-> Vesper #feedback-inbox).
- 2026-12-07 Production published as v0.5.0 (by Edbert): night circuit (Basketball -> Gym -> Burgers, 4 s runs with a gold path, practice resumes on arrival, combo kept; Dusk station pick removed), LOCKED IN street counter, Dawn Rush (last 15 s pays x2), HUSS! shockwave every 16 in a row, night-start camera sweep, streak shield blocks every partier disturbance, Easy Gym double rep {0,2,4,5}, other trainers' MISS! for partiers only, night loop survives errors, Dawn/Christmas banners before their cards, tablet Dusk layout, Night2/Night3 funnel steps + LeftBetweenNights event. Code only, no manual place changes.
- 2026-12-07 Production published as v0.5.1 (by Edbert, ~20:18): Dusk asks "HUSS TONIGHT?" (HUSS! / NOT TONIGHT replace the AFK button), Dusk and Dawn gather everyone at the party house with a held podium shot (walking hands the camera back), Dawn podium for the top 3 rises out of the street (steps 5/3.5/2.2 high, place and name printed on the front, long names on two lines), results card waits for the Dawn banner then folds after 8 s, developer account (7089502211) kept off every global leaderboard (save untouched). Code only, no manual place changes.
- 2026-12-10 Production published as v0.5.2 (by Edbert, ~19:29): Dusk ready-up (once every player has answered HUSS TONIGHT?, the rest of Dusk drops to 5 s); night streak (nights in a row this session: pay x2 from night 2, x2.25 from 5, x2.5 from 10; streak-only rewards at 3/5/10/15/20/30 nights: tickets, Night Owl and Can't Stop Hussing titles, Moonlight trail, Sunrise Crown; owned rewards become a ticket; 5-min same-server rejoin grace; flame chip by the clock, Dawn reward track, Dusk 'tonight' line, streak banners; funnel steps Night5/10/20/30); night-sweep arrow shows as '>'. Code only, no manual place changes.
- 2026-12-13 and 2026-12-14 11:39 Production republished by Edbert without the Rojo sync (Rojo server down): same code as v0.5.2, not tagged.
- 2026-12-14 Production published as v0.5.3 (by Edbert, version 136): LeftMidNight analytics event (value = seconds into the night; fields = Night 1 / Night 2+ and team, best combo bucket, miss-rate bucket), built inside the pcall so it can't break the leave handler. Invisible to players. Code only, no manual place changes.
- 2026-12-16 Project stopped by Edbert. The game stays public on v0.5.3 with no further updates; ads to be paused by Edbert in Ads Manager. Last finding (LeftMidNight, 21 first-night quitters): 13 missed half or more of their notes, 11 never passed a combo of 3, 2 played well and left; the planned fix (forgiving first night) was not built. Lessons carried to Mahjong Mayhem in the 'Huss Huss Huss lessons for Mahjong Mayhem' doc.
