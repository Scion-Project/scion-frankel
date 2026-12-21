#!/usr/bin/env python3
# SPDX-License-Identifier: MIT-0
"""The previous start's kernel console out of an Android bug report: run.sh's way to the run's log on a phone without root.

usage: last-kmsg.py bugreport.zip > console.txt

dumpstate writes the file as one section of the report's main text: a line "------ LAST KMSG (<path>) ------", the
file, and the next section's "------ ..." line (or a "*** ... ***" line where it could not read the file). Exit 1 with
nothing written if the report has no such section or the section is empty.
"""
import re
import sys
import zipfile

HEAD = re.compile(r'^------ LAST KMSG \((.*)\) ------\s*$')
NEXT = re.compile(r'^------ ')


def last_kmsg(text):
    out, inside = [], False
    for line in text.splitlines():
        if not inside:
            inside = bool(HEAD.match(line))
            continue
        if NEXT.match(line):
            break
        out.append(line)
    while out and not out[-1].strip():
        out.pop()
    if not out or all(line.startswith('*** ') for line in out if line.strip()):
        return None
    return '\n'.join(out) + '\n'


def main(argv):
    if len(argv) != 2:
        sys.exit(__doc__)
    with zipfile.ZipFile(argv[1]) as z:
        names = [n for n in z.namelist() if re.fullmatch(r'bugreport-[^/]*\.txt', n)] or \
                [n for n in z.namelist() if n.endswith('.txt') and '/' not in n and n != 'version.txt']
        for name in names:
            found = last_kmsg(z.read(name).decode('utf-8', 'replace'))
            if found:
                sys.stdout.write(found)
                return 0
    sys.stderr.write('last-kmsg: no LAST KMSG section with anything in it in %s\n' % argv[1])
    return 1


if __name__ == '__main__':
    sys.exit(main(sys.argv))
