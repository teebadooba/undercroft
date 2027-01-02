#!/usr/bin/env python3
"""Rewrites game/data/content.json with one skill, relic, villain move and so on per line, so that a change
to one number shows as one changed line. Run it after editing the file by hand: tools/tidy-content.py"""
import json, os, sys
path = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'game', 'data', 'content.json')

def short(v):
    return json.dumps(v, ensure_ascii=False, separators=(', ', ': '))

def lay(v, depth):
    pad = ' ' * (2 * depth)
    line = short(v)
    if len(line) <= 150 or not isinstance(v, (list, dict)) or not v:
        return line
    if isinstance(v, list):
        return '[\n' + ',\n'.join(pad + '  ' + lay(x, depth + 1) for x in v) + '\n' + pad + ']'
    return '{\n' + ',\n'.join(pad + '  ' + json.dumps(k) + ': ' + lay(x, depth + 1) for k, x in v.items()) + '\n' + pad + '}'

def tidy(data):
    return '{\n' + ',\n'.join('  ' + json.dumps(k) + ': ' + lay(v, 1) for k, v in data.items()) + '\n}\n'

if __name__ == '__main__':
    data = json.load(open(path, encoding='utf-8'))
    open(path, 'w', encoding='utf-8').write(tidy(data))
