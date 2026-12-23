"""Splits delivery scenarios 70/30 with a fixed seed. Rare tags are shared out first, so both sides cover each. Run once."""
import json, random, collections
d = json.load(open('tool/corpus/delivery_all.json'))
random.Random(20261223).shuffle(d)
total = collections.Counter(t for s in d for t in s['tags'])
d.sort(key=lambda s: min((total[t] for t in s['tags']), default=99))
held, have = [], collections.Counter()
want = round(len(d) * .3)
for s in d:
    if len(held) < want and any(have[t] < round(total[t] * .3) for t in s['tags']):
        held.append(s); have.update(s['tags'])
ids = {s['id'] for s in held}
for name, rows in (('design', [s for s in d if s['id'] not in ids]), ('heldout', held)):
    json.dump(sorted(rows, key=lambda s: s['id']), open(f'tool/corpus/delivery_{name}.json', 'w'), ensure_ascii=False, indent=1)
    n = [m for s in rows for m in s['messages']]
    print(name, len(rows), 'scenarios', len(n), 'messages', sum(len(s['parcels']) for s in rows), 'parcels')
print('tags with none held back:', [t for t in total if not have[t]])
