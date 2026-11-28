"""Iqama settings, CLI wizard editing and independent full-settings profiles."""

import configparser
import contextlib
import io
from pathlib import Path
import tempfile
import unittest
from unittest import mock

import configure


ROOT = Path(__file__).resolve().parents[1]
DELAYS = {"fajr": 30, "dhuhr": 15, "asr": 15, "maghrib": 10, "isha": 20}


class IqamaConfigurationTests(unittest.TestCase):
    def test_settings_and_both_profiles(self):
        for name in ("settings.ini", "profiles/home.ini", "profiles/office.ini"):
            with self.subTest(file=name):
                cp = configparser.ConfigParser(interpolation=None, inline_comment_prefixes=("#", ";"))
                cp.read(ROOT / name, encoding="utf-8")
                configure.validate(cp)
                for prayer, value in DELAYS.items():
                    self.assertEqual(cp.getint("behavior", f"iqama_{prayer}_minutes"), value)

    def test_validation_requires_nonnegative_whole_minutes(self):
        for prayer in DELAYS:
            key = f"iqama_{prayer}_minutes"
            for invalid in ("-1", "5.5", "invalid"):
                with self.subTest(key=key, invalid=invalid):
                    cp = configure.read()
                    cp.set("behavior", key, invalid)
                    with self.assertRaises((ValueError, configparser.Error)):
                        configure.validate(cp)
            cp = configure.read()
            cp.remove_option("behavior", key)
            with self.subTest(key=key, invalid="missing"):
                with self.assertRaises(configparser.Error):
                    configure.validate(cp)
            cp.set("behavior", key, "0")
            configure.validate(cp)

    def test_prayer_wizard_edits_and_persists_iqama_without_losing_comments(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "settings.ini"
            original = (ROOT / "settings.ini").read_text(encoding="utf-8")
            path.write_text(original, encoding="utf-8")
            prompts = []

            def answer(message):
                prompts.append(message)
                return "42" if message.startswith("Asr Iqama delay") else ""

            with mock.patch.object(configure, "PATH", path), \
                 mock.patch("sys.argv", ["configure.py", "--widget", "prayer"]), \
                 mock.patch("builtins.input", side_effect=answer), \
                 contextlib.redirect_stdout(io.StringIO()):
                configure.main()
                cp = configure.read()
                configure.validate(cp)
            self.assertEqual(cp.getint("behavior", "iqama_asr_minutes"), 42)
            self.assertEqual(cp.getint("behavior", "iqama_fajr_minutes"), 30)
            for prayer in DELAYS:
                self.assertTrue(any(f"{prayer.capitalize()} Iqama delay" in p for p in prompts))
            self.assertIn("# Iqama delays in minutes", path.read_text(encoding="utf-8"))

    def test_profile_activation_restores_profile_specific_iqama(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            current_path = tmp_path / "settings.ini"
            profiles_path = tmp_path / "profiles"
            profiles_path.mkdir()
            current_path.write_text((ROOT / "settings.ini").read_text(encoding="utf-8"), encoding="utf-8")
            for name in ("home", "office"):
                data = (ROOT / "profiles" / f"{name}.ini").read_text(encoding="utf-8")
                if name == "office":
                    data = data.replace("iqama_asr_minutes = 15", "iqama_asr_minutes = 45")
                (profiles_path / f"{name}.ini").write_text(data, encoding="utf-8")
            with mock.patch.object(configure, "PATH", current_path), \
                 mock.patch.object(configure, "PROFILES", profiles_path):
                configure.use_profile("office")
                self.assertEqual(configure.read().getint("behavior", "iqama_asr_minutes"), 45)
                configure.use_profile("home")
                self.assertEqual(configure.read().getint("behavior", "iqama_asr_minutes"), 15)


if __name__ == "__main__":
    unittest.main()
