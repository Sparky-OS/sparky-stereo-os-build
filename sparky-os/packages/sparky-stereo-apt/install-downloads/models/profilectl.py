#!/usr/bin/python3 -I
# Copyright 2026 Daniel Ramos (Capitain Jack), GPL-3.0-or-later.
"""Installer-owned, pinned model profiles. The package's debconf question owns consent."""
import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.parse
import urllib.request

class HttpsRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, request, fp, code, message, headers, new_url):
        if urllib.parse.urlsplit(new_url).scheme != 'https':
            raise ValueError('HTTPS')
        return super().redirect_request(request, fp, code, message, headers, new_url)


opener = urllib.request.build_opener(HttpsRedirect())
DATA = Path('/usr/share/sparky-install-models')
STATE = Path('/var/lib/sparky-install-models')
sys.path.insert(0, '/usr/lib/sparky-stereo-apt')
import sparky_install_downloads as notice


def words(key, **values):
    texts = json.loads((DATA / 'messages.json').read_text())
    return texts.get(notice.language(), texts['en'])[key].format(**values)


def profile(identifier, data=None):
    if not re.fullmatch(r'[a-z0-9][a-z0-9-]*', identifier):
        raise ValueError(identifier)
    p = json.loads(((data or DATA) / 'profiles' / (identifier + '.json')).read_text())
    if p['package'] != identifier or not re.fullmatch(r'[a-z0-9][a-z0-9+.-]*', p['package']):
        raise ValueError(identifier)
    root = Path(p['root'])
    if not root.is_absolute() or not str(root).startswith('/var/lib/') or '..' in root.parts:
        raise ValueError(p['root'])
    for f in p['files']:
        rel = Path(f['file'])
        if rel.is_absolute() or '..' in rel.parts or not re.fullmatch(r'[a-f0-9]{64}', f['sha256']):
            raise ValueError(f['file'])
        if urllib.parse.urlsplit(f['url']).scheme != 'https' or not isinstance(f['bytes'], int) or f['bytes'] <= 0:
            raise ValueError(f['file'])
    if p['download_bytes'] != sum(f['bytes'] for f in p['files']):
        raise ValueError(identifier)
    return p


def owned_directory(path):
    """Refuse a symbolic-link parent before any create or deletion."""
    path = Path(path)
    current = Path('/')
    for part in path.parts[1:]:
        current /= part
        if current.is_symlink():
            raise ValueError(str(current))
        current.mkdir(exist_ok=True, mode=0o755)
        st = current.stat()
        if st.st_uid != 0 or st.st_mode & 0o022:
            raise PermissionError(str(current))
    return path


def digest(path):
    h = hashlib.sha256()
    with path.open('rb') as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b''):
            h.update(block)
    return h.hexdigest()


def verified(path, artifact):
    return not path.is_symlink() and path.is_file() and path.stat().st_size == artifact['bytes'] and digest(path) == artifact['sha256']


def absent(p):
    """The files still to be fetched: what an update announces and transfers."""
    root = Path(p['root'])
    return [f for f in p['files'] if not verified(root / f['file'], f)]


def describe(p, missing):
    need = sum(f['bytes'] for f in missing)
    print(words('plan', profile=p['title'], size=notice.human(need)) if missing else words('present', profile=p['title']), flush=True)
    print(words('purge', package=p['package']), flush=True)
    for f in missing:
        print(f"{f['file']}: {f['bytes']} | {f['sha256']} | {f['url']}", flush=True)
    if not missing:
        return
    row = dict(package=p['package'], version=p['version'], size=need, source=missing[0]['url'])
    for line in notice.assess([row], question='not-asked')['text']:
        print(line, flush=True)


def licence_body(licence, data=None):
    body = ((data or DATA) / 'licences' / licence['file']).read_bytes()
    if licence.get('sha256') and hashlib.sha256(body).hexdigest() != licence['sha256']:
        raise ValueError(licence['file'] + ': SHA256')
    return body


def stanza_fields(stanza):
    """One stanza as debconf's Debconf/Template.pm (load) reads it: each field in lower case with its value, and in `text` the fields
    with a continuation that is not empty. None where debconf refuses the stanza."""
    fields, text, field = {}, set(), ''
    for line in stanza.split(b'\n'):
        start = re.match(rb'([-_@.A-Za-z0-9]*):\s?(.*)', line)
        if start:
            field = start[1].decode().lower()
            if field in fields:
                return None
            if field:
                fields[field] = start[2].rstrip().decode('utf-8')
        elif not line[:1].isspace():
            return None
        elif field and line.strip() not in (b'', b'.'):
            text.add(field)
    return (fields, text) if fields.get('template') not in (None, '', '0') else None


def licence_parts(package):
    """Check the ordered notes shipped by dpkg, read as debconf reads the file. Debconf can still know notes from earlier versions."""
    first = package + '/licence'
    path = Path('/var/lib/dpkg/info') / (package + '.templates')
    try:
        data = path.read_bytes()
    except FileNotFoundError:
        raise ValueError(first) from None
    if b'\r' in data:
        raise ValueError(first)
    notes = []
    # debconf reads up to each empty line. A third one in a row, or a second one at the end, leaves it a stanza without a name.
    for number, stanza in enumerate(re.findall(rb'(?s).*?\n\n|.+', data), 1):
        read = stanza_fields(stanza.strip(b'\n'))
        if not read:
            name = re.search(rb'(?mi)^(?:\xef\xbb\xbf)?template:\s?(\S*)', stanza)
            name = name[1].decode('utf-8', 'replace') if name else ''
            raise ValueError(name if name.startswith(first) else f'{path} #{number}')
        name = read[0]['template']
        if name.startswith(first):
            if any(name == note['template'] for note, _ in notes):
                raise ValueError(name)
            notes.append(read)
    if not notes:
        raise ValueError(first)
    for number, (note, text) in enumerate(notes, 1):
        part = first if number == 1 else f'{first}-{number}'
        if note['template'] != part or note.get('type') != 'note':
            raise ValueError(part)
        titles = [note.get('description', '')] + [value for field, value in note.items() if field.startswith('description-')]
        if not all(titles) or 'description' not in text:
            raise ValueError(part)
        if number == 1:
            suffix = re.search(r' \(1/([1-9][0-9]*)\)$', titles[0])
            if not suffix:
                if len(notes) != 1 or re.search(r'\(\d+/', titles[0]):
                    raise ValueError(first)
                return 1
            count = int(suffix[1])
            if count < len(notes):
                raise ValueError(first)
        if any(not title.endswith(f' ({number}/{count})') for title in titles):
            raise ValueError(part)
    if count != len(notes):
        raise ValueError(f'{first}-{len(notes)+1}')
    return len(notes)


def terms(p, data=None):
    notes = p.get('licence_notes', {})
    if notes:
        print(notes.get(notice.language(), notes['en']), flush=True)
    for licence in p['licences']:
        print(licence['name'] + '\n' + licence['url'], flush=True)
        print(licence_body(licence, data).decode('utf-8'), flush=True)


def consented_to(p, data=None):
    """Include every language of the note, each licence name, URL and text hash, and each file name, URL, size and hash.
    The session language, package version, title and order of parts do not affect the digest."""
    subject = dict(notes=p.get('licence_notes', {}),
                   licences=sorted([x['name'], x['url'], hashlib.sha256(licence_body(x, data)).hexdigest()] for x in p['licences']),
                   files=sorted([f['file'], f['url'], f['bytes'], f['sha256']] for f in p['files']))
    return dict(digest=hashlib.sha256(json.dumps(subject, sort_keys=True).encode()).hexdigest(), root=p['root'], **subject)


def read_json(folder, package):
    path = STATE / folder / (package + '.json')
    return json.loads(path.read_text()) if path.is_file() and not path.is_symlink() else {}


def write_json(folder, package, record):
    owned_directory(STATE / folder)
    temp = STATE / folder / (package + '.json.new')
    temp.write_text(json.dumps(record, indent=2) + '\n')
    temp.chmod(0o644)
    temp.replace(temp.with_suffix(''))


def consent_state(p, previous):
    """How an earlier answer stands towards this profile:
    same: consent was recorded for this digest (see consented_to); receipt: installed before consent was recorded, from a profile
    that differed in its version alone, with its files whole; changed: consent or an installation exists for other terms or files;
    damaged: a matching receipt has missing or damaged files; refused: these or other terms were refused since; none: nothing was installed."""
    record = read_json('consents', p['package'])
    if record.get('refused'):
        return 'refused'
    if record.get('accepted'):
        return 'same' if record['accepted']['digest'] == consented_to(p)['digest'] else 'changed'
    receipt = read_json('receipts', p['package'])
    if not receipt:
        return 'none'
    if not from_receipt(p, receipt, previous):
        return 'changed'
    # A matching receipt with damaged files cannot establish consent or a change of terms.
    return 'damaged' if absent(p) else 'receipt'


def from_receipt(p, receipt, previous):
    """Whether the receipt was written for this profile but for the version, the one configured before."""
    return bool(previous) and receipt.get('profile_sha256') == profile_digest(dict(p, version=previous))


def profile_digest(p):
    return hashlib.sha256(json.dumps(p, sort_keys=True).encode()).hexdigest()


def earlier_model(p, previous):
    """Whether the model installed earlier is still on the disk: each accepted file by its size and SHA-256, or, for an installation
    from before consent was recorded, each file its receipt names (a receipt holds no sums: this profile gives them where
    it differs in its version alone)."""
    accepted = read_json('consents', p['package']).get('accepted')
    if accepted:
        return all(verified(Path(accepted['root']) / name, dict(bytes=size, sha256=sum_)) for name, url, size, sum_ in accepted['files'])
    receipt = read_json('receipts', p['package'])
    if not receipt:
        return False
    if not receipt['files'] or from_receipt(p, receipt, previous):
        return not absent(p)
    paths = [Path(receipt['root']) / name for name in receipt['files']]
    return all(path.is_file() and not path.is_symlink() for path in paths)


def refuse(p, previous, keep=False):
    """A refusal, or no answer: with the earlier model whole, the package stays installed with it (0) and the refusal is recorded, so the
    next update asks; without one, nothing was installed (1). `keep` leaves the recorded choice as it is."""
    if not earlier_model(p, previous):
        return 1
    if keep:
        return 0
    record = read_json('consents', p['package'])
    record['refused'] = consented_to(p)['digest']
    write_json('consents', p['package'], record)
    return 0


def install(p, consent, prepared=False):
    missing = absent(p)
    describe(p, missing)
    if missing or not consent:
        terms(p)
    if p['consent_required'] and not consent:
        print(words('declined'), file=sys.stderr)
        return 1
    if p['consent_required']:
        # recorded before the transfer: a download that fails is tried again without asking again
        accepted = consented_to(p)
        write_json('consents', p['package'], dict(accepted=accepted))
        if prepared:
            print(words('prepared', package=p['package'], digest=accepted['digest']), flush=True)
    root = owned_directory(p['root'])
    owned_directory(STATE / 'receipts')
    with (STATE / 'install.lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        work = Path(tempfile.mkdtemp(prefix='.model-install-', dir=root))
        os.chmod(work, 0o700)
        files = []
        try:
            owned = set()
            for receipt in (STATE / 'receipts').glob('*.json'):
                record = json.loads(receipt.read_text())
                if record['root'] == str(root):
                    owned.update(record['files'])
            unowned = set()
            for f in p['files']:
                path = root / f['file']
                owned_directory(path.parent)
                if path.is_symlink():
                    raise ValueError(str(path))
                if path.exists() and f['file'] not in owned:
                    if not verified(path,f):
                        raise PermissionError(str(path))
                    unowned.add(f['file'])
            generated = p.get('generated_files', [])
            for name in generated:
                path = root / name
                owned_directory(path.parent)
                if path.is_symlink() or (path.exists() and name not in owned):
                    raise PermissionError(str(path))
            missing = absent(p)
            need = sum(f['bytes'] for f in missing)
            if shutil.disk_usage(root).free < need + p.get('postprocess_disk_bytes', 0) + 128 * 1024 * 1024:
                raise OSError('ENOSPC')
            for i, f in enumerate(missing):
                # A replaced upstream object is refused before transferring its body.
                request = urllib.request.Request(f['url'], method='HEAD')
                with opener.open(request, timeout=60) as response:
                    size = response.headers.get('x-linked-size') or response.headers.get('Content-Length')
                    if size is not None and int(size) != f['bytes']:
                        raise ValueError(f['file'] + ': size')
                print(words('download', file=f['file']), flush=True)
                target = work / str(i)
                with opener.open(f['url'], timeout=60) as response, target.open('xb') as output:
                    if urllib.parse.urlsplit(response.geturl()).scheme != 'https':
                        raise ValueError(f['file'] + ': HTTPS')
                    h = hashlib.sha256()
                    length = 0
                    for block in iter(lambda: response.read(1024 * 1024), b''):
                        length += len(block)
                        if length > f['bytes']:
                            raise ValueError(f['file'] + ': size')
                        h.update(block)
                        output.write(block)
                    output.flush()
                    os.fsync(output.fileno())
                if length != f['bytes'] or h.hexdigest() != f['sha256']:
                    raise ValueError(f['file'] + ': SHA256/size')
                files.append((f, target))
            for f, target in files:
                destination = root / f['file']
                owned_directory(destination.parent)
                if destination.is_symlink():
                    raise ValueError(str(destination))
                target.chmod(0o644)
                target.replace(destination)
            receipt = dict(profile=p['package'], package=p['package'], group=p['group'], root=str(root),
                           files=[f['file'] for f in p['files'] if f['file'] not in unowned] + generated,
                           profile_sha256=profile_digest(p))
            write_json('receipts', p['package'], receipt)
            if p.get('postprocess'):
                env = dict(os.environ, XDG_CONFIG_HOME=str(work / 'config'), XDG_CACHE_HOME=str(work / 'cache'))
                subprocess.run(p['postprocess'], env=env, check=True)
                for name in p.get('generated_verified', []):
                    path = root / name
                    if path.is_symlink() or not path.is_file():
                        raise ValueError(name)
                    sidecar = path.with_name(path.name + '.sha256')
                    if sidecar.is_symlink():
                        raise ValueError(str(sidecar))
                    sidecar.write_text(digest(path) + '\n')
                    sidecar.chmod(0o644)
        finally:
            shutil.rmtree(work)
    print(words('done', profile=p['title']), flush=True)
    return 0


def purge_unlocked(identifier):
    receipt = STATE / 'receipts' / (identifier + '.json')
    if not receipt.is_file():
        return
    data = json.loads(receipt.read_text())
    root = owned_directory(data['root'])
    print(words('purge', package=data['package']), flush=True)
    shared = set()
    for other in receipt.parent.glob('*.json'):
        if other != receipt:
            record = json.loads(other.read_text())
            if record['root'] == str(root):
                shared.update(record['files'])
    for name in data['files']:
        relative = Path(name)
        if relative.is_absolute() or '..' in relative.parts:
            raise ValueError(name)
        if name not in shared:
            path = root / relative
            owned_directory(path.parent)
            if path.is_symlink():
                raise ValueError(str(path))
            path.unlink(missing_ok=True)
    receipt.unlink()


def purge(identifier):
    owned_directory(STATE / 'receipts')
    with (STATE / 'install.lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        purge_unlocked(identifier)


def forget(identifier):
    """The package's own purge forgets its consent, as debconf forgets the answer. Purging the application leaves it: debconf still holds
    the answer then, and the record says what it was given to."""
    if not re.fullmatch(r'[a-z0-9][a-z0-9-]*', identifier):
        raise ValueError(identifier)
    (STATE / 'consents' / (identifier + '.json')).unlink(missing_ok=True)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('operation', choices=['plan', 'terms', 'digest', 'parts', 'consent', 'incomplete', 'refuse', 'install', 'purge', 'purge-group'])
    parser.add_argument('profile')
    parser.add_argument('--data-dir', type=Path, help='unpacked sparky-install-models directory (terms, digest)')
    parser.add_argument('--prepared', action='store_true')
    parser.add_argument('--unused', choices=['unnamed', 'different', 'changed', 'terms_only', 'unanswered'])
    parser.add_argument('--consented', action='store_true')
    parser.add_argument('--previous', default='', help='the version configured before (consent, refuse)')
    parser.add_argument('--part', default='', help='the part of the licence that is not there (incomplete)')
    parser.add_argument('--keep', action='store_true', help='leave the recorded choice as it is (refuse)')
    parser.add_argument('--reconfigure', action='store_true', help='inside dpkg-reconfigure: the package is configured (refuse)')
    parser.add_argument('--again', action='store_true', help='the terms were shown again unchanged (refuse)')
    args = parser.parse_args()
    if args.data_dir and args.operation not in ('terms', 'digest'):
        parser.error('--data-dir requires terms or digest')
    if args.operation in ('refuse', 'install', 'purge', 'purge-group') and os.geteuid() != 0:
        print(words('root'), file=sys.stderr)
        return 1
    if args.operation == 'purge':
        purge(args.profile)
        forget(args.profile)
    elif args.operation == 'purge-group':
        for path in (STATE / 'receipts').glob('*.json'):
            if json.loads(path.read_text())['group'] == args.profile:
                purge(path.stem)
    else:
        p = profile(args.profile, args.data_dir)
        if args.operation == 'digest':
            print(consented_to(p, args.data_dir)['digest'])
        elif args.operation == 'parts':
            print(licence_parts(p['package']))
        elif args.operation == 'terms':
            print(words('consent', profile=p['title']))
            terms(p, args.data_dir)
        elif args.operation == 'plan':
            describe(p, absent(p))
        elif args.operation == 'consent':
            print(consent_state(p, args.previous))
        elif args.operation == 'incomplete':
            raise ValueError(args.part)
        elif args.operation == 'refuse':
            result = refuse(p, args.previous, args.keep)
            if args.unused:
                if not result:
                    key = 'retained' if args.unused == 'changed' else 'unchanged'
                    print(words(key, profile=p['title']), file=sys.stderr)
                print(words(args.unused), file=sys.stderr)
                print(words('prepare', package=p['package']), file=sys.stderr)
                if args.reconfigure:
                    retry, command = 'retry_reconfigure', 'dpkg-reconfigure'
                elif result:
                    retry, command = 'retry_first', 'dpkg --configure'
                else:
                    retry, command = 'retry_update', 'apt-get install --reinstall'
                print(words(retry), file=sys.stderr)
                print(command, p['package'], file=sys.stderr)
                return result
            if result:
                return result
            print(words('kept_again' if args.again else 'kept', profile=p['title'], package=p['package']))
        else:
            if args.unused:
                print(words(args.unused), file=sys.stderr)
            return install(p, args.consented, args.prepared)
    return 0


if __name__ == '__main__':
    try:
        sys.exit(main())
    except Exception as error:
        print(words('failed', reason=str(error)), file=sys.stderr)
        sys.exit(1)
