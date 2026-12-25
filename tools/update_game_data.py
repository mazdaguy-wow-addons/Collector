"""Refreshes tools/game_data.json from WoW Forever's own game tables (wago.tools, latest Forever build).

What it records, by the IDs the Collections window uses:
  mounts      mountID -> items that teach the mount's spell
  journal_hidden mounts the Mount Journal leaves out until learned
  journal_faction mounts the Mount Journal leaves out for the other faction (the Venomhide Ravasaur for the Alliance)
  mount_riding mountID -> its speeds: [40] normal, [60] fast, [40, 60] scales
  pets        speciesID -> items that teach or summon the pet
  toys        toy itemIDs
  appearances itemIDs with a collectable appearance (not "can't collect" / "not valid for transmog")
  crafted     itemID -> profession skill lines whose recipes create it
  professions skill line -> name
  unreleased  items above that Forever hasn't released (no ItemSparse row in the build or in the hotfixes)
  hotfix_items items Forever added by live hotfix (the game's Logs/Hotfix.log): wago.tools' tables are the
              build's files only, so these count as released too. Kept from the last run if the log is gone.
  item_names  appearance items among those: [name, quality] from Classic Era's ItemSparse, where it has
              them (the Appearances tab can't name such items; Collector does, for the ones it shows)

Run after a Forever patch: python -I update_game_data.py
"""
import csv, io, json, os, urllib.request
from collections import defaultdict

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'game_data.json')
EFFECT_CREATE_ITEM, EFFECT_LEARN_SPELL = '24', '36'
# TransmogSourceTypeEnum: 6 = can't collect, 9 = not valid for transmog
NOT_COLLECTABLE = {'6', '9'}
PROFESSIONS = {129, 164, 165, 171, 182, 185, 186, 197, 202, 333, 356, 393, 755, 773}


def get(url):
    req = urllib.request.Request(url, headers={'User-Agent': 'addon-tools'})
    return urllib.request.urlopen(req, timeout=300).read().decode('utf-8')


# InventoryType -> Enum.TransmogCollectionType (Head 1 .. Feet 11); chest and robe share one
ARMOR_CATEGORY = {1: 1, 3: 2, 16: 3, 5: 4, 20: 4, 4: 5, 19: 6, 9: 7, 10: 8, 6: 9, 7: 10, 8: 11}
NO_ARMOR_TYPE = {3, 5, 6}  # back, shirt, tabard: anyone can wear them
# weapon SubclassID -> Enum.TransmogCollectionType; shields and held-in-off-hand by InventoryType
WEAPON_CATEGORY = {0: 13, 1: 20, 2: 25, 3: 26, 4: 15, 5: 22, 6: 24, 7: 14, 8: 21, 10: 23, 13: 17, 15: 16, 18: 27, 19: 12}
OFFHAND_CATEGORY = {14: 18, 23: 19}


# zone names that differ from their instance's name
INSTANCE_ALIASES = {"The Temple of Atal'Hakkar": 'Sunken Temple'}
# outdoor zones that share a name with an instance map
OUTDOOR_NOT_INSTANCE = {'Deadwind Pass'}


HOTFIX_LOG = os.path.join('C:/Program Files (x86)/World of Warcraft/_forever_/Logs', 'Hotfix.log')


def hotfix_items(previous):
    """ItemSparse rows the game received as hotfixes at its last login (Hotfix.log), plus the earlier list."""
    found = set(previous)
    if os.path.exists(HOTFIX_LOG):
        with open(HOTFIX_LOG, encoding='utf-8', errors='replace') as f:
            for line in f:
                if ' Table ItemSparse RecID ' in line and line.rstrip().endswith('VALIDATION_RESULT_VALID'):
                    found.add(int(line.split(' Table ItemSparse RecID ')[1].split()[0]))
    return sorted(found)


def main():
    build = json.loads(get('https://wago.tools/api/builds'))['wowf'][0]['version']

    def table(name):
        return list(csv.DictReader(io.StringIO(get(f'https://wago.tools/db2/{name}/csv?build={build}'))))

    effect_spell = {r['ID']: int(r['SpellID']) for r in table('ItemEffect')}
    item_spells = defaultdict(set)
    for r in table('ItemXItemEffect'):
        if r['ItemEffectID'] in effect_spell:
            item_spells[int(r['ItemID'])].add(effect_spell[r['ItemEffectID']])

    learns, creates = defaultdict(set), defaultdict(set)
    for r in table('SpellEffect'):
        if r['Effect'] == EFFECT_LEARN_SPELL:
            learns[int(r['SpellID'])].add(int(r['EffectTriggerSpell']))
        elif r['Effect'] == EFFECT_CREATE_ITEM and int(r['EffectItemType']) > 0:
            creates[int(r['EffectItemType'])].add(int(r['SpellID']))

    # spell -> items whose use casts it, directly or by teaching it
    spell_items = defaultdict(set)
    for item, spells in item_spells.items():
        for s in spells:
            spell_items[s].add(item)
            for taught in learns.get(s, ()):
                spell_items[taught].add(item)

    mount_rows = table('Mount')
    mounts = {int(r['ID']): sorted(spell_items.get(int(r['SourceSpellID']), ())) for r in mount_rows}
    mount_names = {int(r['ID']): r['Name_lang'] for r in mount_rows}  # English: generate_data.py groups them by family
    # Mount flag 0x40: the Mount Journal leaves it out until learned (Collector lists it itself)
    journal_hidden = sorted(int(r['ID']) for r in mount_rows if int(r['Flags'] or 0) & 0x40)
    # Mount flag 0x4: the Mount Journal leaves it out when the player's faction doesn't match
    journal_faction = sorted(int(r['ID']) for r in mount_rows if int(r['Flags'] or 0) & 0x4)
    # Each mount's speed: 40 normal (Apprentice Riding), 60 fast (Journeyman), from its type's capabilities
    # (their speed aura: "Standard" or "Epic Ground Mount"); a mount that scales has both
    aura_names = {r['ID']: r['Name_lang'] for r in table('SpellName')}
    capability = {r['ID']: (60 if 'Epic' in aura_names.get(r['ModSpellAuraID'], '') else 40) for r in table('MountCapability')}
    type_speeds = defaultdict(set)
    for r in table('MountTypeXCapability'):
        if r['MountCapabilityID'] in capability:
            type_speeds[r['MountTypeID']].add(capability[r['MountCapabilityID']])
    mount_riding = {int(r['ID']): sorted(type_speeds[r['MountTypeID']]) for r in mount_rows if r['MountTypeID'] in type_speeds}
    species = table('BattlePetSpecies')
    pets = {int(r['ID']): sorted(spell_items.get(int(r['SummonSpellID']), ())) for r in species}
    # Pet families: Forever files nearly every pet as Critter. Retail's family for the same species
    # (where retail has it) is kept beside Forever's; generate_data.py picks (manual_sources.json's
    # pet_families first). Families are PetTypeEnum: 0 Humanoid ... 9 Mechanical.
    retail_build = json.loads(get('https://wago.tools/api/builds'))['wow'][0]['version']
    retail = {int(r['ID']): int(r['PetTypeEnum']) for r in csv.DictReader(io.StringIO(
        get(f'https://wago.tools/db2/BattlePetSpecies/csv?build={retail_build}')))}
    pet_families = {int(r['ID']): [int(r['PetTypeEnum']), retail.get(int(r['ID']), -1)] for r in species}
    toys = sorted(int(r['ItemID']) for r in table('Toy'))
    ima = table('ItemModifiedAppearance')
    appearances = sorted({int(r['ItemID']) for r in ima if r['TransmogSourceTypeEnum'] not in NOT_COLLECTABLE})
    # each appearance item's look (ItemAppearanceID, the first one), to find the items that share one
    item_look = {}
    for r in ima:
        if r['TransmogSourceTypeEnum'] not in NOT_COLLECTABLE:
            item_look.setdefault(int(r['ItemID']), int(r['ItemAppearanceID']))
    items = {int(r['ID']): r for r in table('Item')}

    spell_skill = defaultdict(set)
    for r in table('SkillLineAbility'):
        if int(r['SkillLine']) in PROFESSIONS:
            spell_skill[int(r['Spell'])].add(int(r['SkillLine']))
    wanted = set(appearances) | set(toys) | {i for v in mounts.values() for i in v} | {i for v in pets.values() for i in v}
    crafted = {}
    for item in wanted:
        skills = sorted({k for s in creates.get(item, ()) for k in spell_skill.get(s, ())})
        if skills:
            crafted[item] = skills
    sparse = table('ItemSparse')
    old = json.load(open(OUT, encoding='utf-8')) if os.path.exists(OUT) else {}
    hotfixed = hotfix_items(old.get('hotfix_items', []))
    base_released = {int(r['ID']) for r in sparse}
    released = base_released | set(hotfixed)

    # Reputation an item needs: {itemID: [factionID, standing 0 Hated .. 7 Exalted]}, and faction names
    reputation = {int(r['ID']): [int(r['MinFactionID']), int(r['MinReputation'])] for r in sparse
                  if int(r['MinFactionID'] or 0) > 0}
    factions = {int(r['ID']): r['Name_lang'] for r in table('Faction')}
    # Item sets (AtlasLoot's set tables name them by ID): {setID: [name, [itemIDs]]}
    item_sets = {int(r['ID']): [r['Name_lang'], [int(r['ItemID_%d' % i]) for i in range(17) if int(r['ItemID_%d' % i] or 0) > 0]]
                 for r in table('ItemSet')}

    # Dungeons and raids: {mapID: [name, 1 dungeon / 2 raid]}, and which instance each zone is in
    # ({areaID: mapID}); Forever's new instances have no world map, so this is how they're named.
    instances = {int(r['ID']): [r['MapName_lang'], int(r['InstanceType'])] for r in table('Map')
                 if r['InstanceType'] in ('1', '2')}
    # Some instance zones are filed under the outdoor continent (Blackrock Depths, Onyxia's Lair):
    # those are matched by name.
    by_name = {}
    for m, (name, kind) in instances.items():
        by_name.setdefault(name.lower(), m)
    for area_name, instance_name in INSTANCE_ALIASES.items():
        if instance_name.lower() in by_name: by_name[area_name.lower()] = by_name[instance_name.lower()]
    for name in OUTDOOR_NOT_INSTANCE:
        by_name.pop(name.lower(), None)
    instance_areas = {}
    for r in table('AreaTable'):
        if int(r['ContinentID']) in instances:
            instance_areas[int(r['ID'])] = int(r['ContinentID'])
        elif r['AreaName_lang'].lower() in by_name:
            instance_areas[int(r['ID'])] = by_name[r['AreaName_lang'].lower()]

    # Armor appearances per collection category, for counting by armor type (the game's own counts
    # ignore the class picked in the Appearances class menu for armor):
    # {category: [[appearanceID, armor subclass (0 none, 1 cloth .. 4 plate), [sourceIDs]], ...]}
    armor_visuals = defaultdict(lambda: {'sub': None, 'sources': []})
    for r in ima:
        if r['TransmogSourceTypeEnum'] in NOT_COLLECTABLE: continue
        item = items.get(int(r['ItemID']))
        if not item or int(r['ItemID']) not in released or item['ClassID'] != '4': continue
        category = ARMOR_CATEGORY.get(int(item['InventoryType']))
        if not category: continue
        sub = int(item['SubclassID']) if int(item['SubclassID']) in (1, 2, 3, 4) else 0
        if category in NO_ARMOR_TYPE: sub = 0
        v = armor_visuals[(category, int(r['ItemAppearanceID']))]
        v['sub'] = sub if v['sub'] is None else min(v['sub'], sub)
        v['sources'].append(int(r['ID']))
    armor = defaultdict(list)
    for (category, visual), v in sorted(armor_visuals.items()):
        armor[category].append([visual, v['sub'], sorted(v['sources'])])
    # each appearance item's source (ItemModifiedAppearance ID, the plain version) and Appearances
    # category, for showing in the tab the looks it leaves out (it can't tell them for an item it
    # hasn't loaded yet)
    item_source, item_category = {}, {}
    for r in ima:
        if r['TransmogSourceTypeEnum'] in NOT_COLLECTABLE: continue
        i = int(r['ItemID'])
        if i not in item_source or r['ItemAppearanceModifierID'] == '0':
            item_source[i] = int(r['ID'])
        item = items.get(i)
        if item and i not in item_category:
            inv = int(item['InventoryType'])
            if item['ClassID'] == '2':
                category = WEAPON_CATEGORY.get(int(item['SubclassID']))
            else:
                category = OFFHAND_CATEGORY.get(inv) or ARMOR_CATEGORY.get(inv)
            if category: item_category[i] = category
    unreleased = sorted(i for i in wanted if i not in released)
    # Bind-on-equip, uncommon or better appearance items: the candidates for world drops
    sparse_by_id = {int(r['ID']): r for r in sparse}
    boe = sorted(i for i in set(appearances) if i in sparse_by_id and sparse_by_id[i]['Bonding'] == '2'
                 and int(sparse_by_id[i]['OverallQualityID']) >= 2)
    professions = {int(r['ID']): r['DisplayName_lang'] for r in table('SkillLine') if int(r['ID']) in PROFESSIONS}
    era_build = json.loads(get('https://wago.tools/api/builds'))['wow_classic_era'][0]['version']
    # Names for every item the build's files lack, hotfixed ones too: a hotfix row can still arrive late
    nameless = {i for i in wanted if i not in base_released} & set(appearances)
    item_names = {int(r['ID']): [r['Display_lang'], int(r['OverallQualityID'])]
                  for r in csv.DictReader(io.StringIO(get(f'https://wago.tools/db2/ItemSparse/csv?build={era_build}')))
                  if int(r['ID']) in nameless and r['Display_lang']}

    wanted_rep = {i: v for i, v in reputation.items() if i in wanted}
    data = {'boe': boe, 'reputation': wanted_rep, 'factions': factions, 'item_sets': item_sets,
            'instances': instances, 'instance_areas': instance_areas,
            'build': build, 'mounts': mounts, 'mount_names': mount_names, 'journal_hidden': journal_hidden, 'journal_faction': journal_faction, 'mount_riding': mount_riding, 'pets': pets, 'pet_families': pet_families, 'toys': toys, 'appearances': appearances,
            'crafted': crafted, 'professions': professions, 'unreleased': unreleased, 'armor': armor,
            'hotfix_items': [i for i in hotfixed if i in wanted],
            'item_names': item_names, 'item_look': item_look, 'item_source': item_source, 'item_category': item_category}
    with open(OUT, 'w', encoding='utf-8', newline='\n') as f:
        json.dump(data, f, indent=0, sort_keys=True)
    print(f'Forever build {build}: {len(mounts)} mounts, {len(pets)} pets, {len(toys)} toys, '
          f'{len(appearances)} appearance items, {len(crafted)} crafted, '
          f'{len(item_names)} of {len(nameless)} nameless appearance items named from Classic Era')


if __name__ == '__main__':
    main()
