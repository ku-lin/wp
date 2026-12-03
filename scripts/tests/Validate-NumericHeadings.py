"""Check that numeric article headings remain available in both TOCs.

Usage: python scripts/tests/Validate-NumericHeadings.py <Hugo destination>
"""
import sys
from collections import Counter
from html.parser import HTMLParser
from pathlib import Path


class ArticleParser(HTMLParser):
    def __init__(self):
        super().__init__()
        self.numeric_ids = []
        self.links = Counter()
        self.heading_id = None
        self.heading_text = ''

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag == 'h2':
            self.heading_id = attrs.get('id')
            self.heading_text = ''
        if tag == 'a' and attrs.get('href', '').startswith('#'):
            self.links[attrs['href'][1:]] += 1

    def handle_data(self, data):
        if self.heading_id is not None:
            self.heading_text += data

    def handle_endtag(self, tag):
        if tag == 'h2' and self.heading_id is not None:
            if self.heading_text.strip().rstrip('#').strip().isdigit():
                self.numeric_ids.append(self.heading_id)
            self.heading_id = None


page = Path(sys.argv[1]) / 'knowledge/ctf/web/基础/ctfshow/web入门/index.html'
parser = ArticleParser()
parser.feed(page.read_text(encoding='utf-8'))
assert parser.numeric_ids, 'Expected numeric h2 headings in Web入门'
missing = [heading for heading in parser.numeric_ids if parser.links[heading] < 3]
# Two TOCs plus the article heading's own permalink must all target the heading.
assert not missing, f'Numeric headings missing from one or both TOCs: {missing}'
print(f'PASS: {len(parser.numeric_ids)} numeric h2 headings linked in desktop and mobile TOCs.')
