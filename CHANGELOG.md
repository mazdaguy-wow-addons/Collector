# Collector

## 1.5.4

- Fix: Drop sources updated from QuestieDB 1.1.20 and AtlasLoot 1.8.6: 15 more appearance items now show where they drop, 28 creatures that had no name now show it, and more creatures and map positions are corrected.

## 1.5.3

- Fix: Drop sources updated from QuestieDB 1.1.19 and AtlasLoot: 72 more appearance items now show where they drop, more creatures are listed for others, and several creatures' names and map positions are corrected.

## 1.5.2

- Fix: Drop sources updated from AtlasLoot: Valiant's Waistguard no longer shows the Ancient of Decay as a drop (Pix Xizzix in Stranglethorn Vale sells it), and one Barrow Deeps drop moved from Sonya Darkhallow to Umbrinoth.

## 1.5.1

- Fix: Drop sources updated from AtlasLoot: 4 Barrow Deeps items listed under an unknown boss now name Umbrinoth, and one more Umbrinoth drop is listed.

## 1.5.0

- The Appearances tab now also shows about 3,100 looks that Forever's tab leaves out, though their items are in the game (like Avenger's Armor from Razorfen Kraul and the Bow of Searing Arrows world drop). They're tiles like any other missing look, in their slot, found by the search and sorted with the rest. Their tooltip names the item, says where it comes from, and notes "Not in the Appearances tab". Shift-click links the item, ctrl-click tries it on, and right-click adds it to your wishlist.
- The Checklists list those items too, with the same note.
- Fix: Forever build 1.60.1.71619: Warleader's Leggings and another item it released now count in Appearances, and a few Barrow Deeps drops moved to the boss AtlasLoot now names. Umbrinoth's new drops are listed too, with the Appearances tab note.
- Fix: 260 appearances the Appearances tab lists only under other classes (class sets, maces, wands and more) were missing from the Checklists. They're back, without the note.
- Fix: The list of other items that share an appearance names 368 more of them, and leaves out 3 more that aren't in the game.
- Fix: The Shadowsong Prowler and Mossmane Groverunner (renamed from the Gray Warden Saber and Gray Druid Moose) sort with the cats and the elk and moose again.

## 1.4.2

- Fix: The filters, search, sorting and wishlist on Mounts and Pets work in combat again.
- Fix: Opening the Mounts tab in combat could still show "Collector has been blocked".
- Fix: Drop sources updated from AtlasLoot: 13 Barrow Deeps items now name the boss that drops them, and one moved from Sonya Darkhallow to Del'lynar Songwood.
- Fix: Drop sources updated from QuestieDB 1.1.16 and AtlasLoot: 186 more appearance items now show where they drop, and the Gift of Cenarius toy shows the creatures that drop it instead of "No known source".

## 1.4.1

- Fix: Clicking a mount the Mount Journal hides (like the Venomhide Ravasaur) could select another mount and jump the list to it.

## 1.4.0

- **The other faction's mounts the Mount Journal leaves out now show** with "My faction" off: the game hides some faction mounts from the journal entirely (the Venomhide Ravasaur for the Alliance; the Winterspring Frostsaber and Stormpike Battle Charger for the Horde). Collector adds them, with their sources, and counts them in the totals.
- Fix: Opening Mounts, Pets or Toys in combat could get Collector's changes blocked by the game ("AddOn tried to call the protected function"). In combat the lists now stay as Blizzard shows them, and Collector catches up when combat ends.
- Fix: The Gray Druid Moose Mount now shows in the Mounts list, along with 12 appearances Forever released in its latest hotfix and patch (build 1.60.1.71542).
- Fix: Grid view's scroll bar on Mounts and Pets now matches the list view's.
- Fix: Drop sources updated from AtlasLoot 1.7.4: six more items now credited to Umbrinoth in the Barrow Deeps.

## 1.3.0

- **The mount speed chip is now "All | 40 | 60"**: All lists every mount (the default), 40 only normal-speed ones, 60 only fast ones. One side is always lit.
- Fix: An error drawing the Black Wolf's row in the Mounts list (it showed as another mount).
- Fix: Drop sources updated from AtlasLoot 1.7.2: more raid loot now named by boss, and the Barrow Deeps bosses (Del'lynar Songwood, Ravus and Darlissa, Sonya Darkhallow, Umbrinoth).

## 1.2.0

- **New "40 | 60" chip on the Mounts tab**, for mount speed: light 40 to list only normal-speed mounts (Apprentice Riding), 60 for only the fast ones (Journeyman Riding), owned or not; click the lit side again to list both. Class mounts go by their speed (Felsteed and Warhorse 40, Dreadsteed and Charger 60).
- **"Usable only" now means your class only**: it hides other classes' mounts (the warlock and paladin mounts) and no longer hides the other faction's; "My faction" alone does that. The Wishlist chip is now a star, to fit the row.
- Fix: Mounts and pets whose only source is content Forever hasn't opened (the Qiraji Battle Tanks, Zul'Gurub's mounts) or that have no known source are hidden with "Hide unobtainable", and say "Not obtainable in Forever yet".
- Fix: Sorting mounts by family puts the Stormpike Battle Charger with the rams, not the horses.

## 1.1.0

- **Mounts the game hides until learned now show in the Mounts tab.** Forever keeps some mounts out of the Mount Journal until you learn them, even once they're for sale: the Gray Warden Saber (Exalted with the Watchers, Nelanna Keeneye outside Barrow Deeps, Winterspring) was missing from the list. Collector now lists these while you're missing them, greyed like other missing mounts, with their source and wishlist star, in the list and the grid, and counts them in the totals. Only mounts you can get now in released content show (not Zul'Gurub's, for example); the others appear when their content opens.
- Fix: Items Forever adds by hotfix now count as in the game, and about 950 more items in the Appearances tab have names.

## 1.0.2

- Fix: Drop sources updated from QuestieDB 1.1.15 (Onyxia's Lair and more).

## 1.0.1

- Fix: Drop sources updated from AtlasLoot 1.7.0 (more Hyjal dungeon items now name their boss).
- Fix: Items AtlasLoot hasn't placed yet say "Unknown boss" instead of AtlasLoot's placeholder heading.

## 1.0.0

- New addon. Adds to Forever's Account Collections window:
  - **Everything listed:** uncollected mounts, pets, toys and appearances are listed again, greyed out (Forever hides them), and the Filter menus keep only the filters that work in Forever. Toys you don't have are added after yours, with search and paging.
  - **Where to get it:** the source of each mount (on its page), pet (pet card), toy and appearance (tooltips): the vendor, quest, creature, object, dungeon boss or profession, with its zone, the reputation it needs, and the PvP or world event list it's on. Dungeon trash drops say "Trash mobs (Dungeon)"; random treasure chest loot doesn't count toward the place the chest is in. Researched sources cover what the game data doesn't (class mounts, Forever's racial mounts, shop and Legacy rewards, holiday pets).
  - **Hide unobtainable:** mounts, pets and toys Forever hasn't made obtainable yet are left out of the lists and counts (a setting shows them).
  - **Appearances:**
    - Every item sharing a look is listed in its tooltip, collected looks included (the game lists them only for missing ones, and skips some).
    - Items the game can't name (its client has no data for them, like Assassin's Blade) get their names in tooltips, the sort, the Checklists and the search.
    - An **armor type menu** on armor slots, beside where the weapon type menu is on weapon slots: only Cloth, Leather, Mail or Plate.
    - A bar under each slot button shows how much of that slot you have.
  - **Counts:** every tab shows "Collected: X / total", following the class picked in the class menu on Appearances.
  - **Grid view** for Mounts and Pets (the List / Grid buttons beside the count): icons instead of the list, with the same filters and search. Click to select, right-click for the menu, drag to your action bars, Shift-click to link.
  - **Sort order** for Mounts, Pets, Appearances and the Checklists (Settings > Sorting): name A to Z or Z to A, most recently collected first, or by family (mounts grouped as rams, sabers, raptors, wolves...; pets by family); collected first, missing first, or mixed. Favorites stay at the top.
  - **Filter chips** under the search box. Mounts: "Usable only", "My faction" and "Wishlist". Pets: one per family, using each pet's proper family (Forever files nearly every pet as a Critter).
  - **All / Collected / Missing** buttons in the title bar switch the tab you're on in one click.
  - **Search by source:** the Mounts, Pets and Toys search boxes also find things by where they come from: a vendor, creature, zone or quest name, a profession, or Vendor, Drop, Quest, Crafted.
  - **Wishlist:** star what you're after: mounts and pets (top right of the selected one), toys and missing appearances (right-click), or anything on a Checklists row. The Wishlist tab lists them with where to get each; collecting one takes it off.
  - **Waypoints:** the map icon on a mount, pet, wishlist or checklist entry sets a waypoint to its vendor, quest giver or creature: TomTom's if you have it, the game's map pin if not.
  - **Checklists tab:** what's left to collect, eight ways: Zones (opening on the zone you're in), Dungeons & Raids (by boss, from AtlasLoot Forever's loot tables; only instances open in game), Reputation (by standing), Crafted, World Events, PvP, World Drops (world epics and bind-on-equip items with no other source, by armor type) and Sets. Only appearances the Appearances tab has are listed, and a look you have from another item counts as collected.
  - **Overview tab:** your progress in each collection; click one to open it.
  - **Statistics tab:** your collection by where things come from, totals, the zones with the most left to collect, and what you collected most recently.
  - **Settings tab** (or `/collector`): General, Lists, Display, Sorting, Appearances, Checklists, Tooltips & Alerts.
  - **Alerts:** a popup with your new total when you collect a mount, pet or toy (appearances optional).
  - **Item tooltips** everywhere say whether the mount, pet, toy or appearance is collected.
  - **New version notice:** players with Collector in your guild and groups share their version; when one has a newer one, a line in chat says so.
