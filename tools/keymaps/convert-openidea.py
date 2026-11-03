#!/usr/bin/env python3
"""Convert OpenIDEA's keymap tables (TypeScript objects mapping action ids
to key strokes) into Hexagram's .keymap text format.

  python3 -I tools/keymaps/convert-openidea.py <openidea>/src/platform/keymaps <out dir>

OpenIDEA is Apache-2.0; the generated files carry that attribution.
Format: '#' comments, 'name:' and 'parent:' headers, then one line per
action: '<action id> = <binding> | <binding> ...'.
"""
import re, sys, os

SOURCES = {
    'intellij-windows': ('IntelliJ IDEA (Windows/Linux)', 'intellijWindows'),
    'intellij-macos': ('IntelliJ IDEA (macOS)', 'intellijMacos'),
}

def convert(src, dst, name, base):
    text = open(src).read()
    entries = re.findall(r'"([a-zA-Z]+\.[a-zA-Z0-9]+)":\s*\[([^\]]*)\]', text)
    lines = ['# Keymap: ' + name,
             '# Derived from OpenIDEA (https://github.com/l0ng-ai/openidea),',
             '# ' + os.path.basename(src) + ', Apache License 2.0.  Regenerate with',
             '# tools/keymaps/convert-openidea.py; do not edit by hand.',
             'name: ' + name]
    for action, raw in entries:
        strokes = re.findall(r'"([^"]*)"', raw)
        strokes = [s.replace('\\\\', '\\') for s in strokes if 'Button' not in s]
        if not strokes:
            continue
        lines.append(action + ' = ' + ' | '.join(strokes))
    open(dst, 'w').write('\n'.join(lines) + '\n')
    return len(entries)

src_dir, out_dir = sys.argv[1], sys.argv[2]
for key, (name, _) in SOURCES.items():
    n = convert(os.path.join(src_dir, key + '.ts'), os.path.join(out_dir, key + '.keymap'), name, key)
    print(key, n, 'actions')
