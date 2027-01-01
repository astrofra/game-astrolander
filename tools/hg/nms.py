"""Reader for the text NML subset used in the Astrolander NMS scenes."""
from functools import lru_cache
from pathlib import Path
import re


class Tag:
    def __init__(self, name, value=None):
        self.name = name
        self.value = value
        self.children = []

    def all(self, name):
        return [c for c in self.children if c.name == name]

    def __getitem__(self, name):
        return next((c for c in self.children if c.name == name), EMPTY)

    def get(self, name, default=None):
        child = self[name]
        return default if child is EMPTY else child.value

    def vector(self, key, default=0):
        return [self[key].get(axis, default) for axis in 'XYZ']


EMPTY = Tag('')
TOKEN = re.compile(r'<([^<>=\s]+)(?:(=)("[^"]*"|[^<>\s]+)?)?(>)?')


def scalar(value):
    if value.startswith('"'):
        return value[1:-1]
    if value in ('True', 'False'):
        return value == 'True'
    try:
        return int(value)
    except ValueError:
        return float(value)


@lru_cache(None)
def read(path):
    stack = [Tag('root')]
    for i, line in enumerate(Path(path).read_text('latin1').splitlines(), 1):
        line = line.strip()
        if not line:
            continue
        if line == '>':
            stack.pop()
            continue
        m = TOKEN.fullmatch(line)
        if not m:
            raise ValueError(f'{path}:{i} invalid tag {line[:100]}')
        name, _, value, end = m.groups()
        tag = Tag(name, scalar(value) if value else True)
        stack[-1].children.append(tag)
        if not end:
            stack.append(tag)
    if len(stack) != 1 or stack[0]['Scene'] is EMPTY:
        raise ValueError(f'{path}: malformed scene')
    return stack[0]['Scene']


def params(script):
    return {p.get('Id'): p.get('Value') for p in script['ParmList'].all('Parm')}


def items(scene):
    links = {a.get('Item'): a.get('Link') for a in scene['Links'].all('Link')}
    for entry in scene['Items'].children:
        meta = entry['MItem']
        detail = entry if entry.name == 'Instance' else entry[entry.name[1:]]
        item = detail['Item']
        uid = meta.get('UId')
        script = meta['ScriptedObject']['ScriptUnit']
        body = meta['PhysicItem']
        yield dict(id=uid, parent=links.get(uid), name=meta.get('Id', ''),
                   kind=entry.name, active=meta.get('Active', False), helper=meta.get('Helper', False),
                   template=entry.get('Template'), model=detail.get('Geometry'),
                   pos=item.vector('Position'), rot=item.vector('Rotation'), scl=item.vector('Scale', 1),
                   script=script.get('Class'), params=params(script), mode=body.get('Mode'),
                   zoom=detail.get('ZoomFactor'), shapes=body['Shapes'].all('PhysicShape'))
