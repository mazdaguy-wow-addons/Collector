"""Refreshes tools/game_data.json from WoW Forever's own game tables (wago.tools, latest Forever build).

What it records, by the IDs the Collections window uses:
  mounts      mountID -> items that teach the mount's spell
  pets        speciesID -> items that teach or summon the pet
  toys        toy itemIDs
  appearances itemIDs with a collectable appearance (not "can't collect" / "not valid for transmog")
  crafted     itemID -> profession skill lines whose recipes create it
  professions skill line -> name
  unreleased  items above that Forever hasn't released (no ItemSparse row: the client knows nothing of them)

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

    mounts = {int(r['ID']): sorted(spell_items.get(int(r['SourceSpellID']), ())) for r in table('Mount')}
    pets = {int(r['ID']): sorted(spell_items.get(int(r['SummonSpellID']), ())) for r in table('BattlePetSpecies')}
    toys = sorted(int(r['ItemID']) for r in table('Toy'))
    appearances = sorted({int(r['ItemID']) for r in table('ItemModifiedAppearance')
                          if r['TransmogSourceTypeEnum'] not in NOT_COLLECTABLE})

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
    released = {int(r['ID']) for r in table('ItemSparse')}
    unreleased = sorted(i for i in wanted if i not in released)
    professions = {int(r['ID']): r['DisplayName_lang'] for r in table('SkillLine') if int(r['ID']) in PROFESSIONS}

    data = {'build': build, 'mounts': mounts, 'pets': pets, 'toys': toys, 'appearances': appearances,
            'crafted': crafted, 'professions': professions, 'unreleased': unreleased}
    with open(OUT, 'w', encoding='utf-8', newline='\n') as f:
        json.dump(data, f, indent=0, sort_keys=True)
    print(f'Forever build {build}: {len(mounts)} mounts, {len(pets)} pets, {len(toys)} toys, '
          f'{len(appearances)} appearance items, {len(crafted)} crafted')


if __name__ == '__main__':
    main()
