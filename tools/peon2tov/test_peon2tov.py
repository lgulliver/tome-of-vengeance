import hashlib
import io
import json
import os
from unittest.mock import patch
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
import wave

import peon2tov as tool


class ConverterTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.pack = self.root / 'pack'
        self.pack.mkdir()
        (self.pack / 'sounds').mkdir()
        self.audio = b'OggS' + bytes(20)
        (self.pack / 'sounds/a.ogg').write_bytes(self.audio)
        self.manifest = dict(cesp_version='1.0', name='peon', display_name='Orc Peon',
                             version='1.1.0', license='CC-BY-NC-4.0', categories={
                                 'task.complete': {'sounds': [{'file': 'sounds/a.ogg', 'label': 'Done'}]}})
        self.out = self.root / 'output'
        self.warnings = []

    def convert(self):
        (self.pack / 'openpeon.json').write_text(json.dumps(self.manifest), encoding='utf-8')
        return tool.convert(self.pack, self.out, warn=self.warnings.append)

    def sound(self):
        return self.manifest['categories']['task.complete']['sounds'][0]

    def test_layout_toc_and_lua_registration(self):
        (self.pack / 'LICENSE').write_text('rights')
        (self.pack / 'README.md').write_text('read me')
        dest = self.convert()
        self.assertEqual(dest.name, 'TomeOfVengeance_Peon_peon')
        self.assertEqual((dest / 'sounds/0001.ogg').read_bytes(), self.audio)
        self.assertEqual((dest / 'LICENSE').read_text(), 'rights')
        self.assertEqual((dest / 'README.md').read_text(), 'read me')
        toc = (dest / (dest.name + '.toc')).read_text()
        main = Path('TomeOfVengeance/TomeOfVengeance.toc').read_text().splitlines()[0]
        self.assertIn(main, toc)
        for text in ('## OptionalDeps: LibSharedMedia-3.0, TomeOfVengeance',
                     '## X-License: CC-BY-NC-4.0', '## X-Source: OpenPeon pack peon 1.1.0'):
            self.assertIn(text, toc)
        lua = (dest / 'pack.lua').read_text()
        for text in ('TomeOfVengeancePacks', 'task.complete', 'LSM:Register', 'Orc Peon'):
            self.assertIn(text, lua)
        with self.assertRaises(ValueError):
            self.convert()

    def test_required_fields(self):
        for key, values in {
            'cesp_version': [None, '2.0', 1], 'name': ['', '../x', 'A', 'x' * 65, 'a\n'],
            'display_name': ['', 'x' * 129, 3, 'bad\x00'],
            'version': ['', '1.2', '01.2.3', '1.2.3-01', 1],
            'categories': [[], None, 'bad'], 'license': [3, 'bad\nline'],
            'author': ['bad', {'name': 3}], 'description': [4],
        }.items():
            original = self.manifest.get(key)
            for value in values:
                with self.subTest(key=key, value=value):
                    self.manifest[key] = value
                    with self.assertRaises(ValueError):
                        self.convert()
            if original is None:
                self.manifest.pop(key, None)
            else:
                self.manifest[key] = original

    def test_paths_rejected(self):
        for path in ('../a.ogg', '/a.ogg', 'sounds/../a.ogg', 'sounds\\a.ogg',
                     'C:/a.ogg', 'sounds/a;.ogg', './sounds/a.ogg', 'sounds//a.ogg',
                     'sounds/space dir/a.ogg', 'sounds/a.ogg\n'):
            with self.subTest(path=path):
                self.sound()['file'] = path
                with self.assertRaises(ValueError):
                    self.convert()
        self.assertTrue(self.warnings)
        self.assertFalse(self.out.exists())

    def test_escape_symlinks_and_output_symlinks(self):
        outside = self.root / 'outside.ogg'
        outside.write_bytes(self.audio)
        (self.pack / 'sounds/link.ogg').symlink_to(outside)
        self.sound()['file'] = 'sounds/link.ogg'
        with self.assertRaises(ValueError):
            self.convert()
        self.sound()['file'] = 'sounds/a.ogg'
        self.out.mkdir()
        target = self.root / 'outside'
        target.mkdir()
        (self.out / 'TomeOfVengeance_Peon_peon').symlink_to(target, target_is_directory=True)
        with self.assertRaises(ValueError):
            self.convert()
        self.assertEqual(list(target.iterdir()), [])

    def test_manifest_and_document_symlinks(self):
        manifest = self.pack / 'openpeon.json'
        external = self.root / 'external.json'
        external.write_text(json.dumps(self.manifest))
        manifest.symlink_to(external)
        with self.assertRaises(ValueError):
            tool.convert(self.pack, self.out)
        manifest.unlink()
        (self.pack / 'LICENSE').symlink_to(external)
        dest = self.convert()
        self.assertFalse((dest / 'LICENSE').exists())
        self.assertTrue(self.warnings)

    def test_audio_validation_and_hash(self):
        for data in (b'wrong', b'OggS' + bytes(1024 * 1024)):
            (self.pack / 'sounds/a.ogg').write_bytes(data)
            with self.assertRaises(ValueError):
                self.convert()
        (self.pack / 'sounds/a.ogg').write_bytes(self.audio)
        for digest in ('0' * 64, 'zz', 42):
            self.sound()['sha256'] = digest
            with self.assertRaises(ValueError):
                self.convert()
        self.sound()['sha256'] = hashlib.sha256(self.audio).hexdigest().upper()
        self.assertTrue(self.convert().is_dir())

    def test_unknown_categories_and_bad_clips_skipped(self):
        self.manifest['categories']['future.category'] = {'sounds': [dict(self.sound())]}
        self.manifest['categories']['task.error'] = {'sounds': [None, {'file': 'bad'},
                                                                     {'file': 'sounds/a.ogg', 'label': 3}]}
        self.convert()
        self.assertGreaterEqual(len(self.warnings), 4)

    def test_hostile_labels_round_trip_in_lua(self):
        hostile = '"\' ]] -- \\ café 雪'
        self.sound()['label'] = hostile
        self.manifest['display_name'] = hostile
        dest = self.convert()
        lua = (dest / 'pack.lua').read_text()
        self.assertNotIn('\x01', lua)
        if shutil.which('luajit'):
            script = ('dofile(arg[1]); io.write(TomeOfVengeancePacks[1].categories["task.complete"][1].label)')
            result = subprocess.run(['luajit', '-', str(dest / 'pack.lua')], input=script.encode(),
                                    check=True, capture_output=True)
            self.assertEqual(result.stdout.decode(), hostile)
        with self.assertRaises(ValueError):
            tool.lua_string('bad\x00')
        toc = (dest / (dest.name + '.toc')).read_text()
        self.assertEqual(toc.count('## Title:'), 1)
        self.assertNotIn('\r', toc)

    def test_display_text_rejects_controls_and_pipes(self):
        for field in ('display_name', 'label'):
            for char in [chr(i) for i in range(32)] + ['\x7f', '|']:
                with self.subTest(field=field, char=repr(char)):
                    self.manifest['display_name'] = 'Orc Peon'
                    self.sound()['label'] = 'Done'
                    target = self.manifest if field == 'display_name' else self.sound()
                    target[field] = 'bad' + char
                    self.out = self.root / ('text-' + field + str(ord(char)))
                    with self.assertRaises(ValueError):
                        self.convert()

    def test_blank_label_defaults_to_stem(self):
        for i, label in enumerate(('', '   ', '\u2003')):
            self.out = self.root / ('blank-' + str(i))
            self.sound()['label'] = label
            self.assertIn('label = "a"', (self.convert() / 'pack.lua').read_text())

    def test_duplicate_resolved_paths_write_only_one_clip(self):
        data = b'OggS' + bytes(1024 * 1024 - 4)
        (self.pack / 'sounds/a.ogg').write_bytes(data)
        (self.pack / 'sounds/alias.ogg').symlink_to(self.pack / 'sounds/a.ogg')
        self.manifest['categories']['task.complete']['sounds'] = [dict(self.sound())] * 600
        self.manifest['categories']['task.complete']['sounds'][1] = {'file': 'sounds/alias.ogg', 'label': 'alias'}
        dest = self.convert()
        self.assertEqual(sum(p.stat().st_size for p in (dest / 'sounds').iterdir()), len(data))
        self.assertTrue(any('500' in warning for warning in self.warnings))

    def test_failed_entries_count_toward_attempt_limit(self):
        sounds = []
        for i in range(500):
            name = 'sounds/bad%d.ogg' % i
            (self.pack / name).write_bytes(self.audio)
            sounds.append({'file': name, 'label': 'bad', 'sha256': '0' * 64})
        self.manifest['categories']['task.complete']['sounds'] = sounds + [dict(self.sound())]
        with self.assertRaisesRegex(ValueError, 'no usable sounds'):
            self.convert()
        self.assertLessEqual(len(self.warnings), 501)

    def test_input_bytes_limit_and_incremental_staging(self):
        sounds = []
        for i in range(34):
            name = 'sounds/clip%d.ogg' % i
            (self.pack / name).write_bytes(b'OggS' + bytes(1024 * 1024 - 4))
            sounds.append({'file': name, 'label': 'clip'})
        self.manifest['categories']['task.complete']['sounds'] = sounds
        original = tool.read_audio
        reads = []
        def read(*args, **kwargs):
            if reads:
                self.assertTrue(list(self.root.glob('.peon2tov-*/**/sounds/0001.ogg')),
                                'first clip must already be staged before next read')
            reads.append(1)
            return original(*args, **kwargs)
        with patch.object(tool, 'read_audio', side_effect=read):
            with self.assertRaisesRegex(ValueError, '32 MB'):
                self.convert()
        self.assertLessEqual(len(reads), 33)
        self.assertFalse(self.out.exists())
        self.assertEqual(list(self.root.glob('.peon2tov-*')), [])

    def test_bad_hash_reads_also_consume_input_byte_budget(self):
        sounds = []
        for i in range(33):
            name = 'sounds/bad%d.ogg' % i
            (self.pack / name).write_bytes(b'OggS' + bytes(1024 * 1024 - 4))
            sounds.append({'file': name, 'label': 'bad', 'sha256': '0' * 64})
        self.manifest['categories']['task.complete']['sounds'] = sounds
        with self.assertRaisesRegex(ValueError, '32 MB'):
            self.convert()
        self.assertEqual(sum('sha256 mismatch' in w for w in self.warnings), 32)
        self.assertFalse(self.out.exists())

    def test_ffmpeg_lookup_excludes_pack_and_cwd(self):
        (self.pack / 'sounds/a.wav').write_bytes(b'RIFF' + bytes(4) + b'WAVE' + bytes(20))
        self.sound()['file'] = 'sounds/a.wav'
        for folder in (self.pack, Path.cwd()):
            def lookup(name):
                self.assertEqual(os.environ.get('NoDefaultCurrentDirectoryInExePath'), '1')
                return str(folder / 'ffmpeg.exe')
            with patch.dict(os.environ), patch.object(tool.shutil, 'which', side_effect=lookup):
                with self.assertRaisesRegex(ValueError, 'unsafe ffmpeg'):
                    self.convert()

    def test_mp3_magic(self):
        for i, data in enumerate((b'ID3abc', b'\xff\xfbxx', b'\xff\xf3xx', b'\xff\xf2xx')):
            (self.pack / 'sounds/a.mp3').write_bytes(data)
            self.sound()['file'] = 'sounds/a.mp3'
            self.out = self.root / ('mp3-' + str(i))
            self.assertTrue((self.convert() / 'sounds/0001.mp3').exists())

    @unittest.skipUnless(shutil.which('ffmpeg'), 'ffmpeg missing')
    def test_wav_conversion(self):
        with wave.open(str(self.pack / 'sounds/a.wav'), 'wb') as stream:
            stream.setnchannels(2)
            stream.setsampwidth(2)
            stream.setframerate(8000)
            stream.writeframes(bytes(3200))
        self.sound()['file'] = 'sounds/a.wav'
        dest = self.convert()
        self.assertEqual((dest / 'sounds/0001.ogg').read_bytes()[:4], b'OggS')
        decoded = subprocess.run([shutil.which('ffmpeg'), '-v', 'error', '-i',
                                  str(dest / 'sounds/0001.ogg'), '-f', 'wav', 'pipe:1'],
                                 check=True, capture_output=True)
        with wave.open(io.BytesIO(decoded.stdout)) as stream:
            self.assertEqual(stream.getnchannels(), 2)

    def test_standalone_interface_fallback(self):
        from unittest.mock import patch
        with patch.object(tool, '__file__', '/peon2tov.py'):
            self.assertEqual(tool.interfaces(), tool.INTERFACES)

    @unittest.skipUnless(shutil.which('ffmpeg'), 'ffmpeg missing')
    def test_failed_wav_skipped_without_partial_files(self):
        (self.pack / 'sounds/broken.wav').write_bytes(b'RIFF' + bytes(4) + b'WAVE' + bytes(20))
        self.manifest['categories']['task.complete']['sounds'].append(
            {'file': 'sounds/broken.wav', 'label': 'Broken'})
        dest = self.convert()
        self.assertEqual([p.name for p in (dest / 'sounds').iterdir()], ['0001.ogg'])
        self.assertTrue(self.warnings)

    def test_wav_requires_ffmpeg(self):
        from unittest.mock import patch
        (self.pack / 'sounds/a.wav').write_bytes(b'RIFF' + bytes(4) + b'WAVE' + bytes(20))
        self.sound()['file'] = 'sounds/a.wav'
        with patch.object(tool.shutil, 'which', return_value=None):
            with self.assertRaisesRegex(ValueError, 'ffmpeg'):
                self.convert()
        self.assertFalse(self.out.exists())


if __name__ == '__main__':
    unittest.main()
