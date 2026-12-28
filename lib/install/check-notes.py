#!/usr/bin/env python3
"""Check dual-stream footnote/endnote placement and endnote label resolution."""
import re
import sys
from pathlib import Path

from pypdf import PdfReader

root = Path(sys.argv[1])
log = (root / 'notes-regression.log').read_text()
assert 'undefined references' not in log.lower(), 'unresolved note references'

pdf = PdfReader(root / 'notes-regression.pdf')
pages = [page.extract_text() for page in pdf.pages]
assert len(pages) == 3, f'expected 3 pages, got {len(pages)}'

def page_of(token):
    found = [i for i, p in enumerate(pages, 1) if token in re.sub(r'\s+', '', p)]
    assert len(found) == 1, (token, found)
    return found[0]

# Footnotes remain on their originating pages; endnotes collect at \printnotes.
assert page_of('FOOTNOTEONE') == 1
assert page_of('FOOTNOTETWO') == 2
assert page_of('ENDNOTEONE') == 3
assert page_of('ENDNOTETWO') == 3

compact = re.sub(r'\s+', '', '\n'.join(pages))
for expected in ('FNREFONE=1', 'ENREFONE=i', 'FNREFTWO=2', 'ENREFTWO=ii'):
    assert expected in compact, f'missing {expected} in {compact!r}'

aux = (root / 'notes-regression.aux').read_text()
assert '\\newlabel{fn-first}{{1}' in aux, aux
assert '\\newlabel{en-first}{{i}' in aux, aux
assert '\\newlabel{fn-second}{{2}' in aux, aux
assert '\\newlabel{en-second}{{ii}' in aux, aux
print('Notes PDF: dual footnote/endnote streams and Roman endnote labels passed.')
