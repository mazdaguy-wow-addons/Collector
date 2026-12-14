"""Builds Data.lua (where each collectable item comes from) for WoW Forever.

Sources, merged:
  * tools/game_data.json (update_game_data.py): which items teach each mount and pet, the toys,
    the items with a collectable appearance, and which professions craft them.
  * tools/manual_sources.json: hand-written sources QuestieDB doesn't have (Forever's own items).
  * QuestieDB's Forever tables: each item's dropping NPCs, objects, containers, quest rewards and
    vendors, plus the names and zones of those NPCs, objects and quests.

Usage: python -I generate_data.py <Forever Interface/AddOns> <output Data.lua>
"""
import base64, json, os, re, struct, sys
from collections import defaultdict

ITEM_NAME, ITEM_NPC_DROPS, ITEM_OBJECT_DROPS, ITEM_ITEM_DROPS, ITEM_QUEST_REWARDS, ITEM_VENDORS = 1, 2, 3, 4, 6, 14
NPC_NAME, NPC_SPAWNS, NPC_ZONE = 1, 7, 9
OBJECT_NAME, OBJECT_SPAWNS, OBJECT_ZONE = 1, 4, 5
QUEST_NAME = 1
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


def lua_str(s):
    return '"%s"' % (s or '').replace('\\', '\\\\').replace('"', '\\"')


def lua_list(xs):
    return '{ %s }' % ', '.join(str(x) for x in xs)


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
    wanted |= set(manual_items)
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

    def place(row, zone_field, spawns_field):
        return ui_maps.get(zone_of(row, zone_field, spawns_field), 0)

    with open(out, 'w', encoding='utf-8', newline='\n') as f:
        f.write('-- Generated by tools/generate_data.py from WoW Forever build %s and QuestieDB. Do not edit.\n' % game['build'])
        f.write('local _, ns = ...\n\n')
        f.write('-- [mountID] = { items that teach it }\nns.mountItems = {\n')
        for k in sorted(mounts): f.write('  [%d] = %s,\n' % (k, lua_list(mounts[k])))
        f.write('}\n\n-- toy itemIDs\nns.toys = %s\n\n' % lua_list(game['toys']))
        f.write('-- items Forever hasn\'t released: the client has no data for them\nns.unreleased = { %s }\n\n'
                % ', '.join('[%d] = true' % i for i in game.get('unreleased', [])))
        f.write('-- every pet species in the game\nns.petSpecies = %s\n\n' % lua_list(sorted(int(k) for k in game['pets'])))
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
        f.write('}\n\n-- [npcID] = { name, uiMapID }\nns.npcs = {\n')
        for n in sorted(used['d'] | used['v']):
            f.write('  [%d] = { %s, %d },\n' % (n, lua_str(npcs[n].get(NPC_NAME)), place(npcs[n], NPC_ZONE, NPC_SPAWNS)))
        f.write('}\n\n-- [objectID] = { name, uiMapID }\nns.objects = {\n')
        for o in sorted(used['o']):
            f.write('  [%d] = { %s, %d },\n' % (o, lua_str(objects[o].get(OBJECT_NAME)), place(objects[o], OBJECT_ZONE, OBJECT_SPAWNS)))
        f.write('}\n\n-- [questID] = name\nns.quests = {\n')
        for q in sorted(used['q']):
            f.write('  [%d] = %s,\n' % (q, lua_str(quests[q].get(QUEST_NAME))))
        f.write('}\n\n-- [itemID] = English name of container items, used until the client has the item cached\nns.containers = {\n')
        for c in sorted(used['c']):
            f.write('  [%d] = %s,\n' % (c, lua_str(items[c].get(ITEM_NAME))))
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
