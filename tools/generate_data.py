"""Builds Data.lua (where each collectable item comes from) for WoW Forever.

Sources, merged:
  * tools/game_data.json (update_game_data.py): which items teach each mount and pet, the toys,
    the items with a collectable appearance, and which professions craft them.
  * tools/manual_sources.json: hand-written sources QuestieDB doesn't have (Forever's own items).
  * AtlasLoot Forever's dungeon and raid loot tables (atlasloot.py): each open instance's bosses and drops.
  * QuestieDB's Forever tables: each item's dropping NPCs, objects, containers, quest rewards and
    vendors, plus the names and zones of those NPCs, objects and quests.

Usage: python -I generate_data.py <Forever Interface/AddOns> <output Data.lua>
"""
import base64, json, os, re, struct, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import atlasloot
from collections import defaultdict

ITEM_NAME, ITEM_NPC_DROPS, ITEM_OBJECT_DROPS, ITEM_ITEM_DROPS, ITEM_QUEST_REWARDS, ITEM_VENDORS = 1, 2, 3, 4, 6, 14
NPC_NAME, NPC_SPAWNS, NPC_ZONE = 1, 7, 9
OBJECT_NAME, OBJECT_SPAWNS, OBJECT_ZONE = 1, 4, 5
QUEST_NAME, QUEST_STARTED_BY = 1, 2
ITEM_FIELDS = {ITEM_NPC_DROPS: 'd', ITEM_OBJECT_DROPS: 'o', ITEM_ITEM_DROPS: 'c', ITEM_QUEST_REWARDS: 'q', ITEM_VENDORS: 'v'}


def cbor(b, i=0):
    ib = b[i]; mt = ib >> 5; ai = ib & 31; i += 1
    if mt == 7:
        if ai == 25: return struct.unpack('>e', b[i:i + 2])[0], i + 2
        if ai == 26: return struct.unpack('>f', b[i:i + 4])[0], i + 4
        if ai == 27: return struct.unpack('>d', b[i:i + 8])[0], i + 8
        return {20: False, 21: True, 22: None}.get(ai), i
    if ai < 24: v = ai
    elif ai == 24: v = b[i]; i += 1
    elif ai == 25: v = struct.unpack('>H', b[i:i + 2])[0]; i += 2
    elif ai == 26: v = struct.unpack('>I', b[i:i + 4])[0]; i += 4
    else: v = struct.unpack('>Q', b[i:i + 8])[0]; i += 8
    if mt == 0: return v, i
    if mt == 1: return -1 - v, i
    if mt in (2, 3): return b[i:i + v].decode('utf8', 'replace'), i + v
    if mt == 4:
        out = []
        for _ in range(v):
            x, i = cbor(b, i); out.append(x)
        return out, i
    if mt == 5:
        out = {}
        for _ in range(v):
            k, i = cbor(b, i); x, i = cbor(b, i); out[k] = x
        return out, i
    raise ValueError('unsupported CBOR major type %d' % mt)


def decode(s):
    return cbor(base64.b64decode(s))[0]


def load_questie(toc):
    """{kind: {id: {field: value}}} for Item, Npc, Object and Quest. The `S` line holds the small
    fields; large ones have their own line, split into `-1`..`-N` chunks after a `~N~` header."""
    raw = defaultdict(str)
    for line in open(toc, encoding='utf8'):
        m = re.match(r'## X-(Item|Npc|Object|Quest)-(\d+)-(\w+?)(-\d+)?: (.*)', line.rstrip('\n'))
        if not m: continue
        if re.fullmatch(r'~\d+~', m[5]): continue
        raw[(m[1], int(m[2]), m[3])] += m[5]
    db = defaultdict(lambda: defaultdict(dict))
    for (kind, id, key), value in raw.items():
        v = decode(value)
        if key == 'S':
            db[kind][id].update({k: x for k, x in v.items() if isinstance(k, int)} if isinstance(v, dict) else {})
        else:
            db[kind][id][int(key)] = v
    return db


def load_ui_maps(addons):
    """Questie's AreaTable zone ID -> UiMapID, overrides applied."""
    src = open(os.path.join(addons, 'QuestieDB', 'support', 'Forever', 'Zones', 'areaIdToUiMapId.lua'), encoding='utf8').read()
    tables = dict(re.findall(r'ZoneDB\.private\.(\w+) = \[\[return \{(.*?)\}\]\]', src, re.S))
    maps = {int(a): int(b) for a, b in re.findall(r'\[(\d+)\] = (\d+)', tables['areaIdToUiMapId'])}
    maps.update({int(a): int(b) for a, b in re.findall(r'\[(\d+)\] = (\d+)', tables['areaIdToUiMapIdOverride'])})
    return maps


def ids(value):
    if isinstance(value, dict): value = list(value.values())
    return sorted({int(x) for x in value or () if isinstance(x, (int, float)) and x > 0})


def zone_of(row, zone_field, spawns_field):
    """Most common zone (AreaTable ID), or the zone with the most spawns."""
    zone = row.get(zone_field)
    if isinstance(zone, int) and zone > 0: return zone
    spawns = row.get(spawns_field)
    if isinstance(spawns, list): spawns = {i + 1: c for i, c in enumerate(spawns) if c}
    if isinstance(spawns, dict) and spawns:
        return max(spawns, key=lambda z: len(spawns[z] or ()))
    return 0


def spawns_of(row, spawns_field):
    spawns = row.get(spawns_field)
    if isinstance(spawns, list): spawns = {i + 1: c for i, c in enumerate(spawns) if c}
    return spawns if isinstance(spawns, dict) else {}


def position(row, zone_field, spawns_field, ui_maps):
    """(uiMapID, x, y) with x, y as 0-1 map fractions of the first spawn in the row's zone, or
    (uiMapID, None, None) when there's no usable spawn there."""
    zone = zone_of(row, zone_field, spawns_field)
    spawns = spawns_of(row, spawns_field)
    ui_map = ui_maps.get(zone, 0)
    for z in ([zone] if zone in spawns else []) + [z for z in spawns if z != zone]:
        m = ui_maps.get(z)
        if not m: continue
        for c in spawns[z] or ():
            if isinstance(c, (list, tuple)) and len(c) >= 2 and isinstance(c[0], (int, float)) and c[0] >= 0 and c[1] >= 0:
                return m, c[0] / 100, c[1] / 100
    return ui_map, None, None


def lua_str(s):
    return '"%s"' % (s or '').replace('\\', '\\\\').replace('"', '\\"')


def lua_list(xs):
    return '{ %s }' % ', '.join(str(x) for x in xs)


# AtlasLoot tables for the Checklists views. Left out: raids not open in Forever (ZG / AQ sets,
# Zandalar Tribe, Brood of Nozdormu, tier sets from MC / BWL / Naxx) and the AQ / Naxx world events.
EVENTS = ['Darkmoon', 'GurubashiArena', 'FishingExtravaganza', 'LunarFestival', 'Valentineday', 'Noblegarden',
          'ChildrensWeek', 'MidsummerFestival', 'HarvestFestival', 'Halloween', 'WinterVeil']
PVP = ['ForeverMounts', 'ForeverArmor', 'ForeverWeapons', 'ForeverSets', 'AlteracValley', 'WarsongGulch',
       'ArathiBasin', 'PvPMounts', 'Armor', 'Weapons', 'ClassSets']
PVP_TITLES = {'AlteracValley': 'Alterac Valley', 'WarsongGulch': 'Warsong Gulch', 'ArathiBasin': 'Arathi Basin',
              'ForeverMounts': 'Forever Mounts', 'ForeverArmor': 'Forever Armor', 'ForeverWeapons': 'Forever Weapons',
              'ForeverSets': 'Forever Sets', 'PvPMounts': 'Honor Mounts', 'Armor': 'Honor Armor',
              'Weapons': 'Honor Weapons', 'ClassSets': 'Honor Sets'}
EVENT_TITLES = {'Darkmoon': 'Darkmoon Faire'}
MOUNT_FAMILIES = [
    ('Undead horses', r'skeletal|deathcharger'),
    ('Wolves', r'wolf|howler'),
    ('Rams', r'\bram\b|stormpike battle charger'),  # the Stormpike charger is a ram, not a horse
    ('Cats', r'saber|tiger|prideclaw|prowler'),  # Shadowsong Prowler (was Gray Warden Saber)
    ('Raptors', r'raptor|ravasaur'),
    ('Mechanostriders', r'mechanostrider|battlestrider'),
    ('Kodos', r'kodo'),
    ('Galestriders', r'galestrider'),
    ('Qiraji tanks', r'qiraji'),
    ('Turtles', r'turtle'),
    ('Devilsaurs', r'devilsaur'),
    ('Elk and moose', r'stag|moose|groverunner'),  # Mossmane Groverunner (was Gray Druid Moose)
    ('Bears', r'\bbear\b'),
    ('Horses', r'horse|stallion|mare|palomino|steed|charger|pinto'),
]
# Class mounts by mountID: warlock Felsteed and Dreadsteed, paladin Warhorses, Charger and Forsaken Charger
CLASS_MOUNTS = {17: 'WARLOCK', 83: 'WARLOCK', 41: 'PALADIN', 84: 'PALADIN', 2923: 'PALADIN', 3001: 'PALADIN'}
CLOSED_FACTIONS = {'ZandalarTribe', 'BroodOfNozdormu'}
SETS = ['ForeverTier1Sets', 'DungeonSets', 'MiscSets']


def load_probe(addons):
    """The in-game probe's answers ({itemID: False or quality + 10 * bind type}) from every account's
    SavedVariables, or {} if it hasn't run."""
    import glob
    probe = {}
    wtf = os.path.join(addons, '..', '..', 'WTF', 'Account', '*', 'SavedVariables', 'Collector.lua')
    for path in glob.glob(wtf):
        text = open(path, encoding='utf-8', errors='replace').read()
        m = re.search(r'\["probe"\] = \{(.*?)\n\s*\}', text, re.S)
        if m:
            for item, value in re.findall(r'\[(\d+)\] = (\w+)', m.group(1)):
                probe[int(item)] = False if value == 'false' else int(value)
    return probe


def load_wardrobe_check(addons, tools):
    """The in-game wardrobe check's answers ({itemID: 'shown' / 'other' / 'hidden' / 'none'}, from
    /collector wardrobe in a dev build). Read from SavedVariables and kept in tools/wardrobe_check.json,
    which keeps every answer so far: new answers replace old ones for the items checked again (a
    scan by a build that leaves notInWardrobe out of the Checklists didn't check those again), but
    'hidden' never replaces 'shown' or 'other': the tab's lists change with its state (class menu,
    slot, head views), so a look any scan found listed is listed. A look Forever really takes out of
    the tab has to be set to 'hidden' in wardrobe_check.json by hand."""
    import glob
    saved = os.path.join(tools, 'wardrobe_check.json')
    check = {}
    if os.path.exists(saved):
        check = {int(k): v for k, v in json.load(open(saved, encoding='utf-8')).items()}
    wtf = os.path.join(addons, '..', '..', 'WTF', 'Account', '*', 'SavedVariables', 'Collector.lua')
    for path in glob.glob(wtf):
        text = open(path, encoding='utf-8', errors='replace').read()
        m = re.search(r'\["wardrobe"\] = \{(.*?)\n\s*\}', text, re.S)
        if m:
            for item, value in re.findall(r'\[(\d+)\] = "(\w+)"', m.group(1)):
                if value == 'hidden' and check.get(int(item)) in ('shown', 'other'):
                    continue
                check[int(item)] = value
    if check:
        with open(saved, 'w', encoding='utf-8', newline='\n') as out:
            json.dump({str(k): v for k, v in sorted(check.items())}, out, indent=0)
    return check


def saved_table(text, key):
    """The inside of CollectorDB's table `key` in a SavedVariables file, found by matching braces
    (strings skipped), or None. Indentation varies, so it isn't relied on."""
    start = text.find('["%s"] = {' % key)
    if start < 0:
        return None
    i = text.index('{', start) + 1
    depth, in_string = 1, False
    j = i
    while j < len(text):
        c = text[j]
        if in_string:
            if c == '\\':
                j += 1
            elif c == '"':
                in_string = False
        elif c == '"':
            in_string = True
        elif c == '{':
            depth += 1
        elif c == '}':
            depth -= 1
            if depth == 0:
                return text[i:j]
        j += 1
    return None


def load_names_seen(addons, tools):
    """Names the server gave for items the client has no row for (/collector names in a dev build):
    {itemID: [name, quality] or None (the server doesn't know it)}. From SavedVariables, kept in
    tools/item_names_seen.json for when SavedVariables doesn't have them."""
    import glob
    saved = os.path.join(tools, 'item_names_seen.json')
    seen = {}
    wtf = os.path.join(addons, '..', '..', 'WTF', 'Account', '*', 'SavedVariables', 'Collector.lua')
    for path in glob.glob(wtf):
        text = open(path, encoding='utf-8', errors='replace').read()
        block = saved_table(text, 'namesSeen')
        if block:
            block = re.sub(r'\s*-- \[\d+\]', '', block)  # WoW may note each array entry's index
            for item, name, quality in re.findall(r'\[(\d+)\] = \{\s*"((?:[^"\\]|\\.)*)",\s*(\d+),?\s*\}', block):
                seen[int(item)] = [name.replace('\\"', '"').replace('\\\\', '\\'), int(quality)]
            for item in re.findall(r'\[(\d+)\] = false', block):
                seen[int(item)] = None
    if seen:
        with open(saved, 'w', encoding='utf-8', newline='\n') as out:
            json.dump({str(k): v for k, v in sorted(seen.items())}, out, indent=0)
    elif os.path.exists(saved):
        seen = {int(k): v for k, v in json.load(open(saved, encoding='utf-8')).items()}
    return seen


def build_checklists(addons, game, wanted):
    """{mode: [{'name', 'group', 'faction', 'sections': [(title, side, [itemIDs])]}]} from AtlasLoot."""
    item_sets = {int(k): v for k, v in game.get('item_sets', {}).items()}
    factions = {int(k): v for k, v in game.get('factions', {}).items()}
    def keep(ids): return [i for i in ids if i in wanted]
    def expand(entry):
        # set tables list ItemSet IDs: one section per set
        if not entry['sets']:
            return [(t, side, keep(ids)) for t, side, ids in entry['sections']]
        out = []
        for t, side, ids in entry['sections']:
            for set_id in ids:
                if set_id in item_sets:
                    out.append((item_sets[set_id][0], side, keep(item_sets[set_id][1])))
        return out
    out = {'events': [], 'pvp': [], 'reputation': [], 'sets': [], 'worldDrops': []}
    col = atlasloot.load_module(addons, 'Collections', set(EVENTS) | set(SETS) | {'WorldEpics'})
    for key in EVENTS:
        if key in col: out['events'].append({'name': col[key]['name'] or EVENT_TITLES.get(key, key), 'sections': expand(col[key])})
    if 'WorldEpics' in col:
        out['worldDrops'].append({'name': 'World Epics', 'sections': expand(col['WorldEpics'])})
    pvp = atlasloot.load_module(addons, 'PvP', set(PVP))
    for key in PVP:
        if key in pvp: out['pvp'].append({'name': PVP_TITLES.get(key) or pvp[key]['name'], 'sections': expand(pvp[key])})
    fac = atlasloot.load_module(addons, 'Factions', None)
    for key, e in fac.items():
        if key in CLOSED_FACTIONS: continue
        name = factions.get(e['faction']) or e['name'] or key
        out['reputation'].append({'name': name, 'faction': e['faction'], 'sections': expand(e)})
    # sets: one entry per set, under its group's heading
    for key in SETS:
        if key not in col: continue
        e = col[key]
        if e['sets']:
            for group, side, ids in e['sections']:
                for set_id in ids:
                    if set_id in item_sets:
                        name, items = item_sets[set_id]
                        out['sets'].append({'name': name, 'group': group, 'sections': [(None, side, keep(items))]})
        else:
            for title, side, ids in e['sections']:
                out['sets'].append({'name': title, 'group': e['name'], 'sections': [(None, side, keep(ids))]})
    for mode in out:
        for e in out[mode]:
            e['sections'] = [s for s in e['sections'] if s[2]]
        out[mode] = [e for e in out[mode] if e['sections']]
    return out


def main(addons, out):
    tools = os.path.dirname(os.path.abspath(__file__))
    game = json.load(open(os.path.join(tools, 'game_data.json'), encoding='utf8'))
    db = load_questie(os.path.join(addons, 'QuestieDB', 'QuestieDB_Forever.toc'))
    ui_maps = load_ui_maps(addons)
    items, npcs, objects, quests = db['Item'], db['Npc'], db['Object'], db['Quest']

    mounts = {int(k): v for k, v in game['mounts'].items() if v}
    pets = {int(k): v for k, v in game['pets'].items() if v}
    crafted = {int(k): v for k, v in game['crafted'].items()}
    wanted = set(game['toys']) | set(game['appearances']) | {i for v in mounts.values() for i in v} | {i for v in pets.values() for i in v}

    manual = json.load(open(os.path.join(tools, 'manual_sources.json'), encoding='utf8'))
    manual_items = {int(k): v for k, v in manual['items'].items()}
    manual_mounts = {int(k): v for k, v in manual['mounts'].items()}
    manual_pets = {int(k): v for k, v in manual.get('pets', {}).items() if not k.startswith('_')}
    unobtainable_entries = {kind: sorted(int(i) for i in manual.get('unobtainable', {}).get(kind, []))
                            for kind in ('mounts', 'pets')}
    wanted |= set(manual_items)
    unobtainable = sorted({int(i) for i in manual.get('unobtainable', {}).get('items', [])})
    sources, used = {}, defaultdict(set)
    for item in sorted(wanted):
        row, entry = items.get(item, {}), {}
        for field, key in ITEM_FIELDS.items():
            found = ids(row.get(field))
            if key == 'd': found = [n for n in found if n in npcs]
            if key == 'v': found = [n for n in found if n in npcs]
            if key == 'o': found = [o for o in found if o in objects]
            if key == 'q': found = [q for q in found if q in quests]
            if key == 'c': found = [c for c in found if c in items]
            if found:
                entry[key] = found
                used[key].update(found)
        if item in crafted:
            entry['p'] = crafted[item]
        if item in manual_items:
            entry['n'] = manual_items[item]
        if entry:
            sources[item] = entry

    # who starts each reward quest: an NPC (positive ID) or an object (negative), for waypoints and zones
    starts = {}
    for q in sorted(used['q']):
        by = quests[q].get(QUEST_STARTED_BY)
        if isinstance(by, dict): by = [by.get(1), by.get(2), by.get(3)]
        if not isinstance(by, list): continue
        npc_ids = ids(by[0]) if len(by) > 0 else []
        obj_ids = ids(by[1]) if len(by) > 1 else []
        npc_ids = [n for n in npc_ids if n in npcs]
        obj_ids = [o for o in obj_ids if o in objects]
        if npc_ids:
            starts[q] = npc_ids[0]; used['v_start'].add(npc_ids[0])
        elif obj_ids:
            starts[q] = -obj_ids[0]; used['o'].add(obj_ids[0])

    def placed(name, pos):
        ui_map, x, y = pos
        if x is None: return '{ %s, %d }' % (lua_str(name), ui_map)
        return '{ %s, %d, %.4f, %.4f }' % (lua_str(name), ui_map, x, y)

    with open(out, 'w', encoding='utf-8', newline='\n') as f:
        f.write('-- Generated by tools/generate_data.py from WoW Forever build %s and QuestieDB. Do not edit.\n' % game['build'])
        f.write('local _, ns = ...\n\n')
        f.write('-- [mountID] = { items that teach it }\nns.mountItems = {\n')
        for k in sorted(mounts): f.write('  [%d] = %s,\n' % (k, lua_list(mounts[k])))
        f.write('}\n\n-- mounts the Mount Journal leaves out until learned: Collector adds them to the list\n'
                'ns.journalHidden = %s\n' % lua_list(game.get('journal_hidden', [])))
        f.write('-- mounts the Mount Journal leaves out for the other faction: Collector adds them unless "My faction" is on\n'
                'ns.journalFaction = %s\n' % lua_list(game.get('journal_faction', [])))
        riding = {int(k): v for k, v in game.get('mount_riding', {}).items() if v}
        riding = {k: (v[0] if len(v) == 1 else 0) for k, v in riding.items()}  # 0: it scales, both speeds
        # Class mounts (the game's ClassMask covers only some of them): "Usable only" hides other classes'
        f.write('\n-- [mountID] = the class that can ride it\nns.mountClass = { %s }\n'
                % ', '.join('[%d] = %s' % (k, lua_str(v)) for k, v in sorted(CLASS_MOUNTS.items()) if str(k) in game['mounts']))
        f.write('\n-- [mountID] = speed: 40 normal (Apprentice Riding), 60 fast (Journeyman), 0 both (it scales)\n'
                'ns.mountRiding = { %s }\n' % ', '.join('[%d] = %d' % (k, v) for k, v in sorted(riding.items())))
        f.write('\n-- toy itemIDs\nns.toys = %s\n\n' % lua_list(game['toys']))
        # Instances open in game (manual_sources.json "open_instances") and their loot from AtlasLoot,
        # keeping the items Collector tracks (appearances, mount / pet / toy items)
        open_cfg = manual.get('open_instances', {})
        open_ids = set(open_cfg.get('dungeons', [])) | set(open_cfg.get('raids', []))
        loot = {m: [(b, n, [i for i in drops if i in wanted]) for b, n, drops in bosses]
                for m, bosses in atlasloot.load(addons).items() if m in open_ids}
        loot = {m: [b for b in bosses if b[2]] for m, bosses in loot.items()}
        loot_items = {i for bosses in loot.values() for _, _, drops in bosses for i in drops}
        checklists = build_checklists(addons, game, wanted)
        loot_items |= {i for entries in checklists.values() for e in entries for sec in e['sections'] for i in sec[2]}
        # The client's item table lacks many items Forever has: the server sends them when needed.
        # The in-game probe (/collector probe) asks the server about each; its answers win. Without
        # them, what AtlasLoot lists is taken to be in the game. The probe only asks about items that
        # were unreleased when it ran, so AtlasLoot's items it never asked about still count as in.
        probe = load_probe(addons)
        unreleased = [i for i in game.get('unreleased', [])
                      if probe.get(i) is False or (not probe.get(i) and i not in loot_items)]
        unreleased_set = set(unreleased)
        boe_items = set(game.get('boe', [])) | {i for i, v in probe.items() if v and v // 10 == 2 and v % 10 >= 2}

        f.write('-- items Forever hasn\'t released: the client has no data for them\nns.unreleased = { %s }\n\n'
                % ', '.join('[%d] = true' % i for i in unreleased))
        # Appearance items whose look Forever's Appearances tab doesn't list (the in-game wardrobe
        # check): the Checklists list them with a note. Raids not yet open, mostly.
        wardrobe = load_wardrobe_check(addons, tools)
        not_listed = sorted(i for i, v in wardrobe.items() if v in ('hidden', 'none'))
        f.write('-- appearance items the Appearances tab doesn\'t list (in-game check): the Checklists list them with a note\n'
                'ns.notInWardrobe = { %s }\n\n' % ', '.join('[%d] = true' % i for i in not_listed))
        # ... and of those, the ones with a look (released): Collector adds them to the tab itself.
        # The game can't tell an item's source or category before it has loaded the item.
        item_source, item_category, item_look_ids = game.get('item_source', {}), game.get('item_category', {}), game.get('item_look', {})
        hidden_looks = [(i, item_source[str(i)], int(item_look_ids[str(i)]), item_category[str(i)])
                        for i, v in sorted(wardrobe.items()) if v == 'hidden' and i not in unreleased_set
                        and str(i) in item_source and str(i) in item_category and str(i) in item_look_ids]
        f.write('-- [itemID] = { sourceID, appearanceID, category }: looks the Appearances tab leaves out, that Collector adds\n'
                'ns.hiddenLooks = { %s }\n\n' % ', '.join('[%d] = { %d, %d, %d }' % h for h in hidden_looks))
        # Names of the items the Appearances tab shows but can't name (no row in the client's item
        # table): { [itemID] = { name, quality } }.
        # Every item sharing a look the tab shows (its tooltip lists them), not just the listed ones;
        # names from Classic Era, then from the in-game harvest (/collector names: Forever's own items).
        look = {int(k): v for k, v in game.get('item_look', {}).items()}
        shown_looks = {look[i] for i, v in wardrobe.items() if v in ('shown', 'other') and i in look}
        harvested = load_names_seen(addons, tools)
        game_unreleased = set(game.get('unreleased', []))
        hotfixed = set(game.get('hotfix_items', []))  # in the game by hotfix: the client may still lack the name
        names = {}
        for k, v in game.get('item_names', {}).items():
            if look.get(int(k)) in shown_looks:
                names[int(k)] = v
        for k, v in harvested.items():
            if v and k not in names and look.get(k) in shown_looks and (k in game_unreleased or k in hotfixed):
                names[k] = v
        f.write('-- names of items the Appearances tab shows nameless (Classic Era, then the server)\nns.itemNames = {\n%s}\n\n'
                % ''.join('  [%d] = { %s, %d },\n' % (k, lua_str(v[0]), v[1]) for k, v in sorted(names.items())))
        # Items sharing such a look that the server doesn't know (probe or harvest): not in the game,
        # so the tooltip's list of items with the look leaves them out.
        not_on_server = sorted({i for i in game_unreleased if look.get(i) in shown_looks and i not in names
                                and probe.get(i) is False}
                               | {i for i, v in harvested.items() if v is None and i not in names})
        f.write('-- items sharing a shown look that the server doesn\'t know: left out of the tooltip\n'
                'ns.notOnServer = { %s }\n\n' % ', '.join('[%d] = true' % i for i in not_on_server))
        f.write('-- every pet species in the game\nns.petSpecies = %s\n\n' % lua_list(sorted(int(k) for k in game['pets'])))
        # Each mount's family for "sort by family" (Sort.lua), from its English name: the first rule that
        # matches. Order matters: "Skeletal Warhorse" is an undead horse, not a horse.
        mount_family = {}
        for k, name in game.get('mount_names', {}).items():
            family = next((f for f, pattern in MOUNT_FAMILIES if re.search(pattern, name, re.I)), 'Other')
            mount_family[int(k)] = family
        f.write('-- each mount\'s family (from its name) for sorting by family\nns.mountFamily = { %s }\n\n'
                % ', '.join('[%d] = %s' % (k, lua_str(v)) for k, v in sorted(mount_family.items())))
        # Each pet's family as the Pets tab chips use it (1 Humanoid ... 10 Mechanical, the journal's
        # numbering): manual_sources.json's pick, else retail's family, else Forever's (nearly all Critter).
        families = ['Humanoid', 'Dragonkin', 'Flying', 'Undead', 'Critter', 'Magic', 'Elemental', 'Beast', 'Aquatic', 'Mechanical']
        picked = {int(k): families.index(v) for k, v in manual.get('pet_families', {}).items() if not k.startswith('_')}
        pet_family = {}
        for k, (forever, retail) in game.get('pet_families', {}).items():
            k = int(k)
            pet_family[k] = 1 + picked.get(k, retail if retail >= 0 else forever)
        f.write('-- each pet species\' family (1 Humanoid ... 10 Mechanical) for the family chips\nns.petFamily = { %s }\n\n'
                % ', '.join('[%d] = %d' % (k, v) for k, v in sorted(pet_family.items())))
        f.write('-- every mount in the game\nns.mounts = %s\n\n' % lua_list(sorted(int(k) for k in game['mounts'])))
        f.write('-- [speciesID] = { items that teach or summon it }\nns.petItems = {\n')
        for k in sorted(pets): f.write('  [%d] = %s,\n' % (k, lua_list(pets[k])))
        f.write('}\n\n')
        f.write('-- [itemID] = { d = dropped by NPCs, o = objects, c = container items, q = quest rewards,\n')
        f.write('--              v = sold by NPCs, p = crafted by profession skill lines }\nns.sources = {\n')
        for item in sorted(sources):
            parts = ['%s = %s' % (k, '{ %s }' % ', '.join(lua_str(x) for x in v) if k == 'n' else lua_list(v))
                     for k, v in sorted(sources[item].items())]
            f.write('  [%d] = { %s },\n' % (item, ', '.join(parts)))
        f.write('}\n\n-- [mountID] = { hand-written source lines }, for mounts without a released item\nns.mountNotes = {\n')
        for k in sorted(manual_mounts):
            f.write('  [%d] = { %s },\n' % (k, ', '.join(lua_str(x) for x in manual_mounts[k])))
        f.write('}\n\n-- [speciesID] = { hand-written source lines }, for pets QuestieDB has no source for\nns.petNotes = {\n')
        for k in sorted(manual_pets):
            f.write('  [%d] = { %s },\n' % (k, ', '.join(lua_str(x) for x in manual_pets[k])))
        f.write('}\n\n-- mounts and pets known not to be obtainable in Forever yet, by journal ID (no item to judge by)\n')
        f.write('ns.unobtainableEntries = { mounts = { %s }, pets = { %s } }\n\n' % tuple(
            ', '.join('[%d] = true' % i for i in unobtainable_entries[kind]) for kind in ('mounts', 'pets')))
        f.write('-- items known not to be obtainable in Forever yet (hand-kept: manual_sources.json "unobtainable")\n')
        f.write('ns.unobtainable = { %s }\n\n' % ', '.join('[%d] = true' % i for i in unobtainable))
        f.write('-- [npcID] = { name, uiMapID, x, y }: x, y are 0-1 map fractions of one spawn (absent if unknown)\nns.npcs = {\n')
        for n in sorted(used['d'] | used['v'] | used['v_start']):
            f.write('  [%d] = %s,\n' % (n, placed(npcs[n].get(NPC_NAME), position(npcs[n], NPC_ZONE, NPC_SPAWNS, ui_maps))))
        f.write('}\n\n-- [objectID] = { name, uiMapID, x, y }\nns.objects = {\n')
        for o in sorted(used['o']):
            f.write('  [%d] = %s,\n' % (o, placed(objects[o].get(OBJECT_NAME), position(objects[o], OBJECT_ZONE, OBJECT_SPAWNS, ui_maps))))
        # which dungeon or raid each NPC / object is in (Forever's new instances have no world map)
        instance_areas = {int(k): v for k, v in game.get('instance_areas', {}).items()}
        def instance_of(row, zone_field, spawns_field):
            zones = [zone_of(row, zone_field, spawns_field)] + list(spawns_of(row, spawns_field))
            for z in zones:
                if z in instance_areas: return instance_areas[z]
        npc_instance = {n: instance_of(npcs[n], NPC_ZONE, NPC_SPAWNS) for n in used['d'] | used['v'] | used['v_start']}
        obj_instance = {o: instance_of(objects[o], OBJECT_ZONE, OBJECT_SPAWNS) for o in used['o']}
        npc_instance = {k: v for k, v in npc_instance.items() if v}
        obj_instance = {k: v for k, v in obj_instance.items() if v}
        # NPCs in closed instances keep their tag in npcInstance, which tells Collector to leave them out
        f.write('}\n\n-- [mapID] = { name, 1 dungeon / 2 raid }: the instances open in game\nns.instances = {\n')
        for m in sorted(open_ids):
            name, kind = game['instances'][str(m)]
            f.write('  [%d] = { %s, %d },\n' % (m, lua_str(name), kind))
        f.write('}\n\n-- [npcID] = instance mapID\nns.npcInstance = {\n')
        for n in sorted(npc_instance): f.write('  [%d] = %d,\n' % (n, npc_instance[n]))
        f.write('}\n\n-- [objectID] = instance mapID\nns.objectInstance = {\n')
        for o in sorted(obj_instance): f.write('  [%d] = %d,\n' % (o, obj_instance[o]))
        f.write('}\n\n-- AtlasLoot Forever\'s other lists, per Checklists view: { name, group = heading, faction = factionID,\n')
        f.write('--   { section name, side (0 both, 1 Alliance, 2 Horde), itemIDs... }, ... }\nns.checklists = {\n')
        for mode in sorted(checklists):
            f.write('  %s = {\n' % mode)
            for e in checklists[mode]:
                fields = [lua_str(e['name'])]
                if e.get('group'): fields.append('group = %s' % lua_str(e['group']))
                if e.get('faction'): fields.append('faction = %d' % e['faction'])
                for title, side, its in e['sections']:
                    fields.append('{ %s, %d, %s }' % (lua_str(title) if title else 'false', side, ', '.join(str(i) for i in its)))
                f.write('    { %s },\n' % ', '.join(fields))
            f.write('  },\n')
        # World drops: bind-on-equip items with no specific source (no vendor, quest, recipe, boss,
        # reputation, event or PvP list) whose known droppers aren't mostly in one place, plus
        # mounts / pets / toys dropped all over. AtlasLoot's world epics come on top.
        def npc_place(n):
            return ('i', npc_instance[n]) if n in npc_instance else ('z', zone_of(npcs[n], NPC_ZONE, NPC_SPAWNS) if n in npcs else 0)
        specific = set(loot_items) | {int(k) for k in game.get('reputation', {})}
        def spread_out(item):
            d = sources.get(item, {}).get('d', [])
            if not d: return True
            places = defaultdict(int)
            for n in d: places[npc_place(n)] += 1
            return len(d) > 3 and max(places.values()) / len(d) < 0.8
        world_drops = sorted(i for i in boe_items if i not in unreleased_set and i not in specific
                             and not any(k in sources.get(i, {}) for k in ('v', 'q', 'p')) and spread_out(i))
        world_drops += sorted(i for i in (set(game['toys']) | {i for v in mounts.values() for i in v} | {i for v in pets.values() for i in v})
                              if len(sources.get(i, {}).get('d', [])) > 25 and spread_out(i))
        f.write('}\n\n-- world drops: bind-on-equip items with no specific source, dropped all over\nns.worldDrops = %s\n\n' % lua_list(world_drops))
        f.write('-- [instance mapID] = { { boss name, npcID or 0, itemIDs... }, ... }: AtlasLoot Forever\'s loot tables\nns.instanceLoot = {\n')
        for m in sorted(loot):
            f.write('  [%d] = {\n' % m)
            for boss, npc, drops in loot[m]:
                if boss.upper().startswith('UNCONFIRMED'): boss = 'Unknown boss'  # AtlasLoot's placeholder heading
                f.write('    { %s, %d, %s },\n' % (lua_str(boss), npc, ', '.join(str(i) for i in drops)))
            f.write('  },\n')
        reputation = {int(k): v for k, v in game.get('reputation', {}).items()}
        f.write('}\n\n-- [itemID] = { factionID, standing needed (0 Hated .. 7 Exalted) }\nns.repItems = {\n')
        for i in sorted(reputation): f.write('  [%d] = { %d, %d },\n' % (i, reputation[i][0], reputation[i][1]))
        f.write('}\n\n-- [factionID] = name\nns.factions = {\n')
        used_factions = {v[0] for v in reputation.values()} | {e['faction'] for e in checklists['reputation'] if e.get('faction')}
        for k, v in sorted((int(k), v) for k, v in game.get('factions', {}).items()):
            if k in used_factions: f.write('  [%d] = %s,\n' % (k, lua_str(v)))
        f.write('}\n\n-- [questID] = who starts it: an npcID, or -objectID\nns.questStarts = {\n')
        for q in sorted(starts):
            f.write('  [%d] = %d,\n' % (q, starts[q]))
        f.write('}\n\n-- [questID] = name\nns.quests = {\n')
        for q in sorted(used['q']):
            f.write('  [%d] = %s,\n' % (q, lua_str(quests[q].get(QUEST_NAME))))
        f.write('}\n\n-- [itemID] = English name of container items, used until the client has the item cached\nns.containers = {\n')
        for c in sorted(used['c']):
            f.write('  [%d] = %s,\n' % (c, lua_str(items[c].get(ITEM_NAME))))
        f.write('}\n\n-- Armor appearances with an armor type, per collection category (1 Head .. 11 Feet), flat:\n')
        f.write('-- appearanceID, armor type (1 cloth, 2 leather, 3 mail, 4 plate), number of sources, sourceIDs...\n')
        f.write('-- Back, shirt, tabard and typeless pieces are left out: every class can wear them.\nns.armorVisuals = {\n')
        for category, visuals in sorted(game.get('armor', {}).items(), key=lambda kv: int(kv[0])):
            flat = []
            for visual, sub, source_ids in visuals:
                if sub: flat += [visual, sub, len(source_ids)] + source_ids
            f.write('  [%d] = { %s },\n' % (int(category), ', '.join(map(str, flat))))
        f.write('}\n\n-- [skill line] = profession name\nns.professions = {\n')
        for k, v in sorted((int(k), v) for k, v in game['professions'].items()):
            f.write('  [%d] = %s,\n' % (k, lua_str(v)))
        f.write('}\n')

    covered = lambda its: any(i in sources for i in its)
    print('Sources for: %d/%d mounts, %d/%d pets, %d/%d toys, %d/%d appearance items' % (
        sum(covered(v) for v in mounts.values()), len(game['mounts']),
        sum(covered(v) for v in pets.values()), len(game['pets']),
        sum(i in sources for i in game['toys']), len(game['toys']),
        sum(i in sources for i in game['appearances']), len(game['appearances'])))


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
