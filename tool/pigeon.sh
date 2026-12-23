#!/bin/bash
# Generates the channel code, then blanks every generated toString: those classes carry message text,
# and text must never reach a log. Run this, not `dart run pigeon`.
set -euo pipefail
cd "$(dirname "$0")/.."
DART=${DART:-$(sed -n 's/^flutter.sdk=//p' android/local.properties)/bin/dart}
"$DART" run pigeon --input pigeons/api.dart
python3 -I - <<'E2'
import re
p = 'lib/core/channel/api.g.dart'
s = open(p).read()
out, name, n = [], None, 0
lines = iter(s.split('\n'))
for l in lines:
    m = re.match(r'(?:sealed |final |abstract )*class (\w+)', l)
    if m: name = m[1]
    if re.match(r'  String toString\(\) \{', l):
        out.append(f"  String toString() => '{name}';"); n += 1
        while next(lines) != '  }': pass
        continue
    out.append(l)
open(p, 'w').write('\n'.join(out))
k = 'android/app/src/main/kotlin/com/grs/sms/channel/Api.g.kt'
s = open(k).read()
s, a = re.subn(r'  override fun toString\(\): String \{.*?\n  \}\n', '', s, flags=re.S)
out, name, m = [], None, 0
for l in s.split('\n'):
    out.append(l)
    d = re.match(r'data class (\w+)', l)
    if d: name = d[1]
    elif name and re.match(r'\)?.* ?\{$', l) and not l.startswith('  '):
        out.append(f'  override fun toString() = "{name}"'); m += 1; name = None
s = '\n'.join(out)
open(k, 'w').write(s)
total = len(re.findall(r'^data class ', s, flags=re.M))
assert m == total and m > 0, f'{m} of {total} Kotlin classes blanked'
assert n > 0
print(f'toString blanked: {n} Dart, {m} Kotlin')
E2
