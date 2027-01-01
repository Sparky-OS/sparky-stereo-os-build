#!/usr/bin/python3
# Copyright 2026 Daniel Ramos (Capitain Jack), GPL-3.0-or-later.
"""Immutable publisher terms in ordinary per-profile debconf templates."""
import hashlib

# debconf hands a front end each text as one line and writes it in pieces of
# 8192 bytes. KDE's front end takes a piece for the whole line: the licence is
# cut, or its window stands without it. So a longer text is asked in parts, each
# in one piece: PACKAGE/licence, PACKAGE/licence-2, ... The rest of the 8192 is
# for the command and the question's name before the text.
PART = 7900


def weight(line):
    """The most bytes a line of a template can have in debconf's line: a line end, or a blank line's two, is written as \\n."""
    return len(line.encode()) + 4


def split(lines, first):
    """The lines in parts of at most PART bytes, the first one of at most `first`; cut at the last blank line where there is one."""
    parts, room = [], first
    while sum(map(weight, lines)) > room:
        used = end = 0
        while used + weight(lines[end]) <= room:
            used += weight(lines[end]); end += 1
        blank = [i for i in range(1, end) if not lines[i]]
        cut = blank[-1] if blank else end
        if not cut:raise ValueError('A line of the publisher terms is longer than a part')
        parts.append(lines[:cut])
        lines = lines[cut:]
        while lines and not lines[0]:lines = lines[1:]
        room = PART
    return parts + [lines]


def render(profile, licences, messages):
    bodies=[]
    for item in profile['licences']:
        raw=(licences/item['file']).read_bytes()
        if hashlib.sha256(raw).hexdigest()!=item['sha256']:raise ValueError(item['file'])
        bodies.append(item['name']+'\n'+item['url']+'\n'+raw.decode('utf-8'))
    legal='\n\n'.join(bodies)
    if '${' in legal:raise ValueError('Literal template variable in publisher terms')
    notes={code:note.splitlines()+[''] for code,note in profile.get('licence_notes',{}).items()}
    if any(line=='.' for lines in [legal.splitlines(),*notes.values()] for line in lines):raise ValueError('Literal paragraph marker in publisher terms')
    # The same cuts in every language: the longest note decides how much of the licence stands beside it.
    parts=split(legal.splitlines(),PART-max([sum(map(weight,lines)) for lines in notes.values()],default=0))
    def description(code,number):
        title=profile['title']+('' if len(parts)==1 else ' (%d/%d)'%(number,len(parts)))
        lines=(notes.get(code,[]) if number==1 else [])+parts[number-1]
        return title+'\n'+''.join(' '+(line if line else '.')+'\n' for line in lines)
    text=''
    for number in range(1,len(parts)+1):
        text+='Template: '+profile['package']+'/licence'+('' if number==1 else '-%d'%number)+'\nType: note\nDescription: '+description('en',number)
        for code in notes if number==1 else []:
            if code!='en':text+='Description-'+code+': '+description(code,number)
        text+='\n'
    text+='Template: '+profile['package']+'/consent\nType: boolean\nDefault: false\n'
    for code,words in messages.items():
        text+='Description'+('' if code=='en' else '-'+code)+': '+words['consent']+'\n '+profile['title']+'\n'
    return text
