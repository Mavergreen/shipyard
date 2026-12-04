#!/usr/bin/env python3
# platform: host-agnostic
"""Validate a pinned product archive before extracting or reusing its cache."""
import hashlib
import os
from pathlib import Path, PurePosixPath
import shutil
import stat
import sys
import tarfile
import tempfile
import time

STAMP = '.mavergreen-archive-sha256'
TRUST = '.mavergreen-tree-verified'


def sha(stream):
    h = hashlib.sha256()
    for chunk in iter(lambda: stream.read(1024 * 1024), b''):
        h.update(chunk)
    return h.hexdigest()


def fail_walk(error):
    raise error


def tree_paths(root):
    for here, dirs, files in os.walk(root, onerror=fail_walk):
        dirs.sort()
        for name in sorted(dirs + files):
            yield Path(here) / name


def identity(root, sdk_links=()):
    h = hashlib.sha256()
    if sdk_links:
        h.update(('clang-sdk-links\0' + '\0'.join(sdk_links) + '\n').encode())
    info = root.stat()
    h.update(f'{info.st_mode}\0{info.st_dev}\0{info.st_ino}\n'.encode())
    newest = 0
    for path in tree_paths(root):
        relative = path.relative_to(root)
        if relative == Path(TRUST):
            continue
        st = path.lstat()
        newest = max(newest, st.st_ctime_ns)
        target = os.readlink(path) if stat.S_ISLNK(st.st_mode) else ''
        size, mtime = (st.st_size, st.st_mtime_ns) if stat.S_ISREG(st.st_mode) else (0, 0)
        h.update(f'{relative}\0{st.st_mode}\0{size}\0{mtime}\0{st.st_ino}\0{st.st_ctime_ns}\0{target}\n'.encode('utf-8', 'surrogateescape'))
    return h.hexdigest(), newest


def trusted(root, digest, sdk_links=()):
    stamp = root / TRUST
    if root.is_symlink() or not root.is_dir() or not stamp.is_file() or stamp.is_symlink():
        return False
    try:
        return stamp.read_text() == f'{digest}\n{identity(root, sdk_links)[0]}\n'
    except OSError:
        return False


def trust(root, digest, ident, newest):
    temporary = root / f'{TRUST}.{os.getpid()}'
    try:
        if newest // 1000000000 >= int(time.time()):
            time.sleep(1 - time.time() % 1)
        temporary.write_text(f'{digest}\n{ident}\n')
        temporary.rename(root / TRUST)
    except OSError:
        try:
            temporary.unlink()
        except OSError:
            pass


def members(archive, short):
    prefix = PurePosixPath('opt/mavergreen') / short
    selected = {}
    seen = set()
    for m in archive.getmembers():
        name = PurePosixPath(m.name)
        if name.is_absolute() or '..' in name.parts or str(name) in seen:
            raise ValueError(f'unsafe or duplicate archive entry: {m.name}')
        seen.add(str(name))
        if m.isdir() and name in prefix.parents:
            continue
        try:
            relative = name.relative_to(prefix)
        except ValueError:
            raise ValueError(f'entry outside product prefix: {m.name}')
        if str(relative) == '.' and not m.isdir():
            raise ValueError('product prefix is not a directory')
        if str(relative) in (STAMP, TRUST) or not (m.isfile() or m.isdir() or m.issym()):
            raise ValueError(f'unsupported archive entry: {m.name}')
        if m.mode & 0o7000:
            raise ValueError(f'special permission bits: {m.name}')
        if m.issym() and PurePosixPath(m.linkname).is_absolute():
            raise ValueError(f'absolute symlink: {m.name}')
        selected[str(name)] = (relative, m)
    if not selected:
        raise ValueError('empty product archive')
    symlinks = {PurePosixPath(n) for n, (_, m) in selected.items() if m.issym()}
    for n in selected:
        if any(parent in symlinks for parent in PurePosixPath(n).parents):
            raise ValueError(f'entry beneath a symlink: {n}')
    return list(selected.values())


def check_links(root, entries):
    for rel, m in entries:
        p = root / str(rel)
        if m.issym():
            resolved = p.resolve(strict=True)
            if not resolved.is_relative_to(root.resolve()):
                raise ValueError(f'symlink escapes product: {rel}')


def compare(archive, root, entries, sdk_links):
    allowed = {PurePosixPath(STAMP), PurePosixPath(TRUST)}
    for rel, _ in entries:
        allowed.add(rel)
        allowed.update(rel.parents)
    for rel, m in entries:
        p = root / str(rel)
        for parent in p.parents:
            if parent == root:
                break
            if parent.is_symlink():
                raise ValueError(f'cached parent became a symlink: {rel}')
        if m.issym():
            if not p.is_symlink() or os.readlink(p) != m.linkname:
                raise ValueError(f'cached link changed: {rel}')
        elif m.isdir():
            if not p.is_dir() or p.is_symlink():
                raise ValueError(f'cached directory changed: {rel}')
        else:
            if not p.is_file() or p.is_symlink() or stat.S_IMODE(p.stat().st_mode) != m.mode:
                raise ValueError(f'cached file type/mode changed: {rel}')
            # spec: implicit parent directories must also stay inside the product tree
            if not p.resolve().is_relative_to(root.resolve()):
                raise ValueError(f'cached parent escapes product: {rel}')
            with archive.extractfile(m) as expected, p.open('rb') as actual:
                if sha(expected) != sha(actual):
                    raise ValueError(f'cached file contents changed: {rel}')
    check_links(root, entries)
    for path in tree_paths(root):
        relative = path.relative_to(root)
        if relative in allowed:
            continue
        if sdk_links:
            if relative == Path('SDKs') and path.is_dir() and not path.is_symlink():
                continue
            if relative.parent == Path('SDKs') and path.name in sdk_links and path.is_symlink():
                continue
        raise ValueError(f'unlisted cached entry: {relative}')


def install(archive_path, short, digest, destination, sdk_links=()):
    if destination.is_symlink():
        raise ValueError('destination must not be a symlink')
    destination = Path(os.path.realpath(destination.parent)) / destination.name
    with tarfile.open(archive_path, 'r:gz') as archive:
        entries = members(archive, short)
        stamp = destination / STAMP
        if stamp.is_file() and not stamp.is_symlink() and stamp.read_text() == digest + '\n':
            before, _ = identity(destination, sdk_links)
            compare(archive, destination, entries, sdk_links)
            after, newest = identity(destination, sdk_links)
            if before != after:
                raise ValueError('cached tree changed during verification')
            trust(destination, digest, after, newest)
            return
        with tempfile.TemporaryDirectory(prefix=destination.name+'.tmp.', dir=destination.parent) as scratch:
            root = Path(scratch)/'product'; root.mkdir()
            for rel, m in entries:
                p = root/str(rel)
                p.parent.mkdir(parents=True, exist_ok=True)
                if m.isdir():
                    p.mkdir(exist_ok=True)
                elif m.isfile():
                    with archive.extractfile(m) as source, p.open('xb') as output:
                        shutil.copyfileobj(source, output)
                    p.chmod(m.mode)
            for rel, m in entries:
                if m.issym():
                    (root/str(rel)).symlink_to(m.linkname)
            check_links(root, entries)
            compare(archive, root, entries, ())
            (root/STAMP).write_text(digest+'\n')
            trust(root, digest, *identity(root, sdk_links))
            old = Path(scratch)/'old'
            if destination.exists():
                destination.rename(old)
            try:
                root.rename(destination)
            except BaseException:
                if old.exists(): old.rename(destination)
                raise


if __name__ == '__main__':
    try:
        if sys.argv[1] == '--trusted':
            sys.exit(0 if trusted(Path(sys.argv[3]), sys.argv[2], sys.argv[4:]) else 1)
        install(Path(sys.argv[1]), sys.argv[2], sys.argv[3], Path(sys.argv[4]), sys.argv[5:])
    except (OSError, ValueError, RuntimeError, tarfile.TarError) as error:
        sys.exit(f'product-tar: {error}')
