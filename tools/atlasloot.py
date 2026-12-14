"""Reads AtlasLoot Forever's dungeon and raid loot tables (AtlasLootClassic_DungeonsAndRaids/data.lua):
{instance mapID: [(boss name, npcID or 0, [itemIDs])]}. Classic instances carry InstanceID; Forever's own
ones don't, so they're matched by their AtlasLoot key below."""
import os, re

FOREVER_KEYS = {
    'TheHallOfThanes': 3065, 'TheRuinsOfLordaeron': 2999, 'ExcavationSiteWetlands': 2998,
    'TheCityOfDalaran': 2959, 'TheDrownedCity': 2970, 'TheKrolDokStronghold': 3039,
    'TheAlcazPrison': 2994, 'TheBlackmawHold': 2974, 'ShapersTerrace': 3001,
    'MountHyjal': 2981, 'BarrowDeepsRaid': 3052, 'OnyxiasLairNew': 249,
}
# old tables Forever replaced (Onyxia's classic table is in "OnyxiasLair"; Forever's is OnyxiasLairNew)
SKIP_KEYS = {'WorldBosses', 'OnyxiasLair'}

BLOCK = re.compile(r'^data\["([^"]+)"\] = \{', re.M)
NAME = re.compile(r'^\t\t\tname = (.*?),?\s*(--.*)?$')
STRING = re.compile(r'"((?:[^"\\]|\\.)*)"')
NPC = re.compile(r'^\t\t\tnpcID = \{?\s*(\d+)')
ITEM = re.compile(r'\{\s*\d+\s*,\s*(\d+)\s*[,}]')
BOSS_COMMENT = re.compile(r'^\t\t\{\s*--\s*(?:Boss \d+:\s*)?(.+?)\s*$')


def load(addons_dir):
    path = os.path.join(addons_dir, 'AtlasLootClassic_DungeonsAndRaids', 'data.lua')
    if not os.path.exists(path):
        return {}
    text = open(path, encoding='utf-8').read()
    starts = [(m.start(), m.group(1)) for m in BLOCK.finditer(text)]
    loot = {}
    for n, (start, key) in enumerate(starts):
        if key in SKIP_KEYS:
            continue
        block = text[start: starts[n + 1][0] if n + 1 < len(starts) else len(text)]
        m = re.search(r'^\t(?:--)?InstanceID = (\d+)', block, re.M)  # Dire Maul's is commented out
        instance = FOREVER_KEYS.get(key) or (int(m.group(1)) if m else None)
        if not instance:
            continue
        bosses = loot.setdefault(instance, [])
        boss = None
        for line in block.split('\n'):
            c = BOSS_COMMENT.match(line)
            if c:
                boss = [c.group(1), 0, []]
                bosses.append(boss)
                continue
            if boss is None:
                continue
            nm = NAME.match(line)
            if nm:
                s = STRING.search(nm.group(1))
                if s: boss[0] = s.group(1).replace('\\"', '"')
                continue
            npc = NPC.match(line)
            if npc:
                boss[1] = int(npc.group(1))
                continue
            for item in ITEM.findall(line):
                if int(item) not in boss[2]: boss[2].append(int(item))
        loot[instance] = [b for b in bosses if b[2]]
    return {k: v for k, v in loot.items() if v}


# ---------------------------------------------------------------------------------------------------
# The other modules (Collections, Factions, PvP): each table as sections of items.

SECTION_START = re.compile(r'^\t\t\{\s*(?:--.*)?$')
DIFF = re.compile(r'^\t\t\t\[(\w+)\] = \{')
ROW = re.compile(r'^\t+\{\s*\d+\s*,\s*(\d+)\s*(,.*)?\}')
COLOR = re.compile(r'\|c[0-9a-fA-F]{8}|\|r')


STANDINGS = ['Hated', 'Hostile', 'Unfriendly', 'Neutral', 'Friendly', 'Honored', 'Revered', 'Exalted']


def first_string(expr):
    """The text of a name expression: "X", AL["X"], format(AL["X %s"], "1"), _G["FACTION_STANDING_LABEL8"]."""
    expr = expr or ''
    standing = re.search(r'FACTION_STANDING_LABEL(\d)', expr)
    if standing:
        return STANDINGS[int(standing.group(1)) - 1]
    strings = [x.replace('\\"', '"') for x in STRING.findall(expr)]
    if not strings:
        return None
    if expr.lstrip().startswith('format(') and '%s' in strings[0]:
        return strings[0].replace('%s', strings[1] if len(strings) > 1 else '', 1).strip()
    return strings[0]


def load_module(addons_dir, module, keys):
    """{key: {'name', 'faction' (FactionID or None), 'sets' (TableType is SET_ITTYPE), 'sections':
    [(name, side 0 both / 1 alliance / 2 horde, [ids])]}} for the given table keys. In set tables the
    ids are ItemSet IDs. A row { n, 0, "", "label", "Set name" } starts a new section named after it."""
    path = os.path.join(addons_dir, 'AtlasLootClassic_' + module, 'data.lua')
    text = open(path, encoding='utf-8').read()
    starts = [(m.start(), m.group(1)) for m in BLOCK.finditer(text)]
    out = {}
    for n, (start, key) in enumerate(starts):
        if keys is not None and key not in keys:
            continue
        block = text[start: starts[n + 1][0] if n + 1 < len(starts) else len(text)]
        name = re.search(r'^\tname = (.*)$', block, re.M)
        faction = re.search(r'^\tFactionID = (\d+)', block, re.M)
        entry = {'name': first_string(name.group(1)) if name else None,
                 'faction': int(faction.group(1)) if faction else None,
                 'sets': bool(re.search(r'^\tTableType = SET_ITTYPE', block, re.M)), 'sections': []}
        section_name, side, current = None, 0, None
        def new_section(title):
            nonlocal current
            current = [title, side, []]
            entry['sections'].append(current)
        for line in block.split('\n'):
            if SECTION_START.match(line):
                section_name, side, current = None, 0, None
                continue
            m = re.match(r'^\t\t\tname = (.*)$', line)
            if m:
                section_name = first_string(m.group(1))
                continue
            d = DIFF.match(line)
            if d:
                side = {'ALLIANCE_DIFF': 1, 'HORDE_DIFF': 2}.get(d.group(1), 0)
                new_section(section_name)
                continue
            r = ROW.match(line)
            if r and current is not None:
                item, rest = int(r.group(1)), r.group(2) or ''
                if item == 0:
                    strings = [COLOR.sub('', s) for s in STRING.findall(rest)]
                    strings = [s for s in strings if s]
                    if strings: new_section(strings[-1])
                elif item not in current[2]:
                    current[2].append(item)
        entry['sections'] = [s for s in entry['sections'] if s[2]]
        out[key] = entry
    return out
