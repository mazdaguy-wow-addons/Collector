"""Loads Data.lua and Sources.lua in Lua 5.1 (lupa) with stand-ins for the game API, then checks the
source lines for a few known items and that Collector.lua parses.

Usage: python -I run_tests.py <dir with lupa installed> <addon dir>
"""
import os, re, sys
sys.path.insert(0, sys.argv[1])
from lupa import lua51

addon = sys.argv[2]
lua = lua51.LuaRuntime(unpack_returned_tuples=True)
failures = 0
lua.execute('''
format = string.format
function tContains(t, v) for _, x in ipairs(t) do if x == v then return true end end return false end
local maps = { [1429] = "Elwynn Forest", [1434] = "Stranglethorn Vale", [1453] = "Stormwind City", [1455] = "Ironforge" }
C_Map = { GetMapInfo = function(id) return maps[id] and { name = maps[id] } or { name = "Map" .. id } end }
C_Item = { GetItemNameByID = function() return nil end }
ns = {}
CollectorDB = { searchSources = true, hideUnobtainable = true }
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function CreateFrame() return { RegisterEvent = function() end, SetScript = function() end } end
FIRST_TRANSMOG_COLLECTION_WEAPON_TYPE = 12
''')
def load(name):
    src = open(os.path.join(addon, name), encoding='utf-8').read()
    return lua.eval('function(src, name) local chunk, err = loadstring(src, "@" .. name); if not chunk then error(err) end; return chunk end')(src, name)
for name in ('Data.lua', 'Sources.lua', 'Lookup.lua', 'Waypoints.lua'):
    load(name)('Collector', lua.globals().ns)
# every file the TOC loads must at least compile in Lua 5.1
for line in open(os.path.join(addon, 'Collector.toc'), encoding='utf-8'):
    name = line.strip()
    if name.endswith('.lua'):
        try:
            load(name)
        except Exception as e:
            failures += 1
            print('FAIL', name, 'does not compile:', e)

ns = lua.globals().ns
def text(items):
    t = ns.SourceText(lua.table_from(items))
    return t.replace('|cFFFFD200', '').replace('|r', '').split('|n') if t else None

def check(label, items, must):
    global failures
    got = text(items)
    ok = got is not None and all(any(m in line for line in got) for m in must)
    failures += not ok
    print(('ok  ' if ok else 'FAIL'), label, got)

def items(t): return list(t.values()) if t else []
check('Swift Razzashi Raptor (mount 110)', items(ns.mountItems[110]), ['Drop: Bloodlord Mandokir'])
check('Swift Frostsaber (mount 87)', items(ns.mountItems[87]), ['Vendor:'])
check('Spectral Bear (mount 3085, hand-written)', items(ns.mountItems[3085]), ['Source: Legacy reward at 55 Legacy Points'])
t = ns.SourceText(lua.table_from(items(ns.mountItems[2864])), ns.mountNotes[2864])
ok = t is not None and 'Not confirmed' in t
failures += not ok
print('ok  ' if ok else 'FAIL', 'Golden Sabercat (mount 2864, no released item)', t)
check('Siamese cat (pet 40)', items(ns.petItems[40]), ['Vendor:'])
check('World drop with many droppers', [next(i for i, s in ns.sources.items() if s['d'] and len(s['d']) > 10)], ['creatures', 'Zones:'])
check('Crafted appearance', [next(i for i, s in ns.sources.items() if s['p'])], ['Crafted:'])

# Round 2: places (waypoints), search by source, unobtainable
def places(kind, id):
    return [(p.what, p.label, p.map, p.x is not None) for p in ns.EntryPlaces(kind, id).values()]
def expect(label, ok, got=''):
    global failures
    failures += not ok
    print('ok  ' if ok else 'FAIL', label, got)
pl = places('mounts', 87)
expect('Swift Frostsaber has a vendor with a map position', any(w == 'Vendor' and has for w, _, _, has in pl), pl[:3])
pl = places('mounts', 110)
expect('Swift Razzashi Raptor: Zul\'Gurub isn\'t open, so no place', len(pl) == 0, pl[:3])
expect('Search "mandokir" finds the Razzashi Raptor by source', ns.MatchesSearch('mandokir', 'Swift Razzashi Raptor', 'mounts', 110))
expect('Search "raptor" finds it by name', ns.MatchesSearch('raptor', 'Swift Razzashi Raptor', 'mounts', 110))
expect('Search "lelanai" does not find it', not ns.MatchesSearch('lelanai', 'Swift Razzashi Raptor', 'mounts', 110))
expect('Search "vendor" finds the Swift Frostsaber', ns.MatchesSearch('vendor', 'Swift Frostsaber', 'mounts', 87))
lua.execute('CollectorDB.searchSources = false')
expect('With source search off, "mandokir" finds nothing', not ns.MatchesSearch('mandokir', 'Swift Razzashi Raptor', 'mounts', 110))
lua.execute('CollectorDB.searchSources = true')
regal = next(m for m, its in ns.mountItems.items() if 269682 in list(its.values()))
expect('Regal Galestrider (mount %d) is unobtainable' % regal, ns.IsUnobtainable('mounts', regal))
expect('Swift Frostsaber is obtainable', not ns.IsUnobtainable('mounts', 87))
expect('Golden Sabercat (only an unreleased item teaches it) is unobtainable', ns.IsUnobtainable('mounts', 2864))
expect('A mount with no known item at all is not called unobtainable', not ns.IsUnobtainable('mounts', 999999))
expect('Search "unobtainable" finds the Regal Galestrider', ns.MatchesSearch('unobtainable', 'Regal Galestrider', 'mounts', regal))

# Appearances per class: the game's chest count (all armor types) minus what the class can't wear.
lua.execute(r"""
classFilter = 3
ownedSources = {}
C_TransmogCollection = {
  GetClassFilter = function() return classFilter end,
  GetCategoryInfo = function(c) if c == 15 then return nil end return c >= 12 and "Weapon" or nil, c >= 12 end,
  GetCategoryCollectedCount = function(c) return 104 end,
  GetCategoryTotal = function(c) return 480 end,
  PlayerHasTransmogItemModifiedAppearance = function(id) return ownedSources[id] == true end,
}
function countsFor(class, category) classFilter = class; ns.ForgetAppearanceCounts(); return ns.AppearanceCategoryCounts(category) end
function plateIn(category)
  local flat, n, first = ns.armorVisuals[category], 0, nil
  local i = 1
  while i <= #flat do
    if flat[i + 1] == 4 then n = n + 1; first = first or flat[i + 3] end
    i = i + 3 + flat[i + 2]
  end
  return n, first
end
""")
plate, first_source = lua.eval('plateIn(4)')
have, total = lua.eval('countsFor(1, 4)')
expect('Warrior: chest count is the game\'s own (480)', (have, total) == (104, 480), (have, total))
have, total = lua.eval('countsFor(3, 4)')
expect('Hunter: chest count leaves out the %d plate chests' % plate, total == 480 - plate and have == 104, (have, total))
lua.execute('ownedSources[%d] = true' % first_source)
have, total = lua.eval('countsFor(3, 4)')
expect('Hunter: a collected plate chest is taken off "collected" too', total == 480 - plate and have == 103, (have, total))
have, total = lua.eval('countsFor(8, 4)')
expect('Mage: chest count is cloth (and typeless) only', total < 480 - plate, (have, total))
expect('Hunter: a weapon type it can\'t use is not counted', lua.eval('countsFor(3, 15)') is None)
expect('Hunter: a weapon type it can use is counted', lua.eval('countsFor(3, 13)') == (104, 480))

# Toys grid: own 2 toys; the game lists only those. Collector should add the released, uncollected
# toys after them, sorted by name, and page the grid.
lua.execute(r"""
local function region()
  local r = {}
  setmetatable(r, { __index = function(t, k) return function(self, ...) if k == "Show" then self.shown = true elseif k == "Hide" then self.shown = false elseif k == "SetText" then self.text = ... elseif k == "SetFormattedText" then self.text = string.format(...) elseif k == "GetFrameLevel" then return 1 end end end })
  return r
end
created = {}
function CreateFrame() local f = region(); created[#created + 1] = f; f.CreateTexture = function() return region() end; f.CreateFontString = function() return region() end; return f end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function hooksecurefunc(name, fn) local orig = _G[name]; _G[name] = function(...) orig(...); fn(...) end end
GameTooltip = { GetOwner = function() end }
Item = { CreateFromItemID = function() return { ContinueOnItemLoad = function() end } end }
C_Item.GetItemIconByID = function() return 1 end
owned = { [276896] = true, [280740] = true }
local order = { 276896, 280740 }
local nameOf = function(id) return "Toy " .. id end
uncollectedShown = true
C_ToyBox = {
  GetUncollectedShown = function() return uncollectedShown end,
  GetNumFilteredToys = function() return #order end,
  GetToyFromIndex = function(i) return order[i] or -1 end,
  GetToyInfo = function(id) if id == 288185 then return nil end return id, nameOf(id), 1 end,
}
function PlayerHasToy(id) return owned[id] == true end
local page = 1
COLLECTION_PAGE_NUMBER = "Page %d/%d"
C_Timer = C_Timer or { After = function() end }
geterrorhandler = geterrorhandler or function() return function(e) error(e, 0) end end
SOUNDKIT = SOUNDKIT or {}
PlaySound = PlaySound or function() end
ToyBox = { searchString = "", IsShown = function() return true end, iconsFrame = {}, HookScript = function() end,
  PagingFrame = { GetCurrentPage = function() return page end,
    -- Collector must not write Blizzard's pages (using a toy would be blocked)
    SetMaxPages = function() error("Collector set the Toy Box's pages") end,
    SetCurrentPage = function() error("Collector set the Toy Box's page") end,
    PrevPageButton = region(), NextPageButton = region(), PageText = region() } }
for i = 1, 18 do ToyBox.iconsFrame["spellButton" .. i] = region() end
function ToyBox_UpdatePages() end
function ToyBox_UpdateButtons() end
-- Blizzard redraws; the number of pages is in the page text ("Page 1/N")
function toyState() ToyBox_UpdatePages(); ToyBox_UpdateButtons(); return tonumber(ToyBox.PagingFrame.PageText.text:match("/(%d+)")) end
function shownToys()
  local out = {}
  for _, b in ipairs(created) do if b.shown == true and b.itemID then out[#out + 1] = b.itemID end end
  return out
end
function setPage(p) page = p end
""")
load('Toys.lua')('Collector', ns)
lua.execute('ns.HookToyGrid()')
pages = lua.eval('toyState()')
released_uncollected = [t for t in ns.toys.values() if not ns.unreleased[t] and t not in (276896, 280740, 288185)]
shown = [b.itemID for b in lua.globals().created.values() if b.shown is True]
expected = sorted(released_uncollected)  # stand-in names are "Toy <id>", so name order is id order as text
expected.sort(key=lambda i: 'Toy %d' % i)
expected = expected[:16]  # page 1: slots 3-18
ok = shown == expected
failures += not ok
print('ok  ' if ok else 'FAIL', f'Toys: slots 3-{2 + len(shown)} show the uncollected toys in name order, no unreleased ones', shown if not ok else '')
check_ok = pages == 1 + (2 + len(released_uncollected) - 1) // 18
failures += not check_ok
print('ok  ' if check_ok else 'FAIL', f'Toys: {2 + len(released_uncollected)} on the grid -> {pages} page(s)')
# Collector's own pages after Blizzard's last: the next 18, then back
lua.execute('ns.TurnToysPage(1)')
page2 = list(lua.eval('shownToys()').values())
ok = page2 == [t for t in sorted(released_uncollected, key=lambda i: 'Toy %d' % i)[16:34]] \
    and lua.eval('ToyBox.PagingFrame.PageText.text') == 'Page 2/%d' % pages \
    and lua.eval('ToyBox.iconsFrame.spellButton1.SetAlpha') is not None
failures += not ok
print('ok  ' if ok else 'FAIL', 'Toys: page 2 is Collector\'s, with the next 18', page2[:3], lua.eval('ToyBox.PagingFrame.PageText.text'))
lua.execute('ns.TurnToysPage(-1)')
back = lua.eval('ToyBox.PagingFrame.PageText.text')
failures += back != 'Page 1/%d' % pages
print('ok  ' if back == 'Page 1/%d' % pages else 'FAIL', 'Toys: back to Blizzard\'s page', back)
# "Missing" in the title bar: only Collector's pages, from the first uncollected toy
lua.execute('ns.SetToysMissingOnly(true)')
missing_first = list(lua.eval('shownToys()').values())
lua.execute('ns.SetToysMissingOnly(false)')
ok = sorted(missing_first) == sorted(sorted(released_uncollected, key=lambda i: 'Toy %d' % i)[:18])
failures += not ok
print('ok  ' if ok else 'FAIL', 'Toys: Missing shows only uncollected toys, 18 a page', missing_first[:3])
lua.execute('uncollectedShown = false')
pages_off = lua.eval('toyState()')
failures += pages_off != 1
print('ok  ' if pages_off == 1 else 'FAIL', f'Toys: Not Collected off -> {pages_off} page')
lua.execute('uncollectedShown = true; ToyBox.searchString = "Toy 2212"')
pages_search = lua.eval('toyState()')
failures += pages_search != 1
print('ok  ' if pages_search == 1 else 'FAIL', 'Toys: search narrows the added toys')
# Appearances keep one order whatever the filter: collected first, then ties broken by visual ID.
order_all = lua.eval("""function()
  local list = {}
  for i = 1, 40 do list[i] = { visualID = i, isCollected = (i % 3 == 0), isUsable = true, uiOrder = (i % 7 == 0) and 5 or 0 } end
  local function sorted(filter)
    local out = {}
    for _, v in ipairs(list) do if filter(v) then out[#out + 1] = v end end
    table.sort(out, ns.CompareAppearance)
    local ids = {}
    for i, v in ipairs(out) do ids[i] = v.visualID end
    return ids
  end
  local all = sorted(function() return true end)
  local collected = sorted(function(v) return v.isCollected end)
  local fromAll = {}
  for _, id in ipairs(all) do if id % 3 == 0 then fromAll[#fromAll + 1] = id end end
  return table.concat(fromAll, ","), table.concat(collected, ","), all[1] % 3 == 0
end""")()
ok = order_all[0] == order_all[1] and order_all[2]
failures += not ok
print('ok  ' if ok else 'FAIL', 'Appearances: collected ones keep the same order in All and Collected, collected first')
# Checklists: dungeons & raids, reputation and crafted are indexed alongside zones
lua.execute("UnitFactionGroup = function() return 'Alliance' end; C_Item.GetItemInfoInstant = function(id) return id, nil, nil, (id % 7 == 0) and 'INVTYPE_CLOAK' or 'INVTYPE_CHEST', nil, 4, 1 + id % 4 end")
lua.execute("FACTION_STANDING_LABEL6 = 'Honored'; ns.RegisterPanel = function() end; ns.OnWishlistChanged = function() end; C_Item.GetItemNameByID = function() return nil end")
load('Zones.lua')('Collector', ns)
def mode_names(m):
    index, lst = ns.ChecklistIndex(m)
    return [e['name'] for e in lst.values() if e['name']], index
for m, must in (('instances', ['Blackrock Depths', 'Ruins of Lordaeron']),
                ('reputation', ['Kirin Tor']), ('crafted', []), ('zones', ['Elwynn Forest'])):
    names, index = mode_names(m)
    ok = len(names) > 0 and all(n in names for n in must)
    failures += not ok
    print('ok  ' if ok else 'FAIL', 'Checklists:', m, len(names), 'entries', names[:6])
# a drop in one of Forever's new dungeons (no world map) is named after the dungeon
new_npc = next(n for n, m in ns.npcInstance.items() if ns.npcs[n] and ns.npcs[n][2] == 0 and ns.instances[m] and ns.instances[m][1] == 'Blackmaw Hold'
               and any(s['d'] and n in list(s['d'].values()) for s in ns.sources.values()))
check('New dungeon drop names the dungeon', [next(i for i, s in ns.sources.items() if s['d'] and new_npc in list(s['d'].values()))], ['(Blackmaw Hold)'])
rep_item = next(iter(ns.repItems.keys()))
check('Reputation item names its faction', [rep_item], ['Requires: Honored with ' if ns.repItems[rep_item][2] == 5 else 'Requires:'])
names, _ = mode_names('instances')
closed = [n for n in ("Zul'Gurub", 'Molten Core', 'Blackwing Lair', 'Naxxramas', "Ahn'Qiraj Temple", 'Karazhan Crypts') if n in names]
failures += bool(closed)
print('ok  ' if not closed else 'FAIL', 'Checklists: no closed instances', closed)
zone_names, _ = mode_names('zones')
print('    zones:', len(zone_names))
# AtlasLoot's tables: every open instance listed, with its loot; Forever's new items aren't "unreleased"
names, index = mode_names('instances')
lst = ns.ChecklistIndex('instances')[1]
key = {e['name']: e['key'] for e in lst.values() if e['name']}
missing = [n for n in ('Deadmines', 'Shadowfang Keep', 'Maraudon', 'Blackmaw Hold', 'Hyjal Summit', 'The Barrow Deeps', "Onyxia's Lair") if n not in key]
expect('Checklists: all open instances listed', not missing, missing)
dm = index[key['Deadmines']] if 'Deadmines' in key else None
expect('Deadmines lists its appearances, Forever\'s new ones included', dm and len(list(dm['appearances'].values())) >= 20 and 273289 in list(dm['appearances'].values()))
expect('Forever\'s new Deadmines item is not unreleased', not ns.unreleased[273289])
sm = index[key['Scarlet Monastery']] if 'Scarlet Monastery' in key else None
sm_items = list(sm['appearances'].values()) if sm else []
expect('Random treasure chest loot is not listed in Scarlet Monastery', sm and 2783 not in sm_items and 14205 not in sm_items and len(sm_items) < 150, len(sm_items))
check('Boss drop names the boss and the dungeon', [273289], ["Drop: Rhahk'Zor (Deadmines)"])
check('Dungeon trash drops say trash mobs, not the few mobs seen dropping them', [8492], ["Drop: Trash mobs (Deadmines)"])
# the AtlasLoot views: events, PvP, sets, world drops, and reputation from AtlasLoot's factions
# (Darkmoon Faire's rewards and Grovekeeper Eclipse aren't in Forever's Appearances tab: wardrobe check)
for m, must in (('events', ['Feast of Winter Veil', 'Lunar Festival']), ('pvp', ['Warsong Gulch', 'Forever Mounts']),
                ('sets', ["Magister's Regalia", 'Beaststalker Armor']), ('worldDrops', ['World Epics', 'Cloth']), ('reputation', ['Timbermaw Hold', 'Kirin Tor'])):
    names, index = mode_names(m)
    missing = [n for n in must if n not in names]
    expect('Checklists: %s lists %s' % (m, ', '.join(must)), not missing, (len(names), names[:8], missing))
# Pet families: Collector's own (retail's, or the hand-picked ones), not Forever's all-Critter.
fam = {int(k): v for k, v in lua.eval('ns.petFamily').items()}
species = list(lua.eval('ns.petSpecies').values())
expect('Every pet species has a family', all(s in fam for s in species), [s for s in species if s not in fam])
expect('Pet families: Panda Cub is a Beast, Mini Diablo Magic, Ent pets Elemental', (fam.get(5159), fam.get(5161), fam.get(5145)) == (8, 6, 7), (fam.get(5159), fam.get(5161), fam.get(5145)))
expect('Pet families: Critter is no longer nearly everything', sum(1 for v in fam.values() if v == 5) < 30, sum(1 for v in fam.values() if v == 5))

# Trash drops point at the dungeon, not at a trash mob's outdoor spot (Son of Arugal in Silverpine).
sfk = lua.eval('''(function() local o = {} for _, p in ipairs(ns.PlacesOf({1489})) do o[#o+1] = p.label .. "@" .. p.map end return table.concat(o, ", ") end)()''')
nm = lua.eval('(function() local f = C_Item.GetItemNameByID; C_Item.GetItemNameByID = function() end; local n = ns.ItemName(1935); C_Item.GetItemNameByID = f; return n end)()')
expect("Item names: Collector names items the client can't (Assassin's Blade)", nm == "Assassin's Blade", nm)
look = lua.eval('''(function()
  local T = C_TransmogCollection
  local saved = { T.GetItemInfo, T.GetAppearanceInfoBySource }
  T.GetItemInfo = function(id) return 63661, 156526 end
  T.GetAppearanceInfoBySource = function() return { appearanceIsCollected = true, sourceIsCollected = false } end
  local a, b = ns.HasAppearance(1935)
  T.GetItemInfo, T.GetAppearanceInfoBySource = saved[1], saved[2]
  return tostring(a) .. "," .. tostring(b)
end)()''')
expect('Appearances: a look collected from another item counts (Assassin\'s Blade via Skilled Fighting Blade)', look == 'true,false', look)
expect('Data marks looks the Appearances tab lacks', lua.eval('ns.notInWardrobe[1488] == true and not ns.notInWardrobe[1935]'), '')
_, inst_index = mode_names('instances')
rfk_entry = inst_index[key['Razorfen Kraul']] if 'Razorfen Kraul' in key else None
rfk = list(rfk_entry['appearances'].values()) if rfk_entry else None
expect("Checklists list items in the game whose look the Appearances tab lacks (Avenger's Armor in Razorfen Kraul)", rfk is not None and 1488 in rfk, rfk and len(rfk))
_, wd_index = mode_names('worldDrops')
wd = [i for e in wd_index.values() for i in e['appearances'].values()]
expect('... and world drops (Bow of Searing Arrows)', 2825 in wd, len(wd))
expect('Places: SFK trash item is "Trash mobs (Shadowfang Keep)", not Silverpine', sfk == 'Trash mobs (Shadowfang Keep)@0', sfk)

# Wishlist: appearances (an item with the look) go through the same functions as mounts, pets, toys.
wl = lua.eval('''(function()
  local saved = CollectorDB.wishlist
  time = time or function() return 1 end
  CollectorDB.wishlist = nil
  ns.SetWished("appearances", 1935, true)
  local kinds = {}
  for _, e in ipairs(ns.WishlistEntries()) do kinds[#kinds + 1] = e.kind .. e.id end
  local items = ns.ItemsOf("appearances", 1935)
  CollectorDB.wishlist = saved
  return table.concat(kinds, ",") .. "|" .. tostring(items[1])
end)()''')
expect('Wishlist holds appearances', wl == 'appearances1935|1935', wl)

# Version notice (Version.lua): newer versions heard from others are remembered and told once.
load('Version.lua')('Collector', ns)
ver = lua.eval('''(function()
  local said = {}
  local savedPrint = print
  print = function(t) said[#said + 1] = t end
  C_ChatInfo = { SendAddonMessage = function(_, m, ch) said[#said + 1] = "sent " .. m .. " " .. ch end }
  GetTime = GetTime or function() return 0 end
  CollectorDB.newestVersion = nil
  ns.SetVersionForTests("1.2.0")
  ns.HeardVersion("1.1.9", "GUILD")   -- older: answered with ours
  ns.HeardVersion("v1.10.0", "GUILD") -- newer (10 > 2, not alphabetical): told
  ns.HeardVersion("1.3.0", "PARTY")   -- newer but told already this session
  print = savedPrint
  return table.concat(said, " | ") .. " || " .. tostring(CollectorDB.newestVersion)
end)()''')
expect('Version notice: answers older, tells newer once, remembers the newest',
       'sent V:1.2.0 GUILD' in ver and ver.count('is out') == 1 and ver.endswith('|| v1.10.0'), ver)

# PvP rewards and world event items name their list ("Source unknown" before).
pvp_lines = lua.eval('''(function()
  local out = {}
  local list = ns.checklists.pvp[3]  -- Forever Weapons
  for _, l in ipairs(ns.SourceLines({ list[2][3] }) or {}) do out[#out + 1] = l end
  for _, l in ipairs(ns.SourceLines({ 20561 }) or {}) do out[#out + 1] = l end  -- a Hallow's End mask
  return table.concat(out, " | ")
end)()''')
expect('Source lines: PvP and World Event lists', 'PvP:|r Forever Weapons' in pvp_lines and "World Event:|r Hallow's End" in pvp_lines, pvp_lines)

# Sorting (Sort.lua): four mounts, two collected (one a favorite), one collected recently.
load('Sort.lua')('Collector', ns)
lua.execute('''
function time() return 1000 end
function sortNames(order, group)
  CollectorDB.sortOrder, CollectorDB.sortGroup = order, group
  CollectorDB.collectedAt = { mounts = { [21] = 900, [12] = 500 } }
  local list = {
    { index = 1, id = 12, name = "Black Wolf", collected = true, favorite = false },
    { index = 2, id = 21, name = "Gray Ram", collected = true, favorite = false },
    { index = 3, id = 26, name = "Striped Frostsaber", collected = false, favorite = false },
    { index = 4, id = 27, name = "Emerald Raptor", collected = false, favorite = false },
  }
  local changed = ns.SortEntries("mounts", list)
  local out = {}
  for i, e in ipairs(list) do out[i] = e.name end
  return (changed and "" or "unchanged:") .. table.concat(out, ", ")
end
''')
for (order, group), want in {
    ('az', 'collected'): 'unchanged:Black Wolf, Gray Ram, Striped Frostsaber, Emerald Raptor',
    ('za', 'collected'): 'Gray Ram, Black Wolf, Striped Frostsaber, Emerald Raptor',
    ('az', 'missing'): 'Emerald Raptor, Striped Frostsaber, Black Wolf, Gray Ram',
    ('az', 'mixed'): 'Black Wolf, Emerald Raptor, Gray Ram, Striped Frostsaber',
    ('recent', 'collected'): 'Gray Ram, Black Wolf, Emerald Raptor, Striped Frostsaber',
    ('family', 'mixed'): 'Striped Frostsaber, Gray Ram, Emerald Raptor, Black Wolf',
}.items():
    got = lua.eval('sortNames')(order, group)
    expect('Sort %s / %s' % (order, group), got == want, got)
lua.execute('CollectorDB.sortOrder, CollectorDB.sortGroup = "az", "collected"')
# Appearances: names come from the item sources; favorites and the hidden appearance stay first.
appsort = lua.eval('''function(order, group)
  CollectorDB.sortOrder, CollectorDB.sortGroup = order, group
  CollectorDB.collectedAt = { appearances = { [2] = 50 } }
  local names = { [1] = "Zealot's Robe", [2] = "Apprentice's Boots", [3] = "Moss Cinch", [4] = "Bulky Gloves" }
  C_TransmogCollection = C_TransmogCollection or {}
  C_TransmogCollection.GetAppearanceSources = function(v) return { { name = names[v], itemID = v } } end
  local list = { { visualID = 1, isCollected = true }, { visualID = 2, isCollected = true },
    { visualID = 3, isCollected = false }, { visualID = 4, isCollected = false, isFavorite = true } }
  local changed = ns.SortAppearances(list, 1)
  local out = {}
  for i, v in ipairs(list) do out[i] = v.visualID end
  return (changed and "" or "unchanged:") .. table.concat(out, ",")
end''')
# favorites first whatever the group (4 is the favorite)
for (order, group), want in {('az', 'collected'): '4,2,1,3', ('za', 'mixed'): '4,1,3,2',
                              ('az', 'missing'): '4,3,2,1', ('recent', 'collected'): '4,2,1,3'}.items():
    got = appsort(order, group)
    expect('Appearance sort %s / %s' % (order, group), got == want, got)
# A shared look sorts under the name the tab shows (Blizzard's pick), not its first name A to Z.
shared = lua.eval('''(function()
  CollectorDB.sortOrder, CollectorDB.sortGroup = "az", "collected"
  Constants = { Transmog = { NoTransmogID = 0 } }
  C_TransmogCollection.GetClassFilter = function() return 3 end
  CollectionWardrobeUtil = {
    GetSortedAppearanceSourcesForClass = function(v)
      if v == 10 then return { { name = "Thistlewood Dagger" }, { name = "Anvilmar Knife" } } end
      return { { name = "Assassin's Dagger" } }
    end,
    GetDefaultSourceIndex = function() return 1 end,
  }
  local list = { { visualID = 10, isCollected = false }, { visualID = 11, isCollected = false } }
  ns.SortAppearances(list, 1, { GetData = function() end })
  CollectionWardrobeUtil = nil
  return list[1].visualID .. "," .. list[2].visualID
end)()''')
expect('Appearance sort: a shared look uses the name the tab shows', shared == '11,10', shared)
# Checklists: sorted by the same settings, A to Z included.
chk = lua.eval('''(function()
  CollectorDB.sortOrder, CollectorDB.sortGroup = "az", "collected"
  local names = { [1] = { "Zeta", false }, [2] = { "Alpha", false }, [3] = { "Mid", true } }
  local saved = ns.EntryInfo
  ns.EntryInfo = function(kind, id) return names[id][1], nil, names[id][2] end
  local ids = { 1, 2, 3 }
  ns.SortChecklist("toys", ids)
  ns.EntryInfo = saved
  return table.concat(ids, ",")
end)()''')
expect('Checklists sort: collected first, then A to Z', chk == '3,2,1', chk)
lua.execute('CollectorDB.sortOrder, CollectorDB.sortGroup = "az", "collected"')
# Catch-up: the first look only notes what's owned; later, anything new gets the current time.
catch = lua.eval('''function()
  CollectorDB.collectedAt, CollectorDB.collectedSeen = nil, nil
  local owned = { [12] = true }
  C_MountJournal = { GetMountIDs = function() return { 12, 21 } end,
    GetMountInfoByID = function(id) return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, owned[id] end }
  local savedSpecies, savedToys = ns.OwnedSpecies, ns.toys
  ns.OwnedSpecies = function() return {} end
  ns.toys = {}
  ns.CatchUpCollected()
  local first = CollectorDB.collectedAt == nil
  owned[21] = true
  time = function() return 2000 end
  ns.CatchUpCollected()
  ns.OwnedSpecies, ns.toys = savedSpecies, savedToys
  return first, CollectorDB.collectedAt.mounts[21], CollectorDB.collectedAt.mounts[12]
end''')()
expect('Collection dates: first look notes what you own without dates; a later new one gets a date', catch == (True, 2000, None), catch)

# Appearances: another class's weapon types appear in the lists; collected long ago, not dated today.
cls = lua.eval('''function()
  CollectorDB.collectedAt, CollectorDB.collectedSeen = nil, nil
  local T = C_TransmogCollection
  local saved = { T.GetCategoryAppearances, T.GetClassFilter, T.GetCollectedShown, T.SetCollectedShown, Enum }
  local class, shownCollected = 8, false
  local lists = { [8] = { { visualID = 1, isCollected = true } },
                  [1] = { { visualID = 1, isCollected = true }, { visualID = 2, isCollected = true } } }
  Enum = { TransmogCollectionType = { Wand = 1 } }
  T.GetCategoryAppearances = function()
    local out = {}
    for _, v in ipairs(lists[class]) do if shownCollected or not v.isCollected then out[#out + 1] = v end end
    return out
  end
  T.GetClassFilter = function() return class end
  T.GetCollectedShown = function() return shownCollected end
  T.SetCollectedShown = function(v) shownCollected = v end
  time = function() return 3000 end
  ns.CatchUpCollected({ "appearances" })   -- mage, Collected filter off: still seen
  class = 1
  ns.CatchUpCollected({ "appearances" })   -- warrior: visual 2 shows up, noted only
  lists[1][3] = { visualID = 3, isCollected = true }
  ns.CatchUpCollected({ "appearances" })   -- a new one: dated
  T.GetCategoryAppearances, T.GetClassFilter, T.GetCollectedShown, T.SetCollectedShown, Enum = unpack(saved)
  local d = CollectorDB.collectedAt and CollectorDB.collectedAt.appearances or {}
  return tostring(d[2]), tostring(d[3]), tostring(shownCollected)
end''')()
expect('Collection dates: a class\'s first look at the appearances dates nothing; new looks are dated', cls == ('nil', '3000', 'false'), cls)

# Appearance tooltip (Collector.lua): names the nameless; lists the other items of a collected look.
lua.execute('''
SlashCmdList = {}
RETRIEVING_ITEM_INFO, COLLECTED, WARDROBE_OTHER_ITEMS = "Retrieving item information", "Collected", "Other items using this appearance:"
local function color() return { GetRGB = function() return 1, 1, 1 end } end
WHITE_FONT_COLOR, NORMAL_FONT_COLOR, GRAY_FONT_COLOR = color(), color(), color()
local function fs(text) return { text = text, GetText = function(self) return self.text end, SetText = function(self, t) self.text = t end, SetTextColor = function() end } end
tipLines = {}
GameTooltip = { GetOwner = function() return true end, Show = function() end,
  NumLines = function() return #tipLines end,
  AddLine = function(_, t) tipLines[#tipLines + 1] = fs(t); _G["GameTooltipTextLeft" .. #tipLines] = tipLines[#tipLines] end,
  AddDoubleLine = function(_, t) tipLines[#tipLines + 1] = fs(t); _G["GameTooltipTextLeft" .. #tipLines] = tipLines[#tipLines] end }
''')
try:
    load('AppearanceSearch.lua')('Collector', ns)
    load('HiddenLooks.lua')('Collector', ns)
    load('Collector.lua')('Collector', ns)
    lua.execute('''
      C_TransmogCollection.GetAllAppearanceSources = function() return { 160429, 156526 } end
      C_TransmogCollection.GetSourceInfo = function(id)
        if id == 160429 then return { itemID = 12062, name = "Skilled Fighting Blade", quality = 2, isCollected = true } end
        return { itemID = 1935, isCollected = false }
      end''')
    tip = lua.eval('''function(collected)
      tipLines = {}
      GameTooltip:AddLine(collected and "Skilled Fighting Blade" or "Retrieving item information")
      if not collected then GameTooltip:AddLine("  Retrieving item information") end
      ns.FinishAppearanceTooltip({
        { name = collected and "Skilled Fighting Blade" or nil, itemID = 12062, sourceID = 160429, visualID = 63661, isCollected = collected, quality = 2 },
        collected and nil or { itemID = 1935, sourceID = 156526, visualID = 63661, isCollected = false },
      }, 1)
      local out = {}
      for i, l in ipairs(tipLines) do out[i] = l.text end
      return table.concat(out, " | ")
    end''')
    got = tip(True)
    expect('Appearance tooltip: a collected look lists the other items (Assassin\'s Blade)', "Assassin's Blade" in got, got[:200])
    got = tip(False)
    expect('Appearance tooltip: nameless items get their names', 'Retrieving' not in got.split(' | Drop')[0] and "Skilled Fighting Blade" in got, got[:200])
    # search: a nameless item's look is added from the slot's unsearched list
    srch = lua.eval('''(function()
      local box = { text = "" , GetText = function(self) return self.text end }
      WardrobeCollectionFrame = { SearchBox = box }
      C_TransmogCollection.GetItemInfo = function(id) if id == 1935 then return 63661, 156526 end end
      C_TransmogCollection.GetCollectedShown = function() return true end
      C_TransmogCollection.GetUncollectedShown = function() return true end
      local look = { visualID = 63661, isCollected = true }
      local items = { activeCategory = 16, transmogLocation = { slotID = 16 }, visualsList = { look, { visualID = 5 } } }
      items.filteredVisualsList = { look, { visualID = 5 } }
      ns.ExtendAppearanceSearch(items)           -- unsearched: remembered
      box.text = "assassin's bl"
      items.visualsList, items.filteredVisualsList = {}, {}
      ns.ExtendAppearanceSearch(items)
      WardrobeCollectionFrame = nil
      return #items.filteredVisualsList == 1 and items.filteredVisualsList[1].visualID or -1
    end)()''')
    expect("Appearance search: \"assassin's bl\" finds the look of Assassin's Blade", srch == 63661, srch)
    anyslot = lua.eval('''(function()
      local onShow
      geterrorhandler = geterrorhandler or function() return function(e) error(e) end end
      local box = { text = "", GetText = function(self) return self.text end }
      local items = { HookScript = function(_, _, f) onShow = f end }
      WardrobeCollectionFrame = { SearchBox = box, ItemsCollectionFrame = items }
      Enum = Enum or {}
      Enum.TransmogCollectionType = { Dagger = 16 }
      C_TransmogCollection.SetCollectedShown = function() end
      C_TransmogCollection.SetUncollectedShown = function() end
      C_TransmogCollection.GetCategoryAppearances = function(c) if c == 16 then return { { visualID = 63661, isCollected = true } } end end
      ns.HookAppearanceSearch()
      onShow()                                    -- the tab opens unsearched: every slot read
      box.text = "assassin"
      local other = { activeCategory = 16, transmogLocation = { slotID = 17 }, visualsList = {}, filteredVisualsList = {} }
      ns.ExtendAppearanceSearch(other)            -- a slot never shown unsearched
      WardrobeCollectionFrame = nil
      return #other.filteredVisualsList
    end)()''')
    expect('Appearance search works in a slot not opened yet', anyslot == 1, anyslot)
    # looks the tab leaves out (HiddenLooks.lua): Avenger's Armor and Double Link Tunic share one
    hl = lua.eval('''(function()
      local box = { text = "", GetText = function(self) return self.text end }
      WardrobeCollectionFrame = { SearchBox = box }
      C_TransmogCollection.GetCollectedShown = function() return true end
      local missing = true
      C_TransmogCollection.GetUncollectedShown = function() return missing end
      C_TransmogCollection.PlayerHasTransmog = function() return false end
      C_TransmogCollection.GetItemInfo = function() end
      C_Item.RequestLoadItemDataByID = function() end
      local nameOf = C_Item.GetItemNameByID
      C_Item.GetItemNameByID = function(id) if id == 1488 then return "Avenger's Armor" end end
      local function Run(category, list)
        local items = { activeCategory = category, visualsList = { { visualID = 70000 } },
          transmogLocation = { IsAppearance = function() return true end }, filteredVisualsList = list or {} }
        ns.AddHiddenLooks(items)
        return items
      end
      local out = {}
      local items = Run(4)
      local tile
      for _, v in ipairs(items.filteredVisualsList) do if v.collectorVisualID == 63510 then tile = v end end
      out.added = tile and not tile.isCollected and table.concat(tile.collectorItems, ",") or "none"
      out.borrowed = tile and tile.visualID == 70000 and tile.collectorSourceID == 156336 and tile.canDisplayOnPlayer
      out.once = #Run(4, { { visualID = 63510, isCollected = false } }).filteredVisualsList
        == #items.filteredVisualsList   -- already listed: not added again
      out.otherSlot = (function() for _, v in ipairs(Run(1).filteredVisualsList) do if v.collectorVisualID == 63510 then return true end end return false end)()
      box.text = "avenger"
      local found = Run(4).filteredVisualsList
      out.search = #found >= 1 and found[1].collectorVisualID == 63510
      box.text = "zzzz"
      out.searchNone = #Run(4).filteredVisualsList
      box.text = ""
      missing = false
      out.collectedOnly = #Run(4).filteredVisualsList
      missing = true
      C_Transmog = { IsAtTransmogNPC = function() return true end }
      out.npc = #Run(4).filteredVisualsList
      C_Transmog = nil
      -- after Blizzard draws the borrowed look: the tile's own item, camera, no "New"
      local hook = hooksecurefunc
      hooksecurefunc = function(t, k, f) local o = t[k]; t[k] = function(...) o(...); f(...) end end
      C_TransmogCollection.GetAppearanceCameraIDBySource = function(s) return s == 156336 and 1939 or 0 end
      C_TransmogCollection.GetCategoryInfo = function() return "Chest", false end
      Model_ApplyUICamera = function(m, c) m.applied = c end
      CreateFrame = CreateFrame or function() return setmetatable({}, { __index = function() return function() end end }) end
      local tried
      local model = { IsShown = function() return true end, TryOn = function(_, s) tried = s end,
        GetFrameLevel = function() return 1 end, NewString = { Hide = function(s) s.hidden = true end }, NewGlow = { Hide = function() end } }
      local frame = Run(4)
      frame.Models = { model }
      frame.UpdateItems = function(self) model.visualInfo = self.filteredVisualsList[1] end
      for k, v in ipairs(frame.filteredVisualsList) do if v.collectorVisualID == 63510 then frame.filteredVisualsList[1] = v end end
      WardrobeCollectionFrame = { SearchBox = box, ItemsCollectionFrame = frame }
      ns.HookHiddenLooks()
      frame:UpdateItems()
      out.drawn = tried == 156336 and model.applied == 1939 and model.cameraID == 1939 and model.NewString.hidden
      hooksecurefunc, C_Item.GetItemNameByID = hook, nameOf
      WardrobeCollectionFrame = nil
      return out
    end)()''')
    expect("Appearances tab: Avenger's Armor's look added as a missing tile, with Double Link Tunic", hl['added'] == '1488,1717', hl['added'])
    expect("... Blizzard's code reads a listed look, Collector keeps the item's own (source 156336)", hl['borrowed'], hl['borrowed'])
    expect('... not twice, not in another slot', hl['once'] and not hl['otherSlot'], (hl['once'], hl['otherSlot']))
    expect('... found by the search, and not by another search', hl['search'] and hl['searchNone'] == 0, (hl['search'], hl['searchNone']))
    expect('... not with "Collected" only, not at the transmogrifier', hl['collectedOnly'] == 0 and hl['npc'] == 0, (hl['collectedOnly'], hl['npc']))
    expect('... drawn again with its own item and camera, no "New" glow', hl['drawn'], hl['drawn'])
except Exception as e:
    failures += 1
    print('FAIL Appearance tooltip test could not run:', str(e)[:300])

# Grid view (Grid.lua): a stand-in Mounts list with an owned mount (10, selected) and a missing,
# wishlisted one (11). The grid copies the list, swaps places with it, and draws each icon.
lua.execute(r"""
local function stub(o)
  return setmetatable(o or {}, { __index = function(t, k) if k:match("^%l") then return nil end return function(self, ...)
    if k == "Show" then self.shown = true elseif k == "Hide" then self.shown = false
    elseif k == "SetShown" then self.shown = (...) and true or false elseif k == "IsShown" then return self.shown
    elseif k == "SetDesaturated" then self.desaturated = ... elseif k == "GetWidth" then return 255 elseif k == "GetFrameLevel" then return 1
    elseif k == "CreateTexture" then return stub() end end end })
end
function hooksecurefunc(a, b, c)
  if type(a) == "table" then local orig = a[b]; a[b] = function(...) orig(...); c(...) end
  else local orig = _G[a]; _G[a] = function(...) orig(...); b(...) end end
end
function CreateDataProvider() return { items = {}, Insert = function(self, x) table.insert(self.items, x) end,
  EnumerateEntireRange = function(self) return ipairs(self.items) end } end
ScrollBoxConstants = { RetainScrollPosition = true }
gridButtons = {}
function CreateFrame()
  return stub({ SetDataProvider = function(self, p) self.provider = p; if MountJournal and self ~= MountJournal.ScrollBox then gridProvider = p end end, GetDataProvider = function(self) return self.provider end,
    ForEachFrame = function(self, fn) for i, d in ipairs(self.provider and self.provider.items or {}) do gridButtons[i] = gridButtons[i] or stub(); fn(gridButtons[i], d) end end,
    FindFrameByPredicate = function() end, ScrollToElementDataByPredicate = function(self) self.scrolled = true end })
end
function CreateScrollBoxListGridView() return stub() end
gridErrors = {}
function geterrorhandler() return function(e) table.insert(gridErrors, tostring(e)) end end
ScrollUtil = { InitScrollBoxListWithScrollBar = function() end }
mountList = { { "Owned Mount", true, 10 }, { "Missing Mount", false, 11 } }
C_MountJournal = { GetDisplayedMountInfo = function(i) local m = mountList[i]
  return m[1], 100 + i, 1, false, true, 0, false, false, nil, false, m[2], m[3] end }
local box = CreateFrame()
MountJournal = stub({ ScrollBox = box, ScrollBar = stub(), MountCount = stub(), selectedMountID = 10 })
function PlaySound() end
SOUNDKIT = {}
function MountJournal_SetSelected() end
CollectorDB.gridView = false
CollectorDB.wishlist = { mounts = { [11] = 1 } }
function blizzardList(...) local p = CreateDataProvider(); for _, i in ipairs({ ... }) do p:Insert({ index = i, mountID = mountList[i][3] }) end; MountJournal.ScrollBox:SetDataProvider(p) end
""")
load('Grid.lua')('Collector', ns)
lua.execute('ns.HookGrid(); blizzardList(1, 2)')
expect('Grid off: Blizzard\'s Mounts list stays', lua.eval('MountJournal.ScrollBox.shown') is True)
lua.execute('CollectorDB.gridView = true; ns.ApplyGrid()')
state = lua.eval('''function()
  return MountJournal.ScrollBox.shown, #gridButtons, gridButtons[1] and gridButtons[1].selected.shown, gridButtons[2] and gridButtons[2].icon.desaturated, gridButtons[2] and gridButtons[2].wish.shown, gridButtons[1] and gridButtons[1].wish.shown
end''')()
expect('Grid on: the list hides and the grid shows its 2 mounts', state[0] is False and state[1] == 2, state)
expect('Grid: the selected mount is marked, the missing one greyed with its wishlist star', state[2] is True and state[3] is True and state[4] is True and state[5] is False, state)
lua.execute('blizzardList(1)')
follows = lua.eval('function() return #gridProvider.items, gridProvider.items[1].id end')()
expect('Grid follows the list when it changes (search, chips, filters)', follows == (1, 10), follows)
lua.execute('CollectorDB.gridView = false; ns.ApplyGrid()')
errs = list(lua.eval('gridErrors').values())
expect('Grid: no errors', not errs, errs)
expect('Grid off again: Blizzard\'s list comes back', lua.eval('MountJournal.ScrollBox.shown') is True)

# Journal-hidden mounts: the Mount Journal leaves the Gray Warden Saber (3117) out until learned;
# Collector adds a missing row for it (borrowing a missing mount's index), but not for one that's
# not in the game (Black Warden Saber, 3115: its item is unreleased).
lua.execute(r"""
local function rowstub()
  local function part() return setmetatable({}, { __index = function(t, k) return function(self, v)
    if k == "SetText" then self.text = v elseif k == "SetShown" then self.shown = v and true or false
    elseif k == "Show" then self.shown = true elseif k == "Hide" then self.shown = false
    elseif k == "SetEnabled" then self.enabled = v end end end }) end
  local b = { name = part(), icon = part(), new = part(), newGlow = part(), favorite = part(), factionIcon = part(),
    selectedTexture = part(), DragButton = part() }
  b.DragButton.ActiveTexture = part()
  b.scripts = {}
  b.HookScript = function(self, what, fn) self.scripts[what] = fn end
  -- A click as the game runs it: PreClick, Blizzard's MountListItem_OnClick, then hooks on OnClick.
  -- Selecting a mount whose row is off screen scrolls the list, which reuses the clicked row.
  b.click = function(self)
    if self.scripts.PreClick then self.scripts.PreClick(self, "LeftButton") end
    if self.spellID ~= MountJournal.selectedSpellID then
      borrowedSelected = true
      self.collectorHidden = nil
    end
    if self.scripts.OnClick then self.scripts.OnClick(self, "LeftButton") end
  end
  return b
end
hiddenRow = rowstub()
ns.journalHidden = { 3115, 3117 }
function UnitClass() return "Mage", "MAGE" end
ns.IsOtherFactionMount = ns.IsOtherFactionMount or function() return false end  -- Totals.lua, not loaded here
LE_MOUNT_JOURNAL_FILTER_NOT_COLLECTED = 2
notCollectedShown = true
function MountJournal_GetUnusableFilter() return true end
function MountJournal_InitMountButton() end
function MountJournal_UpdateMountList() end
function IsModifiedClick() return false end
selectedByID = nil
borrowedSelected = false
function MountJournal_SelectByMountID(id) selectedByID = id; MountJournal.selectedMountID, MountJournal.selectedSpellID = id, 900 + id end
MOUNT_FACTION_TEXTURES = {}
local names = { [3115] = "Black Warden Saber Mount", [3117] = "Gray Warden Saber Mount" }
C_MountJournal.GetNumDisplayedMounts = function() return #mountList end
C_MountJournal.GetMountInfoByID = function(id) return names[id], 900 + id, 5, false, false, 0, false, false, nil, true, false, id end
C_MountJournal.GetCollectedFilterSetting = function() return notCollectedShown end
C_MountJournal.SetSearch = function() end
MountJournal.searchBox = { GetText = function() return "" end, HookScript = function() end }
""")
load('Search.lua')('Collector', ns)
hidden = lua.eval('''function()
  ns.HookJournalHidden()
  CollectorDB.mountWishOnly = false
  ns.FilterMountList()
  local items = MountJournal.ScrollBox.provider.items
  local last = items[#items]
  MountJournal_InitMountButton(hiddenRow, last)
  local drawn = hiddenRow.collectorHidden
  hiddenRow:click()
  notCollectedShown = false
  MountJournal.ScrollBox.provider = nil
  ns.FilterMountList()
  local hiddenWhenCollectedOnly = MountJournal.ScrollBox.provider and #MountJournal.ScrollBox.provider.items or 0
  return #items, last.mountID, last.hidden, last.index, hiddenRow.name.text, drawn, selectedByID, hiddenWhenCollectedOnly, borrowedSelected
end''')()
expect('Journal-hidden: the Gray Warden Saber is added at the end, borrowing the missing mount\'s index', hidden[0:4] == (3, 3117, True, 2), hidden)
expect('Journal-hidden: the row is redrawn as the saber and a click selects it', hidden[4:7] == ('Gray Warden Saber Mount', 3117, 3117), hidden)
expect('Journal-hidden: a click never selects the borrowed mount (the list would jump to it)', hidden[8] is False, hidden)
expect('Journal-hidden: not added when the list shows collected mounts only', hidden[7] == 0, hidden)
# The other faction's flag-0x4 mounts: the journal leaves the Venomhide Ravasaur (311, Horde) out for an
# Alliance character. Collector adds it with "My faction" off, not with it on, and skips the Frostsaber
# (55, Alliance), which the journal lists already.
faction = lua.eval('''function()
  local byID = C_MountJournal.GetMountInfoByID
  C_MountJournal.GetMountInfoByID = function(id)
    if id == 311 then return "Venomhide Ravasaur", 64659, 5, false, false, 0, false, true, 0, true, false, 311 end
    if id == 55 then return "Winterspring Frostsaber", 17229, 5, false, false, 0, false, true, 1, false, false, 55 end
    return byID(id)
  end
  ns.journalFaction = { 55, 311 }
  notCollectedShown = true
  local function ids()
    MountJournal.ScrollBox.provider = nil
    ns.FilterMountList()
    local out = {}
    for _, e in ipairs(MountJournal.ScrollBox.provider and MountJournal.ScrollBox.provider.items or {}) do
      if e.hidden then out[#out + 1] = e.mountID end
    end
    return table.concat(out, ",")
  end
  CollectorDB.hideOtherFaction = false; local off = ids()
  CollectorDB.hideOtherFaction = true; local on = ids()
  CollectorDB.hideOtherFaction = false
  ns.journalFaction = nil
  C_MountJournal.GetMountInfoByID = byID
  return off, on
end''')()
expect('Other faction: the Venomhide Ravasaur is added with "My faction" off, not with it on; the Frostsaber is not doubled',
       faction == ('3117,311', '3117'), faction)
lua.execute('C_PetJournal = C_PetJournal or {}')
expect('Not obtainable now: the Qiraji tanks (Ahn\'Qiraj closed) are hidden; Jubjub (a source "not confirmed") is not',
       (ns.NotObtainableNow('mounts', 117), ns.NotObtainableNow('mounts', 87), ns.NotObtainableNow('pets', 106)) == (True, False, False))
usable = lua.eval('''function()
  notCollectedShown = true
  local function last()
    MountJournal.ScrollBox.provider = nil
    ns.FilterMountList()
    local items = MountJournal.ScrollBox.provider and MountJournal.ScrollBox.provider.items or {}
    return items[#items] and items[#items].mountID or 0
  end
  UnitClass = function() return "Mage", "MAGE" end
  CollectorDB.mountRiding = 60; local journeyman = last()
  CollectorDB.mountRiding = 40; local apprentice = last()
  CollectorDB.mountRiding = 0
  CollectorDB.mountUsableOnly = true
  local usableOnly = last()
  local felsteedOut, felsteedWarlock = ns.MountFilteredOut(17, "MAGE"), ns.MountFilteredOut(17, "WARLOCK")
  CollectorDB.mountUsableOnly = false
  return journeyman, apprentice, usableOnly, felsteedOut, felsteedWarlock
end''')()
expect('40 | 60: 60 lists the Gray Warden Saber (fast), 40 doesn\'t', usable[0:2] == (3117, 0), usable)
expect('Usable only: keeps the saber (no class), drops the Felsteed for a mage, keeps it for a warlock', usable[2:5] == (3117, True, False), usable)
expect('Speeds: Prideclaw 60, Brown Horse 40, Felsteed 40, Dreadsteed 60, the Veteran\'s companion both (0)',
       (ns.mountRiding[3111], ns.mountRiding[6], ns.mountRiding[17], ns.mountRiding[83], ns.mountRiding[3130]) == (60, 40, 40, 60, 0))
combat = lua.eval('''function()
  local calls = 0
  MountJournal.SummonRandomFavoriteSpellFrame = { UpdateVisibility = function() calls = calls + 1 end }
  local frame = MountJournal.SummonRandomFavoriteSpellFrame
  local hook = hooksecurefunc
  hooksecurefunc = function() end
  local box = MountJournal.searchBox
  ns.HookSearch()
  hooksecurefunc = hook
  InCombatLockdown = function() return true end
  notCollectedShown = true
  MountJournal.ScrollBox.provider = nil
  ns.FilterMountList()
  local filtered = MountJournal.ScrollBox.provider ~= nil
  frame:UpdateVisibility()
  frame:UpdateVisibility()
  local during = calls
  InCombatLockdown = function() return false end
  ns.CombatEnded()
  ns.CombatEnded()
  local after = calls
  frame:UpdateVisibility()
  return filtered, during, after, calls
end''')()
expect('In combat: the mount list is still filtered', combat[0] is True, combat)
expect('In combat: Blizzard\'s protected Summon Random call waits, and runs once when combat ends', combat[1:4] == (0, 1, 2), combat)
expect('Obtainable now: Gray Warden Saber (Watchers vendor) yes, Swift Zulian Tiger (Zul\'Gurub closed) and Riding Turtle (no known source) no',
       (ns.ObtainableNow('mounts', 3117), ns.ObtainableNow('mounts', 111), ns.ObtainableNow('mounts', 125)) == (True, False, False))

# Release builds: the packager comments out @debug@ blocks (Lua --@debug@ ... --@end-debug@, TOC
# #@debug@ ... #@end-debug@) and leaves out .pkgmeta's ignore list. None of the developer commands
# may survive that, and every file must still compile.
def release_lua(src):
    return src.replace('--@debug@', '--[===[@debug@').replace('--@end-debug@', '--@end-debug@]===]')
def release_toc(src):
    out, fenced = [], False
    for line in src.splitlines():
        if line.strip() == '#@debug@': fenced = True
        elif line.strip() == '#@end-debug@': fenced = False
        elif fenced: line = '# ' + line
        out.append(line)
    return out
ignored = set(re.findall(r'^\s*-\s*(\S+)', open(os.path.join(addon, '.pkgmeta'), encoding='utf-8').read().split('ignore:')[1], re.M))
release_files = [l.strip() for l in release_toc(open(os.path.join(addon, 'Collector.toc'), encoding='utf-8').read())
                 if l.strip().endswith('.lua') and not l.startswith('#')]
expect('Release TOC leaves out Probe.lua, and the package ignores it', 'Probe.lua' not in release_files and 'Probe.lua' in ignored)
expect('Release TOC loads only packaged files', not [f for f in release_files if f in ignored], release_files)
DEV = re.compile(r'\b(TestAlert|SlotDiagnostic|PetDiagnostic|ToyCheck|Status|Probe)\b|devCommands\.\w+\s*=')
leaks = []
for name in release_files:
    code = release_lua(open(os.path.join(addon, name), encoding='utf-8').read())
    try:
        lua.eval('function(src, name) local chunk, err = loadstring(src, "@" .. name); if not chunk then error(err) end end')(code, name)
    except Exception as e:
        leaks.append('%s does not compile: %s' % (name, e))
    code = re.sub(r'--\[(=*)\[.*?\]\1\]', '', code, flags=re.S)
    code = re.sub(r'--[^\n]*', '', code)
    code = re.sub(r'"[^"\n]*"', '""', code)
    leaks += ['%s: %s' % (name, m.group(0)) for m in DEV.finditer(code)]
expect('Release build has no developer commands and compiles', not leaks, leaks)
print(f'{failures} failure(s)')
sys.exit(1 if failures else 0)
