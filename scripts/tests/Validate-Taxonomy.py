"""Verify migration conservation and the generated publish boundary."""
import hashlib
import json
import re
import sys
from collections import Counter
from pathlib import Path

site = Path(__file__).resolve().parents[2]
backup = Path(sys.argv[1])
vault = Path('D:/wp/ctf')
mapping = json.loads((backup/'migration.json').read_text(encoding='utf-8'))
roots = json.loads((site/'data/publish-roots.json').read_text(encoding='utf-8'))

def without_destinations(text):
    return re.sub(r'(!?\[[^\]\n]*\]\()(<[^>\n]+>|[^)\s]+)(\))', r'\1DEST\3', text)

untouched = 0
for original in (backup/'vault').rglob('*.md'):
    old = original.relative_to(backup/'vault').as_posix()
    current = vault/mapping.get(old, old)
    assert current.is_file(), f'Missing source: {old}'
    if old in mapping:
        assert without_destinations(current.read_text(encoding='utf-8-sig')) == without_destinations(original.read_text(encoding='utf-8-sig')), f'Body changed: {old}'
        assert not (vault/old).exists(), f'Old note still present: {old}'
    else:
        assert current.read_bytes() == original.read_bytes(), f'Excluded note changed: {old}'
        untouched += 1

content = site/'content/knowledge'
assert {p.name for p in content.iterdir() if p.is_dir()} == set(roots)
published = [p for p in content.rglob('*.md') if p.name != '_index.md']
assert len(published) == len(mapping)
assert not list((site/'static').rglob('*.md')), 'Markdown leaked through assets'
index = json.loads((site/'public/index.json').read_text(encoding='utf-8'))
assert len(index) == len(mapping), 'Search index count differs'
for item in index:
    assert item.get('title'), 'Missing search title'
    assert '/knowledge/' in item['permalink']
aliases = json.loads((site/'data/notealiases.json').read_text(encoding='utf-8'))
assert len(aliases) == len(mapping)
assert all('aliases:' in (content/key).read_text(encoding='utf-8-sig') for key in aliases)
print(f'PASS: {len(mapping)} moved notes retain content; {untouched} excluded notes byte-identical; six roots; search and aliases complete; no Markdown in assets')
print(Counter(p.relative_to(content).parts[0] for p in published))
