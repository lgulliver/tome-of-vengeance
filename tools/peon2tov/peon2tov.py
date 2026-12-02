#!/usr/bin/env python3
"""Convert a local CESP 1.0 pack into a data-only WoW sound-pack addon."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

CATEGORIES = ('session.start', 'task.acknowledge', 'task.complete', 'task.error',
              'input.required', 'resource.limit', 'user.spam', 'session.end', 'task.progress')
MAX_AUDIO = 1024 * 1024
INTERFACES = '120100, 120105, 120107, 16001, 11509, 20506, 50504'
SEMVER = re.compile(r'(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)'
                    r'(?:-((?:0|[1-9][0-9]*|[0-9]*[A-Za-z-][0-9A-Za-z-]*)'
                    r'(?:\.(?:0|[1-9][0-9]*|[0-9]*[A-Za-z-][0-9A-Za-z-]*))*))?'
                    r'(?:\+[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*)?')


def string(value, maximum, required=True):
    if not isinstance(value, str) or '\x00' in value or len(value) > maximum or (required and not value):
        raise ValueError('invalid string')
    # Reject unpaired Unicode surrogates before emitting UTF-8.
    try:
        value.encode('utf-8')
    except UnicodeError as exc:
        raise ValueError('invalid Unicode string') from exc
    return value


def display_text(value, maximum, required=True):
    value = string(value, maximum, required)
    if re.search(r'[\x00-\x1f\x7f|]', value):
        raise ValueError('display text contains control characters or pipes')
    return value


class InputLimitError(ValueError):
    pass


def find_ffmpeg(root):
    os.environ['NoDefaultCurrentDirectoryInExePath'] = '1'
    executable = shutil.which('ffmpeg')
    if not executable:
        raise ValueError('ffmpeg is required to convert .wav files; install it and retry')
    resolved = Path(executable).resolve()
    if resolved.is_relative_to(root) or resolved.is_relative_to(Path.cwd().resolve()):
        raise ValueError('unsafe ffmpeg path inside pack folder or current working directory')
    return str(resolved)


def lua_string(value):
    """One escaping boundary for every manifest-derived Lua string."""
    string(value, 16384, required=False)
    result = []
    for char in value:
        if char in ('\\', '"', "'"):
            result.append('\\' + char)
        elif ord(char) < 32 or ord(char) == 127:
            result.append('\\%03d' % ord(char))
        else:
            result.append(char)
    return '"' + ''.join(result) + '"'


def inside(root, relative):
    string(relative, 512)
    parts = relative.split('/')
    if any(not re.fullmatch(r'[a-zA-Z0-9._-]+', part) or part in ('.', '..') for part in parts):
        raise ValueError('unsafe relative path')
    path = (root / relative).resolve(strict=True)
    if not path.is_relative_to(root) or not path.is_file():
        raise ValueError('file escapes pack directory or is not a regular file')
    return path


def read_audio(root, sound, budget):
    if not isinstance(sound, dict):
        raise ValueError('sound must be an object')
    label = display_text(sound.get('label'), 256, required=False)
    path = inside(root, sound.get('file'))
    if not label.strip():
        label = display_text(path.stem, 256)
    if path in budget['paths']:
        raise ValueError('duplicate resolved source path')
    budget['paths'].add(path)
    remaining = 32 * MAX_AUDIO - budget['bytes']
    if path.stat().st_size > remaining:
        raise InputLimitError('total input audio exceeds 32 MB')
    ext = path.suffix.lower()
    # Limit the read as well as the file size, including files changed during reading.
    with path.open('rb') as stream:
        data = stream.read(min(MAX_AUDIO, remaining) + 1)
    budget['bytes'] += len(data)
    if budget['bytes'] > 32 * MAX_AUDIO:
        raise InputLimitError('total input audio exceeds 32 MB')
    if len(data) > MAX_AUDIO:
        raise ValueError('audio exceeds 1 MB')
    valid = (ext == '.ogg' and data.startswith(b'OggS') or
             ext == '.wav' and data.startswith(b'RIFF') and data[8:12] == b'WAVE' or
             ext == '.mp3' and (data.startswith(b'ID3') or data[:2] in (b'\xff\xfb', b'\xff\xf3', b'\xff\xf2')))
    if not valid:
        raise ValueError('unsupported extension or invalid audio magic bytes')
    if 'sha256' in sound:
        digest = sound['sha256']
        if not isinstance(digest, str) or not re.fullmatch(r'[a-fA-F0-9]{64}', digest):
            raise ValueError('invalid sha256')
        if hashlib.sha256(data).hexdigest() != digest.lower():
            raise ValueError('sha256 mismatch')
    return label, ext, data


def validate_manifest(manifest):
    if not isinstance(manifest, dict) or manifest.get('cesp_version') != '1.0':
        raise ValueError('cesp_version must be "1.0"')
    name = string(manifest.get('name'), 64)
    if not re.fullmatch(r'[a-z0-9][a-z0-9_-]*', name):
        raise ValueError('invalid pack name')
    display_text(manifest.get('display_name'), 128)
    if not SEMVER.fullmatch(string(manifest.get('version'), 128)):
        raise ValueError('version must be semver')
    if not isinstance(manifest.get('categories'), dict):
        raise ValueError('categories must be an object')
    if 'license' in manifest:
        if not re.fullmatch(r'[A-Za-z0-9.+-]+', string(manifest['license'], 128)):
            raise ValueError('license must be an SPDX identifier')
    if 'description' in manifest:
        string(manifest['description'], 4096, required=False)
    if 'author' in manifest:
        if not isinstance(manifest['author'], dict):
            raise ValueError('author must be an object')
        for key in ('name', 'github'):
            if key in manifest['author']:
                string(manifest['author'][key], 256)


def toc_text(value):
    # TOC metadata is line-based, independently of Lua escaping.
    return ''.join(char if ord(char) >= 32 and ord(char) != 127 else ' ' for char in value)


def interfaces():
    parents = Path(__file__).resolve().parents
    if len(parents) < 3:
        return INTERFACES
    toc = parents[2] / 'TomeOfVengeance/TomeOfVengeance.toc'
    if toc.is_file():
        for line in toc.read_text(encoding='utf-8').splitlines():
            if line.startswith('## Interface:'):
                value = line.partition(':')[2].strip()
                if re.fullmatch(r'[0-9]+(?:,\s*[0-9]+)*', value):
                    return value
    return INTERFACES


def convert(pack_dir, output_dir, warn=None):
    warn = warn or (lambda message: print('Warning: ' + message, file=sys.stderr))
    root = Path(pack_dir).resolve(strict=True)
    manifest_path = inside(root, 'openpeon.json')
    if manifest_path.stat().st_size > 2 * MAX_AUDIO:
        raise ValueError('manifest exceeds 2 MB')
    try:
        manifest = json.loads(manifest_path.read_text(encoding='utf-8'))
    except (UnicodeError, json.JSONDecodeError) as exc:
        raise ValueError('invalid openpeon.json') from exc
    validate_manifest(manifest)
    output = Path(output_dir).resolve()
    addon = 'TomeOfVengeance_Peon_' + manifest['name']
    dest = output / addon
    if dest.exists() or dest.is_symlink():
        raise ValueError('destination already exists: ' + str(dest))
    output.parent.mkdir(parents=True, exist_ok=True)
    # Stage only validated bytes, never hand ffmpeg an untrusted source path.
    with tempfile.TemporaryDirectory(prefix='.peon2tov-', dir=output.parent) as temp:
        stage = Path(temp) / addon
        (stage / 'sounds').mkdir(parents=True)
        categories = {}
        budget = {'paths': set(), 'bytes': 0}
        attempted, index, ffmpeg = 0, 0, None
        for category, entry in manifest['categories'].items():
            if attempted >= 500:
                break
            if category not in CATEGORIES:
                warn('ignoring unknown category ' + repr(category))
                continue
            if not isinstance(entry, dict) or not isinstance(entry.get('sounds'), list):
                warn('invalid category ' + category)
                continue
            if 'icon' in entry and not isinstance(entry['icon'], str):
                warn('invalid category icon ' + category)
                continue
            for sound in entry['sounds']:
                if attempted >= 500:
                    warn('500 sound entry attempt limit reached; stopping')
                    break
                attempted += 1
                try:
                    label, ext, data = read_audio(root, sound, budget)
                except InputLimitError:
                    raise
                except (ValueError, OSError, RuntimeError) as exc:
                    warn('skipping sound in ' + category + ': ' + str(exc))
                    continue
                if ext == '.wav' and ffmpeg is None:
                    ffmpeg = find_ffmpeg(root)
                index += 1
                filename = '%04d%s' % (index, '.ogg' if ext == '.wav' else ext)
                target = stage / 'sounds' / filename
                if ext == '.wav':
                    source = Path(temp) / 'input.wav'
                    source.write_bytes(data)
                    try:
                        subprocess.run([ffmpeg, '-nostdin', '-v', 'error', '-y', '-f', 'wav', '-protocol_whitelist', 'file', '-i', str(source),
                                        '-map_metadata', '-1', '-vn', '-c:a', 'libvorbis', '-q:a', '5', str(target)],
                                       check=True, capture_output=True, timeout=60)
                    except (subprocess.SubprocessError, OSError) as exc:
                        target.unlink(missing_ok=True)
                        warn('skipping failed wav conversion: ' + str(exc))
                        continue
                    if target.stat().st_size > MAX_AUDIO or target.read_bytes()[:4] != b'OggS':
                        target.unlink()
                        warn('skipping invalid or oversized converted audio')
                        continue
                else:
                    target.write_bytes(data)
                path = 'Interface\\AddOns\\' + addon + '\\sounds\\' + filename
                categories.setdefault(category, []).append((label, path))
        if not categories:
            raise ValueError('no usable sounds remain after conversion')
        q = lua_string
        lua = ['-- Generated data-only CESP pack; no manifest code is evaluated.',
               'local pack = { name = ' + q(manifest['name']) + ', display_name = ' + q(manifest['display_name']) +
               ', license = ' + q(manifest.get('license', 'unspecified')) + ', categories = {']
        for category, sounds in categories.items():
            lua.append('  [' + q(category) + '] = {')
            for label, path in sounds:
                lua.append('    { label = ' + q(label) + ', path = ' + q(path) + ' },')
            lua.append('  },')
        lua += ['} }', 'TomeOfVengeancePacks = TomeOfVengeancePacks or {}',
                'table.insert(TomeOfVengeancePacks, pack)',
                'local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)',
                'if LSM then', '  for _, sounds in pairs(pack.categories) do',
                '    for _, clip in ipairs(sounds) do',
                '      LSM:Register("sound", pack.display_name .. " · " .. clip.label, clip.path)',
                '    end', '  end', 'end', '']
        (stage / 'pack.lua').write_text('\n'.join(lua), encoding='utf-8')
        toc = ['## Interface: ' + interfaces(),
               '## Title: Tome of Vengeance – ' + toc_text(manifest['display_name']) + ' (OpenPeon)',
               '## OptionalDeps: LibSharedMedia-3.0, TomeOfVengeance',
               '## X-License: ' + manifest.get('license', 'unspecified'),
               '## X-Source: OpenPeon pack ' + manifest['name'] + ' ' + manifest['version'], '', 'pack.lua', '']
        (stage / (addon + '.toc')).write_text('\n'.join(toc), encoding='utf-8')
        for document in ('LICENSE', 'README.md'):
            if (root / document).exists() or (root / document).is_symlink():
                try:
                    source = inside(root, document)
                    if source.stat().st_size > 2 * MAX_AUDIO:
                        raise ValueError('document exceeds 2 MB')
                    shutil.copyfile(source, stage / document)
                except (ValueError, OSError, RuntimeError) as exc:
                    warn('skipping ' + document + ': ' + str(exc))
        if dest.exists() or dest.is_symlink():
            raise ValueError('destination already exists: ' + str(dest))
        output.mkdir(parents=True, exist_ok=True)
        stage.rename(dest)
    return dest


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('pack_dir', type=Path)
    parser.add_argument('--out', type=Path, default=Path('./build'))
    args = parser.parse_args()
    try:
        dest = convert(args.pack_dir, args.out)
    except (ValueError, OSError, RuntimeError) as exc:
        parser.exit(1, 'Error: ' + str(exc) + '\n')
    print('Created ' + str(dest))
    print('Copy this folder into your WoW client Interface/AddOns directory.')
    print('Restart the game client fully, then pick sounds in Tome of Vengeance Settings.')


if __name__ == '__main__':
    main()
