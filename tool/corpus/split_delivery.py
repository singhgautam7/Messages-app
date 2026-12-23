"""How delivery_design.json and delivery_heldout.json were split: 70/30, fixed seed, every tag held back at least once
where it has two scenarios. Run once; running it again on the same scenarios gives the same split."""
import json, random, collections
C = 'tool/corpus/delivery_%s.json'
d = sorted((s for n in ('design', 'heldout') for s in json.load(open(C % n))), key=lambda s: s['id'])
random.Random(20261223).shuffle(d)
total = collections.Counter(t for s in d for t in set(s['tags']))
want, held, have = round(len(d) * .3), {}, collections.Counter()
def hold(s): held[s['id']] = s; have.update(set(s['tags']))
for t in sorted(total, key=lambda t: (total[t], t)):
    if total[t] > 1 and not have[t]: hold(next(s for s in d if t in s['tags']))
hindi = lambda s: any('\u0900' <= c <= '\u097f' for m in s['messages'] for c in m['body'])
for s in sorted(d, key=lambda s: not hindi(s)):
    if len(held) < want and s['id'] not in held: hold(s)
for name, rows in (('design', [s for s in d if s['id'] not in held]), ('heldout', list(held.values()))):
    json.dump(sorted(rows, key=lambda s: s['id']), open(C % name, 'w'), ensure_ascii=False, indent=1)
    print(name, len(rows), 'scenarios', sum(len(s['messages']) for s in rows), 'messages', sum(len(s['parcels']) for s in rows), 'parcels',
          'langs', sum(any('\u0900' <= c <= '\u097f' for c in m['body']) for s in rows for m in s['messages']), 'Hindi')
dt = collections.Counter(t for s in d if s['id'] not in held for t in set(s['tags']))
print('not held back:', [(t, total[t]) for t in total if not have[t]], 'not in design:', [(t, total[t]) for t in total if not dt[t]])
