"""Loads Data.lua and Sources.lua in Lua 5.1 (lupa) with stand-ins for the game API, then checks the
source lines for a few known items and that Collector.lua parses.

Usage: python -I run_tests.py <dir with lupa installed> <addon dir>
"""
import os, sys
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
''')
def load(name):
    src = open(os.path.join(addon, name), encoding='utf-8').read()
    return lua.eval('function(src, name) local chunk, err = loadstring(src, "@" .. name); if not chunk then error(err) end; return chunk end')(src, name)
for name in ('Data.lua', 'Sources.lua'):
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

# Toys grid: own 2 toys; the game lists only those. Collector should add the released, uncollected
# toys after them, sorted by name, and page the grid.
lua.execute(r"""
local function region()
  local r = {}
  setmetatable(r, { __index = function(t, k) return function(self, ...) if k == "Show" then self.shown = true elseif k == "Hide" then self.shown = false elseif k == "SetText" then self.text = ... elseif k == "GetFrameLevel" then return 1 end end end })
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
local page, maxPages = 1, 1
ToyBox = { searchString = "", IsShown = function() return true end, iconsFrame = {},
  PagingFrame = { GetCurrentPage = function() return page end, SetMaxPages = function(_, n) maxPages = n end } }
for i = 1, 18 do ToyBox.iconsFrame["spellButton" .. i] = region() end
function ToyBox_UpdatePages() end
function ToyBox_UpdateButtons() end
function toyState() ToyBox_UpdatePages(); ToyBox_UpdateButtons(); return maxPages end
function setPage(p) page = p end
""")
load('Toys.lua')('Collector', ns)
lua.execute('ns.HookToyGrid()')
pages = lua.eval('toyState()')
released_uncollected = [t for t in ns.toys.values() if not ns.unreleased[t] and t not in (276896, 280740, 288185)]
shown = [b.itemID for b in lua.globals().created.values() if b.shown]
expected = sorted(released_uncollected)  # stand-in names are "Toy <id>", so name order is id order as text
expected.sort(key=lambda i: 'Toy %d' % i)
ok = shown == expected
failures += not ok
print('ok  ' if ok else 'FAIL', f'Toys: slots 3-{2 + len(shown)} show the uncollected toys in name order, no unreleased ones', shown if not ok else '')
check_ok = pages == 1 + (2 + len(released_uncollected) - 1) // 18
failures += not check_ok
print('ok  ' if check_ok else 'FAIL', f'Toys: {2 + len(released_uncollected)} on the grid -> {pages} page(s)')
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
print(f'{failures} failure(s)')
sys.exit(1 if failures else 0)
