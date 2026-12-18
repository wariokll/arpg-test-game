#!/usr/bin/env python3
"""Compare separately executed, privately cloned Ward viewport readings."""
import argparse
import json
from pathlib import Path


def check(ok, *info):
    if not ok:
        raise ValueError(info)


def read(path):
    return json.loads(path.read_bytes())


def compare(root):
    pairs = 0
    size_pairs = {}
    for w in (800, 1024):
        batches = {}
        free = []
        for mode in ('early', 'late', 'latepad'):
            a, b = [read(root / lane / f'{mode}{w}' / 'ward_study_scope_a' / 'footer.json')
                    for lane in ('finalA', 'finalB')]
            check(a['size'] == b['size'] == [w, 600 if w == 800 else 720], mode, w)
            check(a['rows'].keys() == b['rows'].keys(), mode, w, 'coverage')
            batches[mode] = b['rows']
            for tick, old in a['rows'].items():
                row = b['rows'][tick]
                for k, v in old.items():
                    if k not in ('ward', 'hint'):
                        check(v == row[k], mode, w, tick, k)
                hint, ward = row['hint'], row['ward']
                expected = ('Ходьба: левый стик / крестовина   ·   Прицел: правый стик' if row['pad']
                            else 'Ходьба: WASD / стрелки   ·   Прицел: мышь')
                check(hint['text'] == expected and not old['ward'] and old['hint']['text'].startswith('Заслон'),
                      mode, w, tick, 'restored standard input hint')
                check(hint['font'] == ward['font'] == 13 and ward['focus'] == 0 and ward['mouse'] == 2,
                      mode, w, tick, 'separate passive status')
                check(ward['text'].startswith('Заслон [RB]' if row['pad'] else 'Заслон [G]'),
                      mode, w, tick, 'current device')
                energy = row['state']['ward_study']['energy']
                check(f'·   {energy}/6   ·' in ward['text'], mode, w, tick, 'actual charge')
                h, s = hint['rect'], ward['rect']
                check(h[1] == s[1] and h[3] == s[3] == old['hint']['rect'][3]
                      and h[0]+h[2] <= s[0] and s[0]+s[2] <= w and h[1]+h[3] <= b['size'][1],
                      mode, w, tick, 'same one-line layout')
                free.append(s[0]+s[2]-h[0]-12-hint['min'][0]-ward['min'][0])
                pairs += 1
        e, l, p = (batches[m] for m in ('early', 'late', 'latepad'))
        text = lambda lane, t: lane[str(t)]['ward']['text']
        check('Взводится' in text(e, 1) and 'На поле' in text(e, 5), w, 'actual arming boundary')
        check(e['52']['state']['hp'] == 12 and 'Удар остановлен' in text(e, 52)
              and any(v['kind'] == 'ward_block' for v in e['52']['events'])
              and 'Удар остановлен' not in text(e, 51)
              and 'Удар остановлен' in text(e, 81) and 'Удар остановлен' not in text(e, 82)
              and e['52']['pad'] and not e['54']['pad'], w, 'confirmed only; finite note; mouse mode')
        for q in (l, p):
            check('Взводится; поздно для удара' in text(q, 35)
                  and 'На поле; поздно для удара' in text(q, 39)
                  and q['52']['state']['hp'] == 6 and
                  not any(v['kind'] == 'ward_block' for v in q['52']['events'])
                  and all('Удар остановлен' not in v['ward']['text'] for v in q.values()),
                  w, 'late warning is not deflected')
        check(p['35']['pad'] and 'Заслон [RB]' in text(p, 35), w, 'longest occupied layout actually exercised')
        size_pairs[str(w)] = {'samples':len(free),'minimum_horizontal_spare':min(free)}
    return {'paired_viewport_frames':pairs, 'sized':size_pairs}


if __name__ == '__main__':
    a=argparse.ArgumentParser()
    a.add_argument('capture_parent',type=Path)
    p=a.parse_args().capture_parent
    print(json.dumps(compare(p),indent=2))
