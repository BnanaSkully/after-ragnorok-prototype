# Development notes

A log of what has been built, decisions made with Nathan, and things learnt.
CLAUDE.md holds the rules for working; this file holds the history.

## Built so far (in order)

1. Doom countdown and end screen; later a Play Again button on every end screen.
2. Factions, auto-resolve combat (attacker wins with attack / (attack + defence)).
3. The Landing (click a hex to found your city), the Crossing (journey events in crossing_events.gd).
4. Sköll: Phase 2 boss. Can't be killed, only driven back. Arrives turn 14, warnings from turn 10.
5. The Sun's Daughter: chooses a protector by Favour at the Landing; judges her protector (fed people, ready walls/army on turn 14); goes rogue at Favour 2; can be persuaded back (Favour x 10%); can be traded from turn 10 (price can be negative; scared AIs offer her to you).
6. Economy (standard 4X): several units built with Industry, food upkeep and desertion, walls, garrisons, city growth from Food.
7. Diplomacy: oaths/pacts (each faction its own word), demands, Trust, memory of broken promises, the AIs' own offers and betrayals. One diplomatic action per turn.
8. Four factions: Norse (player), Japanese, Celtic, Greek (placeholder names). 15 x 11 map.
9. Rifts: rolled on turn 2, hidden, one per map section; Sköll comes through one at random, only that one is revealed; re-rolled each time he's driven back.
10. Fog of war: player sees 3 around city, 2 around units; Sköll sees 2 (only spots a rogue Daughter within 2).
11. Code split: game_state.gd (rules) vs main.gd (2D view); hex_map.gd (grid rules) vs hex_view_2d.gd (pixels).
12. Phase 3 designed (not built): bind Sköll with a 3-link chain; see CLAUDE.md.
13. Early game fix (Nathan's playtest: "turns 1-10 are dead, I just press End Turn"): fog of war with memory for every faction, scouts, ruins, rifts found by exploring, outposts (capturable), 2 Industry a turn + 5 at the Landing, small events every 2-3 turns, and a choice pop-up. All standard 4X, chosen without asking as CLAUDE.md says.
14. War and peace: everyone starts at peace; attacking declares war (Trust costs, warmonger); peace by agreement with a truce; AIs declare war on you and on each other. Oaths became defensive alliances with a call-to-arms pop-up.
15. Terrain (plains, forest, hills, mountains, water: move costs, defence, outpost income, pathfinding), trading (a Deal panel: demands, trades, gifts, paying for peace; AI trade offers), and taking cities in war: they become tributaries paying half their Industry, until they rise up.
16. Closed borders: at peace you can't enter another faction's land without an oath or an open-borders agreement; crossing declares war; units left inside walk out at the end of the turn.

## Decisions Nathan made (and why)

- Sköll (Fenrir's son who swallowed the sun) instead of Fenrir: the myths never say Sköll died, so he can survive Ragnarök without contradicting them. "Fire wolf" = the sun burning inside him.
- The Sun's Daughter is a refugee, not a pantheon: she's the prize everyone makes decisions about. She chooses her protector; you don't choose her.
- "Treated well" = how well you run your kingdom (fed, ready for Sköll).
- Her trade value can be negative: she's a liability as much as a prize.
- Sköll: random rifts (not "nearest city", which was unfair: it hit the player 2:1). Rifts hidden until used, re-rolled on return.
- Fog of war for Sköll too: he can't see her beyond his sight.
- Pacts are faction-specific words (Norse oath).
- Breaking an oath costs the Daughter's Favour ("you can't be trusted").
- Generic 4X mechanics: use the genre default without asking.
- Rules separate from drawing so a low-poly 3D view can replace the 2D one later.
- War and peace (Nathan: "you forgot an important factor of 4X games"): without it every faction was always at war, so outposts changed hands constantly and AIs fought every neighbour. Oaths became defensive alliances, since plain peace now does what the old oath did.
- Asked "what other 4X rules are we missing": Nathan chose terrain first, then trading, and that taken cities become tributaries (not destroyed, not captured outright). Losing your only city would otherwise end the game, so tribute keeps a lost war survivable.
- Phase 3 design agreed (session of 2026-11-15, Nathan went with all of Claude's picks):
  - Win by binding Sköll with a 3-link chain, each link from a different faction: survival-only would repeat Phase 2, and the chain makes politics the only way to win.
  - Rogue factions are the existing AIs kneeling to Sköll when desperate or betrayed, so Phase 2 diplomacy pays off; no new factions.
  - Chaos factions are warbands from rifts that drain territory: cheap to build, and the first step toward the parked Doom-creatures.
  - The Long Night (10 turns) is the clock; losing also happens when the chain can no longer be finished (covers "everyone else went rogue").
  - Survivor score on a win: population of standing non-rogue cities, +5 if the Daughter is free. Makes saving allies a real choice.
  - If Sköll swallowed her: links are cheaper but he's Strength 20; binding him frees her.

## Things learnt (bugs found and fixed)

- Godot's editor warnings (integer division, names shadowing get/set/owner) don't show with --check-only; run the game with --debug --quit-after 5 to see them. Nathan saw 11 in his Debugger; now 0.
- The army snowball only showed with a test player that plays like a person (outposts on plains, a Granary, armies while Food allows): a naive one starved at 2 armies and hid the problem.

- A pop-up that blocks end_turn makes every headless test loop forever (the turn never advances). Tests must answer pop-ups (tests/helpers.gd answer_choices), and early_game_test checks the turn always advances.
- Beating a city's garrison used to move the attacker INTO the city (an old bug, found by the new "unit in someone else's city" check).
- Two tests (balance_state, rift_timing_test) still used the two-faction names (s.rival, s.diplomacy) and had silently stopped working. Run every test after big changes, not only the new one.
- A test that places units on fixed hexes breaks once terrain is random (the hex may be water): rule tests call H.flatten(s) to make the map plains; full-game simulations keep random terrain.
- Assigning a plain list to a typed array (faction.outposts = [...]) is a script error, and a test that hits a script error hangs until its timeout with NO output (Godot buffers it). If a test seems to hang, run it with a timeout and read the end of its output.
- An AI ally answered your call to arms even when it was the aggressor's tributary (at war with its own overlord): found by the "at war with overlord" check.
- One army alone almost never takes a walled city (Strength 3 vs defence 7-11), so cities were taken 0.06 times a game: siege support (+2 per extra army next to the city) is the usual 4X answer.
- HexMap.neighbours used to check all 165 hexes on every call; pathfinding made that too slow, so it now computes the 6 offsets (checked identical on every hex).
- A turn can't end while a pop-up waits, so a test that moves units (which can find ruins) must answer pop-ups again right before End Turn, or end_turn silently does nothing and later checks run on a turn that never ended.
- Check rules at the moment they're promised: units are walked out of closed borders at the END of the turn, so checking right after answering a peace offer (mid-turn) reports false problems.
- An AI offer that comes after another in the same "if" chain may never be reached: AI open-borders offers were 0 a game until they were checked before oath offers.
- Count a message once: the same messages can still be on screen after the player's moves and again after End Turn (the outpost-capture count was doubled at first).
- Sköll's "nearest city" targeting was biased by map geometry (2:1 against the player). Measure fairness with many simulated games before trusting a rule.
- Without the Daughter, a city made +0 Food with two units and could never grow: added standard city growth.
- Stored Industry counting as defence (an invented rule) made walls worth only +2. Removed; use genre standards.
- Equal speeds meant Sköll could never catch a fleeing Daughter: he sprints 2 hexes when he spots her.
- Units holding their faction and the faction holding its units leaked memory: Unit, Skoll and Diplomacy hold weak links back.
- "is_neighbour" used to measure screen pixels: a rule depending on drawing. Now uses hex coordinates.
- With three AIs at 35% each, offers popped up most turns: per-AI chance lowered to 15%, at most one per turn.
- Long text runs under the buttons on the right: check screenshots after adding any text.
- Nathan's playtest found what simulations missed (Strength not changing, no restart). Ask him to play after big changes.

## Measured numbers (simulated games)

- Four factions: Sköll's first attack hits the player ~26% (fair share 25%); player's city falls ~17%.
- With hidden rifts (two factions, earlier): city falls ~21% with the Daughter, ~29% without.
- A scared AI offers her in ~31% of games where it holds her.
- About 4 AI offers per game; AIs break agreements ~1 per game.
- War and peace (war_test, 300 games): AIs declare war on you 1.3 times a game, on each other 0.6; 1.5 peaces; allies honour their oath about as often as they break it (0.48 vs 0.44). Your outposts taken 2.0 -> 0.4 a game, AI-vs-AI fights 6 -> 1.
- Terrain, trading, tributaries (300 games each): about 3 trades a game; cities taken about 0.1 a game; endings 239 survived / 35 fell / 26 Daughter found. Siege: alone 30%, with two armies beside it 45-50%.
- Early game (300 games, a test player that explores and builds): 0 of 3000 early turns without a decision; endings 225 survived / 49 fell / 26 Daughter found (before the change, four_test: 229 / 50 / 21).
- Before vs after the early-game change, same simple player that never expands: each AI's units on turn 10 2.7 -> 6.0, AI demands per game 0.5 -> 1.25, oath offers 4.9 -> 5.0.

## Where we stopped (end of the borders session)

- Nathan asked why the last round took long. Answer: mostly testing. The full suite takes 12-15 minutes and ran several times, border_test ran about 5 times, and three rounds went on false alarms from the tests themselves (checking mid-turn, a ruin pop-up stopping End Turn) rather than the game. Fixes offered: quick runs with fewer games while building, the full suite once at the end, parallel test runs (not set up yet)
- Nathan asked what other mechanics are missing: the list is in CLAUDE.md "Missing 4X mechanics". Claude's honest pushback: the biggest gap is the end of the game (Phase 3 isn't built), and nothing since the early-game fix has been played by a human. Recommended order: Nathan plays, then Phase 3 step 1, then zone of control and healing. Nathan hasn't chosen yet
- Open questions for Nathan (also in CLAUDE.md "Later"): should declaring war cost the Daughter's Favour; tribute by diplomacy without a war; a choice when finding a rift (sealing it changes Sköll)

## Part 2 (middle and late game), finished

- Nathan merged the Part 2 branch into main himself (with his concept art) before it was finished; the last commit on top fixed the stale tests and the docs
- The old "Phase 3: the Long Night" design was replaced by Nathan's Part 2 spec: 40 turns, Sköll returning stronger, ash, Sunna's requests and rising, four endings. Parked in CLAUDE.md "Later"
- Balance lessons from simulations: once mortal, Sköll died to AI cities ~90% of the time (now only an ATTACK can kill him; a city that holds just drives him back). He never devoured anyone until he hit cities twice as hard (CITY_DAMAGE 2.0). Sunna rose 92% because AIs' Favour climbed by itself (now feeding stops at 7 and the AIs pay for her requests): 51%
- Tests that read message text break when the text changes: four_test, balance_state and army_test counted Sköll's attacks by old messages; rift_timing_test expected him back the moment he was driven off (now he's away 3 turns)
- The memory list ("They remember") shows 2 lines per entry: keep remembered lines short and put the detail in the message

## Zone of control (2026-11-18)

- Nathan said "continue" without picking; read as the recommended next build, zone of control. Built in the cloud
- Pushback recorded: the backlog's wording ("a unit must stop when it moves next to an enemy") does nothing for armies, which have 1 move. So the classic Civ 1-3 rule was added too: from an enemy army's zone you can't step to another hex in an enemy zone. That is what stops armies walking past each other
- Effect is small (zoc_test: outposts lost 0.62 -> 0.53, fights 7.8 -> 6.7): it matters more once Nathan plays wars by hand

## Sunna, the contested sun (2026-11-22)

- Nathan's design (agreed 22 Nov), built in 4 steps, one commit and one 300-game midgame_test run each. Full numbers in CLAUDE.md "Sunna, the contested sun"
- Interpretations made while building (AIs keep no Trust toward each other): the Trust drain only applies when you hold her; for an AI holder, "another people recognises her" means its relationship with you (Trust 2+ or an oath); AIs at war with her holder march on that city first; "accepts your next oath or deal" covers an oath, open borders, a demand and peace
- Result: with every step in, a passive test player gets Dawn under 1% (target about 15%), and an active one (grants every request, keeps an oath; scratch test, 150 games) about 9%. The biggest single blocker for the active player is Sköll never attacking her city (10% of games). Tuning options were offered to Nathan with the PR
- Nathan picked the tuning: driving Sköll off near your city counts as holding. A player who chases her now reaches Dawn 15%; a passive one 3%. tests/active_sunna.gd measures the chasing player
- The first baseline run used the stale local main branch (79 commits behind origin/main): always worktree from origin/main. Also: don't edit game scripts while a test runs from the same folder; run measurements from a copy

## Full rifts (started 2026-11-22)

- Plan written 2026-11-18 (https://claude.ai/artifact/KeBmGLExp4SuRjLBjj27oZ). Nathan's answers on 22 Nov: rifts become permanent; the season runs on a fixed calendar for now; the creatures are "Rift Walkers" and kept simple (his words on the first design: "confusing, maybe too much"), so their only land effect is -1 Food per Walker on your land; then "yes" to starting now
- Step 1: the rifts moved out of skoll.gd into rifts.gd (class Rifts, GameState.rifts), since the season, Rift Walkers and travel will all use them, not only Sköll. No change in play: tests/seed_fingerprint.gd (12 seeded games, 428 turns) printed identical lines before and after
- Step 2: rifts are permanent. Placed once on turn 2, never rolled again when Sköll is driven back; a rift you found stays on your map. Since a faction can now park a unit on a known rift, he still comes through it: he steps out onto a free hex beside it and attacks that unit (otherwise a camped rift would make him skip it, and the player could choose who he hunts). Measured, 300 games each (midgame_test, passive player), before -> after: devoured 90 -> 104 (30% -> 35%), Sköll wins 1 -> 3, Dawn with you 10 -> 10, swallowed 0.09 -> 0.14 a game, his returns 2.66 -> 2.63, ash 26.5 -> 26.5. The devoured rise is within noise (about 1.3 standard errors) but worth watching: with fixed rifts he keeps coming out at the same distance from the same cities. His first hunt is unchanged by design (skoll_spawn_test: her protector 38% -> 41%)
- Step 3: the season on its calendar (turns 7-8, 14-15, 21-22, 28-29, 35-36), with messages and glowing rifts. Nothing happens in it yet, so no balance change. First goal-line text ("the rifts glow (2 turns left)") was cut off at 290 px: shortened to "The Root-tide is on: 2 turns left". String.capitalize() turns "the Root-tide" into "The Root Tide": use Rifts.season_title()
- Step 4: Rift Walkers, the simple version (rift_walker.gd; numbers at the top of rifts.gd). One crawls out of every rift when the season begins (at most 2 alive per rift), wanders within 3 hexes of it, never attacks first, blocks a hex, fights back, and costs 1 Food a turn to whoever's land it stands on. Claude's choices, to show Nathan: they STAY until killed (the other option: they go back when the season ends); never stand on a rift (so a Walker can't block Sköll's way in); Sköll goes round them; attacking one is never an act of war; AI armies attack one on their own land. First drawn in 3D as a figure built in code, because Claude missed that Nathan's brood model (assets/models/units/brood.glb) was already on main; he pointed it out ("The brood is tho") and the Walkers now use it. Search assets/ for a model before building a stand-in Measured (walker_test, a do-nothing player, 300 games): 10 come out a game, about 5-6 on the map at once, 2.8 killed; they cost you 3 Food a game and each AI 13 (AIs have outposts nearer the rifts). Balance, 300 games before -> after (midgame_test, passive player): devoured 104 -> 116 (35% -> 39%), Dawn with you 10 -> 10, Sköll wins 3 -> 0, his returns 2.63 -> 2.46; army_test (strong player, 200 games): devoured 28 -> 37, Dawn 5 -> 7, wolf slain 0 -> 1. Both "devoured" rises are about 1 standard error: probably a small real effect (Food lost, a hex blocked near cities), worth watching with step 2's rise

## Production queue (2026-11-22)

- Nathan picked it ("3 very important") from the list of what's left. Built as a standard 4X default without asking about details
- Choices made: the queue takes each turn's Industry income (after upkeep and tribute), not the store, so the store stays for diplomacy and Sunna's requests; buying at once stays 1 to 1 with no premium (a premium would change the whole economy and every AI); the AIs keep buying at once, so simulations are unchanged unless the player queues (identical seeded output on main and the branch); outposts aren't queued (they need a hex)
- Test lesson: a small event can cost population, which lowers supply below the armies you already have. queue_test first flagged that as "armies over supply"; it now only flags a NEW army built over supply

## Music (2026-12-03)

- Nathan's brief: an autoload MusicManager, two players crossfading on a "Music" bus, stingers on a "Stingers" bus, hooked to existing state only (no new game logic); missing hook points left as TODOs. His tracks are in assets/audio (from his after_ragnarok_audio.zip; the music skips a missing file, and music_test lists it)
- Choices made: the game has no signals, so MusicManager.follow(state) reads the state after every refresh and compares it with last time (wars, tributaries, devoured, Sköll in, Sunna risen/swallowed, wolf slain, game over). "Near the player's land" = Sköll loose and hunting your city, or within 3 hexes of your city or an outpost (NEAR_LAND). Every time he comes through a rift counts as "arriving" (roll_finale), so about 4 finales a game, mostly his returns
- Headless runs play nothing (MusicManager.silent): a stream still playing when Godot quits is reported as leaked ("ObjectDB instances leaked"), and a stop needs the audio thread to run once before quitting. The window's close request stops everything first
- main.gd can't name the autoload directly: --check-only doesn't load autoloads, so it looks it up at /root/MusicManager
## Game speeds and the island map (2026-12-03, GDD build step 2)

- Built overnight while Nathan slept, from the GDD (build order step 2). Read CLAUDE.md, NOTES.md and every GDD tab first
- Choices Claude made where the GDD left them open (to show Nathan): costs and recurring gaps scale x2 / x3 (PACE), beats x4 / x6 (like Civ's speeds); Short on the classic map keeps the prototype's calendar, only the island map follows the GDD beats; no root bridge across the top (Sköll's side); Sköll's first crossing hunts a random city (scent-weighted); 12 ruins on the bigger map; a real game starts on the island map at Short (Normal has too little to do until steps 3-4); the classic map stays as a Settings option and every test's default, so the old numbers can still be compared
- Bug learnt: the first root-path walk stepped to the neighbour nearest its target, and when another island stood in the way it could zig-zag forever, filling memory. It now never steps back over itself and gives up after COLS + ROWS hexes; checks_pass then rejects the map
- Test lesson: full-game loops that never await a frame must free() each main.tscn; queue_free() kept all 300 games in memory (fine on the small map, out of memory on the island map)
- Measurements are in CLAUDE.md "Game speeds and the island map"

## The meteor, the crater and the ward (2026-12-04, GDD build step 3)

Built while Nathan slept; the choices below were Claude's where the GDD leaves it open (ask Nathan to confirm):
- The ward throws Sköll back to HIS ISLAND (he crosses again 2 turns later), not into the void: the race for her keeps going and he stays a visible threat
- She hears each people once a turn: otherwise a ring of units gets many tries a turn and the first people there always wins
- AI scouts act as envoys (wait at the root's foot, cross when it lands); spare armies follow
- The crater and its ring are nobody's territory: an AI outpost beside her closed its borders and the player could never reach her
- Crater land: outposts allowed however far from your city, +2 Food, never ash (the GDD's "living land")
- The classic map keeps her choosing at the Landing (all the old balance was tuned on it)
- No Council at the crater yet (GDD Council 1 is a later step); crater and ward are made in code (no model)

Things learnt:
- Sköll's old way of hunting a rogue Sunna avoided water, so on the island map he could stand at a coast forever: at the crater he walks over any land, like his city hunt (go_to_crater)
- He was placed on her hex when he crossed (free_spot_near was used the wrong way round); crater_test checks no unit or Sköll ever stands on her
- An AI unit walking back to the root's foot after the root had landed wasted turns: the foot is only a target before roots_reach_centre
- Test traps: a ruins hex can't take an outpost, and a waiting pop-up stops building: answer pop-ups first; a win inside the racer's own move must be counted right after it moves, not after end_turn
- tests/active_sunna.gd added main.tscn without waiting a frame, so main's _ready (start_crossing) never ran: every AI's Favour stayed 0 and Sunna always chose the player at the Landing. Fixed (it calls start_crossing). Classic map with the fix: Dawn with you 20 of 300, devoured 15, Sköll wins 5 (the old "Dawn 15% for a chasing player" was measured with the bug; on the island map before this step it was 25 of 300)
- Unsolved: once, results changed when a classic GameState ran first in the same process (some state leaks between games); not found

## AI goals and personalities (2026-12-04, GDD build step 4)

Built from the GDD's Systems tab ("AI that wants things", the parts marked Decided); the "Proposed, Nathan to confirm" parts (AI-to-AI alliances and deals, counteroffers, fading memories, faking moods) are not built. Claude's choices where the GDD leaves it open (ask Nathan to confirm):
- The prototype's AI peoples keep their names (Japanese, Celtic, Greek) and get the GDD's leaders: Izanagi, Nuada, Ares, with the traits the GDD gives them. Trait numbers are Claude's
- Four goals: build up, win Sunna, conquer a people, befriend you. Re-thought every 5 turns (span) or when done. The goal itself is hidden; a rumour says what it set out to do (not for building up, which isn't news)
- Every war an AI starts comes after a warning of 2 turns (Izanagi, patient, 3), then 50% a turn: never a war out of nowhere. The GDD's "rare, not never" betrayal without warning is under the PROPOSED "facts stay, feelings fade" list, so it isn't built
- Opinion is Trust x 10 on screen (bar and mood word), Trust underneath unchanged. Messages at every 25-marker crossed, never twice at the same marker in a row. The "Trust +1" in messages stays for now
- Nathan's 4 Dec rule kept: an ally only sets out against you when its Trust is below 0 (or it starves)
- Fair play only for Sunna in the open (what the GDD names); the AIs' other knowledge (army sizes, Industry for deals) is as before

Things learnt:
- The first goal scores had Nuada (honourable) set on conquest half the time, because the army lead counted the same for every leader: the lead now counts through aggression (aggression x (3 + 0.3 x lead)), less honour
- The mood messages first measured "25 from the last message" in a world where opinion moves in steps of 10, so +50 never spoke after +30. Now: any marker other than the last one spoken at
- A devoted leader who grants every request and asks you for an oath (recognition) makes Sunna rise: Izanagi's Dawn went up a lot (numbers in CLAUDE.md)

## Sunna's Court (2026-12-05, GDD build step 5)

Nathan said "go" after step 4 (AI goals). Built on the same branch as step 4 (PR 33), because this thread may only push there.
Claude's choices (the GDD gives the shape, not the numbers):
- Gift costs Gold (a sink now that Gold exists) and is capped at 7 like feeding, so gifts alone never make her rise
- Whisper needs a real deed she hasn't heard; "she sees everything her protector does" makes deeds done in front of her already known. A lie is a 35% gamble that the target always hears about
- Petition is a free blessing (+4 Food, +4 Industry) at Favour 6+, every 8 turns: a reward for being warm with her. At every 6 turns with AIs asking half the time it was 13 petitions a game (spam, and a free AI economy): AIs now ask 25% of the time unless they hold her
- Her Voice answers a refused request; the Shieldbearer earns Favour for fighting Sköll. Her Voice is the second-most-trusted people, so the Voice and the trial's rival are often the same: courting builds toward her trial
- Her trial: 3 turns, one of three costs (Industry, Food, Gold); met: protector +1, rival -2; failed: she goes to the rival. Below 6 she simply leaves. At most one every 5 turns
- Plots, context-triggered requests and coloured rumours are not built (GDD lists them; each is a step of its own)
Things learnt:
- A trial must lapse the moment she is no longer with that people (rose, walked out, swallowed, traded): the first full run found trials left open after she rose (Court.tidy at the end of the turn)
- The Sunna-chasing test player that ignores the court fell from 37 to 11 Dawns in 300: the AIs court her away. With the court used (meet trials, petition, whisper, gift) it gets 29. A player who doesn't court will lose her; that is the design, but it needs Nathan's feel

## Ideas parked (see CLAUDE.md "Later")

Faction names, the Daughter's name, Crossing text, small-event and ruin text, a choice when you find a rift (e.g. seal it: changes Sköll, ask first), AIs using fog of war to chase a rogue Daughter, AI landing choice, AI-to-AI diplomacy and trading, combat defence bonus, paying an AI to join your war, mini-games, full rifts (Doom-creatures, seasons, underground travel). The old Long Night design (chain, rogues, warbands) is parked in CLAUDE.md "Later".

## Broods in the game text (23 Nov)

Nathan's lore: the broods (his brood.glb model) are Yggdrasil's rogue army; a skeleton horde rises from the dead near a rift (a different creature, not built). Every message and tooltip now says "brood" instead of "Rift Walker" (rifts.gd, game_state.gd, main.gd); code names (RiftWalker, walkers_*) are unchanged to keep the change small. walker_test and walker_screenshot pass; 0 editor warnings.

## Skeleton hordes (23 Nov)

Nathan: "The skeleton horde that spawns is from dead near rift", and "Models should already be created". No skeleton model is in any branch (checked every .glb/.gltf/.fbx/.blend/.obj in all 27 branches and the uploads); the only skeleton art is concept art (chaos_warbands_concepts.png's undead warrior, the Frostbound Ossuary). So the 3D figure is a placeholder (warrior.glb painted bone) behind one constant, view_3d.HORDE_MODEL.
Rules (Claude's defaults, like the broods): every death in a fight goes through GameState.unit_died, which remembers the hex (Rifts.fallen); at the end of the turn each one within HORDE_RANGE 2 of a rift raises a horde there (or next to it), at most 2 per rift; Strength 2, 6 HP, no healing; otherwise the brood rules. RiftWalker gained a kind, and strength/max_hp are per creature now.
Measured (full suite, 300 games): about 2 hordes rise a game, 0.7 still out on turn 40, no impossible states in any test. Passive player (midgame_test) devoured 116 -> 102, Dawn with you 10 -> 5 of 300; strong player (army_test, 200 games) devoured 37 -> 41. All within noise of the brood numbers.
## Japanese models (3 Dec 2026)

- Nathan made GPT concepts; Claude ran them through Meshy's API (image to 3D, latest model; the units rigged by Meshy with its Idle and Casual_Walk clips, renamed idle and walk). Cost 142 credits: 30 per model, 5 per rig, 3 per clip
- Cleanup: textures shrunk to 1024 px, ICC profiles stripped, the city scaled to the 0.98 hex with its base at y = 0, the outpost decimated to 15k triangles
- The archer is the Japanese scout for now; the real scout's concept needs its scarf fixed first (Meshy fuses flying cloth into lumps)


## Visual style pass (4 Dec)

- Brief (coordinator, Nathan said go): lighting and post-processing plus one shared palette/material style so the Meshy models and the Blender tile kit look like one game, keeping ash readable.
- Found: the project was on GL Compatibility, which has no SDFGI/SSAO/SSIL, and its glow turned every multiply overlay (fog memory, territory tints) black. Nathan picked Forward+ (decision card). Compatibility still works: setup_environment only turns glow/SSAO/SSIL on in Forward+.
- Bug learnt: in Forward+ a BLEND_MODE_MUL overlay multiplies in linear light, so a 0.4 tint darkens like 0.13; tint_overlay now passes tint.linear_to_srgb() there.
- Tried AgX first: it pushed greens to olive-yellow and made ashen land and living land too alike. ACES (as before) kept them apart.
- Meshy materials come with metallic 1.0 and a metal map; Palette makes nothing metal.

## Performance pass (5 Dec)

- Brief (coordinator after Nathan's "we probably also need to consider optimising"): measure, cut the cost, keep the look. tests/perf3d_bench.gd: island map, turn 16, whole map shown, 1920x1080, three camera views
- Found (before): 16.7M triangles on screen and 14.7M more in the shadow pass at the whole-map view; 934 MB of textures. Causes, biggest first: each forest tile drew 12-20 trees of 5,000 triangles each (more than all the rest of the map), with no LODs; split_tufts rebuilt tile meshes through surface_get_arrays, which dropped their LODs and shadow mesh; 125 model textures imported lossless (uncompressed in video memory); Meshy boulders 5,400 triangles each; the sun's shadow map always covered 45 units, so close up it still drew the whole map into it
- Fixed: tools/optimise_models.py (trees 700 triangles, joined per tile; boulders 900); split_tufts keeps LODs; VRAM compression; shadow reach follows the camera; Settings > Graphics and Anti-aliasing (graphics.gd)
- After (High): whole map 4.4M triangles (+3.9M shadow), default view 2.8M (+4.5M), city view 0.6M (+3.1M); textures 317 MB (376 with Nathan's boot splash and main merged). Before/after screenshots of the tiles looked the same
- Anti-aliasing: Nathan's project.godot had MSAA 2D, MSAA 3D, FXAA and TAA all on; now MSAA 3D 2x only (in project.godot and as the in-game default). xr/shaders/enabled was on (compiles XR shader variants for nothing): off. import/blender/enabled=false restored (it had been dropped; a .blend sits in concept_art)
- Tried and dropped: Low drawing the 3D scene at 75% with AMD FSR 1 (a fine grid pattern over land and water) and a 2048 shadow map on Low (shadow acne stripes)
- Frame times from the cloud mean nothing (lavapipe draws on the CPU, seconds a frame); the counts are what to compare. On lavapipe Low took about half of High's GPU time
