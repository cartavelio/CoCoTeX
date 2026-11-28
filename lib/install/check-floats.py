#!/usr/bin/env python3
"""Check generated-package PDF behavior against the synthetic fixture's contract."""
import re
import sys
from pathlib import Path

from pypdf import PdfReader

root = Path(sys.argv[1])
log = (root / 'float-regression.log').read_text()
assert not any(warning in log for warning in (
    'destination with the same identifier', 'ignoring duplicate destination'
)), 'duplicate destinations'
assert 'undefined references' not in log, 'unresolved clickable references'
pdf = PdfReader(root / 'float-regression.pdf')
pages = [page.extract_text() for page in pdf.pages]
text = '\f'.join(pages)

def page_of(token):
    # PDF extractors may insert whitespace between kerned glyphs.
    found = [i for i, p in enumerate(pages, 1) if token in re.sub(r'\s+', '', p)]
    assert len(found) == 1, (token, found)
    return found[0]

# Every row and cell must survive, in order, across at least three pages.
assert re.findall(r'ROW\d{3}', text) == [f'ROW{i:03}' for i in range(1, 81)]
assert re.findall(r'CELL\d{3}', text) == [f'CELL{i:03}' for i in range(1, 81)]
assert page_of('ROW080') - page_of('ROW001') >= 2
assert text.count('HEADERLEFT') >= 3
for token in ['LONGCAPTION', 'BOTTOMCAPTION', 'BOTTOMBODY', 'PARENTCAPTION',
              'CHILDCAPTIONA', 'CHILDCAPTIONB', 'CHILDBODYA', 'CHILDBODYB',
              'UNNUMBEREDCAPTION', 'UNNUMBEREDBODY', 'UNLISTEDCAPTION',
              'UNLISTEDBODY', 'FALLBACKCAPTION', 'FALLBACKBODY']:
    page_of(token)

# Parse TeX's persisted brace groups, including nested caption components.
def groups(value):
    result = []
    depth = 0
    for i, char in enumerate(value):
        if char == '{':
            if depth == 0:
                start = i + 1
            depth += 1
        elif char == '}':
            depth -= 1
            if depth == 0:
                result.append(value[start:i])
    return result

aux = (root / 'float-regression.aux').read_text()
labels = {}
entries = {}
for line in aux.splitlines():
    if line.startswith('\\newlabel{'):
        name, fields = groups(line)[:2]
        labels[name] = groups(fields)
    if line.startswith('\\@writefile{') and '\\tpContentsline' in line:
        record = groups(groups(line)[1])
        entries[record[1]] = record[2:4]

destinations = pdf.named_destinations
links = [a.get_object() for page in pdf.pages for a in page.get('/Annots', [])]
link_targets = [str(a.get('/Dest', a.get('/A', {}).get('/D', ''))) for a in links]
for name, token in [('long', 'LONGCAPTION'), ('bottom', 'BOTTOMBODY'),
                    ('parent', 'PARENTCAPTION'), ('childa', 'CHILDCAPTIONA'),
                    ('childb', 'CHILDCAPTIONB'), ('fallback', 'FALLBACKCAPTION')]:
    fields = labels[name]
    href = fields[3]
    assert href in destinations, (name, href)
    assert href in link_targets, ('missing clickable annotation', name)
    assert pdf.get_destination_page_number(destinations[href]) + 1 == page_of(token), name
    matching = [v for k, v in entries.items() if token in k]
    # BOTTOMBODY is content; its corresponding list entry contains BOTTOMCAPTION.
    if name == 'bottom':
        matching = [v for k, v in entries.items() if 'BOTTOMCAPTION' in k]
    assert len(matching) == 1, (name, matching)
    assert int(matching[0][0]) == page_of(token), (name, matching)
assert labels['long'][1] == str(page_of('ROW001'))
assert 'absent' not in labels, 'unnumbered float unexpectedly became referencable'
assert not any('UNLISTEDCAPTION' in k for k in entries), 'nolist ignored'
print('Float PDF: unique modern/fallback destinations, six clickable references, first-page lists, captions/subfloats, 80 rows/cells and absent-number/nolist controls passed.')
