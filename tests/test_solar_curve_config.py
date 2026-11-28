"""Validation, profile persistence, and CLI wizard for the solar light mode."""
import configparser
import contextlib
import io
import pathlib
import sys
import tempfile
import unittest
from unittest import mock

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
import configure  # noqa: E402


class SolarCurveSettingsTests(unittest.TestCase):
    def test_active_settings_and_profiles_use_curve(self):
        for name in ('settings.ini', 'profiles/home.ini', 'profiles/office.ini'):
            cp = configparser.ConfigParser(interpolation=None, inline_comment_prefixes=('#', ';'))
            self.assertTrue(cp.read(ROOT / name, encoding='utf-8'))
            configure.validate(cp)
            self.assertEqual(cp['appearance']['sun_moon_timeline_mode'], 'curve')

    def test_mode_validation_and_old_profile_default(self):
        cp = configure.read()
        for mode in ('bar', 'curve'):
            cp.set('appearance', 'sun_moon_timeline_mode', mode)
            configure.validate(cp)
        cp.set('appearance', 'sun_moon_timeline_mode', 'sunflower')
        with self.assertRaisesRegex(ValueError, 'bar or curve'):
            configure.validate(cp)
        cp.remove_option('appearance', 'sun_moon_timeline_mode')
        configure.validate(cp)  # old profiles default to bar in Lua

    def test_wizard_edits_mode_without_erasing_comments(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = pathlib.Path(tmp) / 'settings.ini'
            path.write_text((ROOT / 'settings.ini').read_text(encoding='utf-8'), encoding='utf-8')
            with mock.patch.object(configure, 'PATH', path), mock.patch.object(
                sys, 'argv', ['configure.py', '--widget', 'sun_moon']
            ), mock.patch('builtins.input', side_effect=['', 'bar', 'keep']):
                with contextlib.redirect_stdout(io.StringIO()):
                    configure.main()
            content = path.read_text(encoding='utf-8')
            self.assertIn('sun_moon_timeline_mode = bar', content)
            self.assertIn('# Bottom 24-hour light display:', content)
            cp = configparser.ConfigParser(interpolation=None, inline_comment_prefixes=('#', ';'))
            cp.read(path, encoding='utf-8')
            configure.validate(cp)


if __name__ == '__main__':
    unittest.main()
