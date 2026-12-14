# Collector

## Unreleased

- New addon. Adds to Forever's Account Collections window:
  - **Appearances:** uncollected appearances are listed again, greyed out, with a Collected / Not Collected choice back in the Filter menu.
  - **Where to get it:** the source of each mount (on its page), pet (pet card tooltip), toy and appearance (tooltips): the vendor, quest, creature, object or profession, with its zone. Researched sources for the mounts, pets and toys the game data doesn't cover (class mounts, Forever's racial mounts, shop and Legacy rewards, holiday pets); ones with no known source in Forever say so, and mounts Forever's client doesn't have yet are hidden with the other unobtainable ones.
  - **Mounts, Pets, Toys:** uncollected ones are listed too (Forever turns that off), and the Filter menus keep only the filters that work in Forever.
  - **Sort order** for Mounts and Pets (Settings > Sorting): name A to Z or Z to A, most recently collected first, or by family (mounts grouped as rams, sabers, raptors, wolves...; pets by family); collected first, missing first, or both mixed. Favorites stay at the top.
  - **Grid view** for Mounts and Pets (the List / Grid buttons beside the count, or Settings > "Show Mounts and Pets as a grid"): icons instead of the list, with the same filters, chips and search. Click to select, right-click for the mount or pet menu (or the wishlist for ones you haven't collected), drag to your action bars, Shift-click to link; the tooltip shows where to get it.
  - **Toys:** uncollected toys are added to the grid after yours, greyed out, with search and paging (Forever's client hides them).
  - **Armor type menu** on Appearances' armor slots, where the weapon type menu is on weapon slots: show only Cloth, Leather, Mail or Plate (the types the picked class can wear).
  - **Counts:** every tab shows "Collected: X / total", Appearances included. On Appearances, a bar under each slot button shows how much of that slot you have, with the numbers (and each weapon type) in its tooltip; both follow the class picked in the class menu.
  - **Overview tab** (top): an introduction and a box per collection with your progress; click one to open it.
  - **Settings tab** (bottom): a category list on the left (General, Lists, Display, Appearances, Checklists, Tooltips & Alerts) with each category's settings on the right: what the window opens on, what the lists include, grid or list, the Filter buttons, uncollected appearances, the slot progress bars, the Checklists options, tooltips and alerts.
  - **Filter chips** under the search box. Mounts: "Usable only" and "My faction". Pets: a chip per pet family; click one to list only that family. Forever files nearly every pet as a Critter, so Collector uses each pet's proper family (retail's, or a best match for pets only Forever has), and families with no pets get no chip. A chip's tooltip counts the pets listed with your current filters and search; chips with none are dimmed. The Flying family is labelled Birds.
  - **All / Collected / Missing** buttons in the window's title bar switch the tab you're on in one click, and replace the Filter buttons (a setting brings those back).
  - **Search by source:** the Mounts, Pets and Toys search boxes also find things by where they come from: a vendor, creature, zone or quest name, a profession, or Vendor, Drop, Quest, Crafted.
  - **Wishlist:** star the mounts and pets you're after (top right of the selected one), or right-click a missing toy. The Wishlist tab lists them with where to get each; collecting one takes it off. The Mounts "Wishlist" chip lists only wishlisted mounts.
  - **Waypoints:** the map icon on a mount, pet, wishlist or zone entry (Alt-click on a toy) sets a waypoint to its vendor, quest giver or creature: TomTom's if you have it, the game's map pin if not.
  - **Hide unobtainable:** mounts, pets and toys Forever hasn't made obtainable yet are left out of the lists and counts (a setting shows them).
  - **Checklists tab:** what's left to collect, eight ways, picked from a dropdown at the top:
    - **Zones:** each zone's mounts, pets, toys and appearance items, opening on the zone you're in.
    - **Dungeons & Raids:** every dungeon and raid open in game, with what each boss drops (from AtlasLoot Forever's loot tables), Forever's new dungeons and raids included. Instances not open yet (Molten Core, Zul'Gurub, Karazhan Crypts...) are left out.
  - **Boss drops in tooltips:** "Drop: Rhahk'Zor (Deadmines)" for dungeon and raid loot, Forever's new items included.
    - **Reputation:** what each faction offers, by standing (Timbermaw Hold, Cenarion Circle, Kirin Tor and more).
    - **Crafted:** what each profession makes.
    - **World Events:** holiday and event rewards, from the Darkmoon Faire to the Feast of Winter Veil.
    - **PvP:** honor and battleground rewards, and Forever's PvP armor, weapons and mounts (your faction's only).
    - **World Drops:** world epics and about 2,500 bind-on-equip items that no boss, vendor, quest, recipe, reputation, event or PvP list accounts for, by armor type. Items dropped mostly in one dungeon or zone are listed there instead.
- Tooltips list dungeon trash drops as "Trash mobs (Dungeon)" rather than the few mobs seen dropping them; loot from random treasure chests no longer counts toward the dungeon or zone the chest is in.
- `/collector probe` asks the server which items Forever really has; the addon's data is built from its answers.
    - **Sets:** armor sets (Forever's Tier 1, dungeon sets, others), each with its pieces.
  - **Source lines** name the dungeon or raid a drop comes from, and the reputation an item needs ("Requires: Honored with The Defilers").
  - **Statistics tab:** your collection by where things come from, overall totals, the zones with the most left to collect, and what you collected most recently.
  - **Alerts:** a popup with your new total when you collect a mount, pet or toy (appearances optional).
  - **Item tooltips** everywhere say whether the mount, pet, toy or appearance is collected.
  - `/collector` shows how many of each you have collected.
