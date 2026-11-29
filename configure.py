#!/usr/bin/env python3
"""Interactive editor for the shared settings.ini (no extra dependencies).

Run `python3 configure.py`, press Enter to retain any existing value.
Alternatively edit settings.ini directly; all four widgets read that file.
"""

import argparse
import configparser
import pathlib
import re
import sys
import tempfile

from workers import layout

PATH = pathlib.Path(__file__).resolve().with_name("settings.ini")
PROFILES = PATH.with_name("profiles")


def profile_path(name):
    # No paths or extensions: profiles live only inside profiles/.
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_-]{0,63}", name):
        raise ValueError("Profile name must use letters, digits, _ or -, starting with a letter or digit")
    return PROFILES / f"{name}.ini"


def write_atomic(path, content):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent,
                                     prefix=f".{path.name}-", delete=False) as out:
        temp = pathlib.Path(out.name)
        try:
            out.write(content)
            out.flush()
        except BaseException:
            temp.unlink(missing_ok=True)
            raise
    try:
        temp.replace(path)
    finally:
        temp.unlink(missing_ok=True)


def use_profile(name):
    path = profile_path(name)
    if not path.is_file():
        raise ValueError(f"No saved profile named {name!r}")
    profile = configparser.ConfigParser(
        interpolation=None, inline_comment_prefixes=("#", ";")
    )
    if not profile.read(path, encoding="utf-8"):
        raise ValueError(f"Cannot load {path}")
    validate(profile)  # Never replace a valid active file with an invalid profile.
    write_atomic(PATH, path.read_text(encoding="utf-8"))


def save_profile(name, cp):
    validate(cp)
    path = profile_path(name)
    write_atomic(path, PATH.read_text(encoding="utf-8"))
    return path


def read():
    cp = configparser.ConfigParser(
        interpolation=None, inline_comment_prefixes=("#", ";")
    )
    if not cp.read(PATH, encoding="utf-8"):
        raise ValueError(f"Could not find {PATH}")
    return cp


def validate(cp):
    loc = cp["location"]
    if loc.get("mode") not in ("city", "coordinates"):
        raise ValueError("location.mode must be city or coordinates")
    if loc["mode"] == "city":
        if not loc.get("city", "").strip() or not loc.get("country", "").strip():
            raise ValueError("City and country are required for city mode")
    else:
        latitude, longitude = float(loc["latitude"]), float(loc["longitude"])
        if not (-90 <= latitude <= 90 and -180 <= longitude <= 180):
            raise ValueError("Coordinates out of range")
    method = loc.get("method", "auto")
    if method != "auto" and int(method) < 0:
        raise ValueError("Invalid method ID")
    if loc.getint("school") not in (0, 1):
        raise ValueError("school must be 0 or 1")
    if loc.getint("midnight_mode") not in (0, 1):
        raise ValueError("midnight_mode must be 0 or 1")
    for key in ("prayer_scale", "date_scale", "weather_scale", "sun_moon_scale"):
        scale = cp.getfloat("appearance", key)
        if not 0.3 <= scale <= 3:
            raise ValueError(f"{key} must be between 0.3 and 3")
    timeline_mode = cp.get("appearance", "sun_moon_timeline_mode", fallback="bar")
    if timeline_mode not in ("bar", "curve"):
        raise ValueError("appearance.sun_moon_timeline_mode must be bar or curve")
    if cp.getint("behavior", "elapsed_minutes") < 0:
        raise ValueError("elapsed_minutes must be nonnegative")
    for prayer in ("fajr", "dhuhr", "asr", "maghrib", "isha"):
        key = f"iqama_{prayer}_minutes"
        if cp.getint("behavior", key) < 0:
            raise ValueError(f"{key} must be nonnegative")
    if cp.getint("behavior", "hover_failsafe_seconds", fallback=5) < 0:
        raise ValueError("hover_failsafe_seconds must be nonnegative")
    if cp.getint("behavior", "date_weather_hover_failsafe_seconds") < 0:
        raise ValueError("date_weather_hover_failsafe_seconds must be nonnegative")
    cp.getboolean("behavior", "hover_debug_outline", fallback=False)
    cp.getint("behavior", "hijri_offset_days")
    cp.getboolean("behavior", "athan_enabled")
    cp.getboolean("behavior", "notifications_enabled", fallback=True)
    cp.getboolean("behavior", "notify_prayer_at_time", fallback=True)
    cp.getboolean("behavior", "notify_fasting_days", fallback=True)
    minutes = cp.getint("behavior", "notify_prayer_minutes", fallback=20)
    if not 0 <= minutes <= 60:
        raise ValueError("notify_prayer_minutes must be between 0 and 60")
    if not 5 <= cp.getint("behavior", "weather_refresh_minutes") <= 180:
        raise ValueError("weather_refresh_minutes must be between 5 and 180")
    for key in ("weather_icon_x", "weather_icon_y"):
        value = cp.getfloat(
            "appearance", key, fallback=174 if key.endswith("_x") else -13
        )
        if not -400 <= value <= 700:
            raise ValueError(f"{key} must be between -400 and 700")
    if not 40 <= cp.getfloat("appearance", "weather_icon_size", fallback=137) <= 400:
        raise ValueError("weather_icon_size must be between 40 and 400")
    date_mode = cp.get("appearance", "date_weather_mode")
    if date_mode not in ("date_only", "date_and_weather"):
        raise ValueError(
            "date_weather_mode must be date_only or date_and_weather"
        )
    if not 40 <= cp.getfloat("appearance", "date_weather_clock_size") <= 300:
        raise ValueError("date_weather_clock_size must be between 40 and 300")
    if (
        not 20
        <= cp.getfloat("appearance", "date_weather_hover_temp_size")
        <= 250
    ):
        raise ValueError("date_weather_hover_temp_size must be between 20 and 250")
    if (
        not 20
        <= cp.getfloat("appearance", "date_weather_icon_size")
        <= 250
    ):
        raise ValueError("date_weather_icon_size must be between 20 and 250")
    for key in ("date_weather_icon_dx", "date_weather_icon_dy"):
        value = cp.getfloat("appearance", key)
        if not -300 <= value <= 300:
            raise ValueError(f"{key} must be between -300 and 300")
    if not cp.get("appearance", "font").strip():
        raise ValueError("font must not be empty")
    for kind in layout.WIDGETS:
        if cp.has_option('layout', kind + '_output'):
            layout._layout_intent(cp, kind)  # reject malformed saved intent
    for key in (
        "prayer_x",
        "prayer_y",
        "date_x",
        "date_y",
        "weather_x",
        "weather_y",
        "sun_moon_x",
        "sun_moon_y",
    ):
        cp.getint("placement", key)


def prompt(label, value):
    new = input(f"{label} [{value}]: ").strip()
    return new if new else value


def change(cp, section, key, label):
    cp[section][key] = prompt(label, cp[section][key])


def save_preserving_comments(cp):
    """Update values, layout metadata, and obsolete Wayland comment blocks.

    Unlike ConfigParser.write(), this retains the project's human explanations.
    All saving actions use the same atomic replacement.
    """
    source = PATH.read_text(encoding='utf-8')
    # Migration of comments only. Existing placement values are preserved unless
    # --layout/--reflow-layout explicitly recalculates them.
    source = re.sub(
        r'(?m)^# Native Wayland output-local requests passed to Conky gap_x/gap_y\.\n'
        r'(?:^#.*\n){0,8}?(?=prayer_x\s*=)',
        '# X11/XWayland virtual-desktop coordinates passed to Conky gap_x/gap_y.\n'
        '# Recalculate via configure.py --reflow-layout after switching back.\n'
        '# Monitor/anchor/margins are recorded in [layout] when using --layout.\n',
        source,
    )
    source = source.replace(
        '# Do not mistake the intended output for an enforced Wayland assignment.',
        '# The output name and anchor generate global X11/XWayland coordinates.',
    )
    lines = source.splitlines(keepends=True)
    section = None
    output = []
    seen = set()
    present_sections = set()

    def append_missing(current):
        if current is None or not cp.has_section(current):
            return
        for key, value in cp.items(current):
            if (current, key) not in seen:
                output.append(f'{key} = {value}\n')
                seen.add((current, key))

    for line in lines:
        match = re.match(r'^\s*\[([\w_]+)\]\s*$', line.strip())
        if match:
            append_missing(section)
            section = match.group(1)
            present_sections.add(section)
        item = re.match(r'^(\s*([\w_]+)\s*=\s*)([^\r\n]*)(\r?\n?)$', line)
        if item and section and cp.has_option(section, item.group(2)):
            key = item.group(2)
            line = item.group(1) + cp[section][key] + (item.group(4) or '\n')
            seen.add((section, key))
        output.append(line)
    append_missing(section)
    for section in cp.sections():
        if section not in present_sections:
            output.append(f'\n[{section}]\n')
            append_missing(section)
    write_atomic(PATH, ''.join(output))


def main():
    parser = argparse.ArgumentParser(description="Configure the Conky widgets")
    parser.add_argument(
        "--widget",
        choices=(
            "prayer",
            "date",
            "weather",
            "sun_moon",
            "all",
            "shared",
        ),
        help="configure any widget or all four (prompt if omitted)",
    )
    profiles = parser.add_mutually_exclusive_group()
    profiles.add_argument("--save-profile", metavar="NAME",
                          help="save ALL current settings as a named snapshot (e.g. home)")
    profiles.add_argument("--use-profile", metavar="NAME",
                          help="activate a named full-settings snapshot")
    profiles.add_argument("--list-profiles", action="store_true",
                          help="list saved full-settings profiles")
    parser.add_argument("--show", action="store_true", help="print current values")
    parser.add_argument(
        "--reflow-layout", action="store_true",
        help="recalculate requested coordinates from saved output/anchor/margins",
    )
    parser.add_argument("--check", action="store_true", help="validate settings")
    parser.add_argument(
        "--screens", action="store_true", help="list detected monitor geometry"
    )
    parser.add_argument(
        "--layout",
        action="store_true",
        help="interactive monitor-aware placement assistant",
    )
    parser.add_argument(
        "--manual-screens",
        action="store_true",
        help="enter monitor coordinates manually and save for later layout checks",
    )
    parser.add_argument(
        "--check-layout",
        action="store_true",
        help="check intended window rectangles and stale geometry (not Cairo ink)",
    )
    parser.add_argument(
        "--save-layout",
        metavar="NAME",
        help="save scales and named-output/anchor intent as a reusable preset",
    )
    parser.add_argument(
        "--use-layout",
        metavar="NAME",
        help="reflow saved anchor/output plan for current screens",
    )
    parser.add_argument(
        "--list-layouts", action="store_true", help="list saved layout presets"
    )
    args = parser.parse_args()
    if (args.save_profile or args.use_profile or args.list_profiles) and (
        args.widget or args.show or args.check or args.screens or args.layout
        or args.manual_screens or args.check_layout or args.reflow_layout or args.save_layout
        or args.use_layout or args.list_layouts
    ):
        parser.error("profile actions operate on all settings and must be used alone")
    if args.list_profiles:
        names = sorted(p.stem for p in PROFILES.glob("*.ini") if p.is_file())
        print("Saved profiles: " + (", ".join(names) or "(none)"))
        return
    if args.use_profile:
        use_profile(args.use_profile)
        print(f"Activated full-settings profile {args.use_profile!r}. Restart all four Conky widgets.")
        return
    if args.widget == "shared" and (
        args.layout or args.check_layout or args.reflow_layout or args.save_layout or args.use_layout
    ):
        parser.error("--widget shared is for the configuration wizard, not layouts")
    cp = read()
    if args.save_profile:
        path = save_profile(args.save_profile, cp)
        print(f"Saved all current settings to {path}")
        return
    if args.screens:
        displays, source = layout.monitors()
        layout.show_screens(displays, source)
        return
    if args.manual_screens:
        displays = layout.enter_manual_monitors()
        layout.save_manual_monitors(displays)
        print("Saved screen geometry for the layout wizard and future checks.")
        return
    if args.check_layout:
        validate(cp)
        layout.check_layout(cp, args.widget or "all")
        return
    if args.list_layouts:
        print("Saved layouts: " + (", ".join(layout.list_layouts()) or "(none)"))
        return
    if args.save_layout:
        validate(cp)
        path = layout.save_layout(cp, args.save_layout, args.widget or "all")
        print(f"Saved layout: {path}")
        return
    if args.use_layout:
        if layout.use_layout(cp, args.use_layout, args.widget or "all") is None:
            return
        validate(cp)
        save_preserving_comments(cp)
        print(
            f"Activated layout {args.use_layout} for {args.widget or 'all'}. Restart affected Conky instances; confirm actual output on KDE."
        )
        return
    if args.reflow_layout:
        if layout.reflow(cp, args.widget or "all") is None:
            return
        validate(cp)
        save_preserving_comments(cp)
        print('Saved global X11/XWayland positions; restart affected widgets and verify placement.')
        return
    if args.layout:
        if layout.wizard(cp, args.widget or "all") is None:
            return
        validate(cp)
        save_preserving_comments(cp)
        print(
            f"Saved global X11/XWayland placement for {args.widget or 'all'}. Restart affected Conky instances; verify physical output on KDE."
        )
        return
    if args.show:
        for section in cp.sections():
            print(f"[{section}]")
            for key, value in cp.items(section):
                print(f"  {key} = {value}")
        return
    if args.check:
        validate(cp)
        print("settings.ini: valid")
        return

    print("\nConky widget setup")
    print(
        "Press Enter to keep the displayed value. Changes are written to settings.ini;"
    )
    print("you may edit settings.ini by hand at any time.\n")
    target = args.widget or prompt(
        "Configure: prayer / date / weather / sun_moon / all / shared",
        "all",
    )
    if target not in (
        "prayer",
        "date",
        "weather",
        "sun_moon",
        "shared",
        "all",
    ):
        raise ValueError(
            "Choose prayer, date, weather, sun_moon, shared, or all"
        )

    if target in ("all", "shared"):
        print("\nShared settings (location and font affect all four widgets)")
        current_mode = cp["location"]["mode"]
        choice = prompt(
            "Location: 1 = city/country, 2 = coordinates",
            "1" if current_mode == "city" else "2",
        )
        if choice not in ("1", "2"):
            raise ValueError("Please choose 1 or 2")
        cp["location"]["mode"] = "city" if choice == "1" else "coordinates"
        if choice == "1":
            for key, label in [
                ("city", "City"),
                ("country", "Country"),
                ("state", "State/region (optional)"),
            ]:
                change(cp, "location", key, label)
        else:
            change(cp, "location", "latitude", "Latitude")
            change(cp, "location", "longitude", "Longitude")
        change(cp, "location", "method", "Prayer calculation method (auto or ID)")
        change(cp, "location", "school", "Asr school (0 = standard, 1 = Hanafi)")
        change(cp, "location", "midnight_mode", "Midnight convention (0 or 1)")
        change(cp, "appearance", "font", "Font (must be installed)")

    if target in ("all", "shared", "prayer", "date"):
        # These are suite-wide controls shared by Prayer Times and Date.
        for key, default in (("notifications_enabled", "yes"),
                             ("notify_prayer_minutes", "20"),
                             ("notify_prayer_at_time", "yes"),
                             ("notify_fasting_days", "yes")):
            cp["behavior"].setdefault(key, default)
        print("\nDesktop notifications (Prayer Times + Hijri Date)")
        change(cp, "behavior", "notifications_enabled", "Enable notifications (yes/no)")
        change(cp, "behavior", "notify_prayer_minutes", "Pre-event reminder lead (0..60 min; 0 disables)")
        change(cp, "behavior", "notify_prayer_at_time", "Notify at each of the five prayer times (yes/no)")
        change(cp, "behavior", "notify_fasting_days", "White Days after-Maghrib reminders (yes/no)")

    if target in ("all", "prayer"):
        print("\nPrayer widget only")
        change(cp, "appearance", "prayer_scale", "Prayer widget scale (1.0 = original)")
        change(
            cp, "behavior", "elapsed_minutes", "Auto-show elapsed minutes after Athan"
        )
        print("\nIqama delays after Athan (minutes; elapsed turns red from 5 before to 10 after)")
        for prayer in ("fajr", "dhuhr", "asr", "maghrib", "isha"):
            change(cp, "behavior", f"iqama_{prayer}_minutes",
                   f"{prayer.capitalize()} Iqama delay after Athan (minutes)")
        change(
            cp,
            "behavior",
            "hover_failsafe_seconds",
            "Hover failsafe seconds on Wayland (0 = disable)",
        )
        change(
            cp, "behavior", "hover_debug_outline", "Show hover zone outline (yes/no)"
        )
        change(cp, "behavior", "athan_enabled", "Play Athan audio (yes/no)")

    if target in ("all", "date"):
        print("\nDate/Hijri widget only")
        change(
            cp, "appearance", "date_scale", "Date/clock widget scale (1.0 = original)"
        )
        print("Standalone Weather remains a separate window in either Date mode.")
        change(
            cp,
            "appearance",
            "date_weather_mode",
            "Date mode (date_only / date_and_weather)",
        )
        if cp["appearance"]["date_weather_mode"] == "date_and_weather":
            # These settings adjust the weather section inside the Date window,
            # never the separate Weather widget's size, position, or visibility.
            change(cp, "appearance", "date_weather_clock_size", "Date weather clock size")
            change(
                cp,
                "appearance",
                "date_weather_hover_temp_size",
                "Date weather hover temperature size",
            )
            change(
                cp,
                "appearance",
                "date_weather_icon_size",
                "Date weather icon size",
            )
            change(
                cp,
                "appearance",
                "date_weather_icon_dx",
                "Date weather icon horizontal nudge",
            )
            change(
                cp,
                "appearance",
                "date_weather_icon_dy",
                "Date weather icon vertical nudge",
            )
            change(
                cp,
                "behavior",
                "date_weather_hover_failsafe_seconds",
                "Date weather hover failsafe (seconds)",
            )
        change(cp, "behavior", "hijri_offset_days", "Hijri date offset (days)")

    if target in ("all", "weather"):
        print("\nStandalone Weather widget (independent of Date mode)")
        change(cp, "appearance", "weather_scale", "Weather scale (1.0 = original)")
        change(
            cp,
            "appearance",
            "weather_icon_x",
            "Weather icon X inside widget (left = smaller)",
        )
        change(
            cp,
            "appearance",
            "weather_icon_y",
            "Weather icon Y inside widget (up = smaller)",
        )
        change(
            cp,
            "appearance",
            "weather_icon_size",
            "Weather icon size in pixels (before widget scale)",
        )
        change(
            cp, "behavior", "weather_refresh_minutes", "Weather refresh (5..180 min)"
        )

    if target in ("all", "sun_moon"):
        print("\nCelestial Astrolabe (transparent Sun / Moon)")
        change(
            cp, "appearance", "sun_moon_scale", "Astrolabe scale (1.0 = design size)"
        )
        cp["appearance"].setdefault("sun_moon_timeline_mode", "bar")
        change(cp, "appearance", "sun_moon_timeline_mode",
               "24-hour light display (bar / curve)")

    if target != "shared":
        print("\nPosition / screen layout")
        placement_method = prompt(
            "Position: keep / auto (monitor and corner) / manual (X/Y)", "keep"
        ).lower()
        if placement_method == "auto":
            if layout.wizard(cp, target) is None:
                print("Positioning cancelled; retaining previous X/Y settings.")
        elif placement_method == "manual":
            for kind in ("prayer", "date", "weather", "sun_moon"):
                if target not in ("all", kind):
                    continue
                for coordinate in ("x", "y"):
                    change(
                        cp,
                        "placement",
                        f"{kind}_{coordinate}",
                        f"{kind.capitalize()} {coordinate.upper()}",
                    )
        elif placement_method != "keep":
            raise ValueError("Position method must be keep, auto or manual")
    validate(cp)
    save_preserving_comments(cp)
    print(
        f"\nSaved {target} settings to {PATH}. You can edit this file directly later."
    )
    print("Apply changes with: python3 restart.py (or --widget NAME)")


if __name__ == "__main__":
    try:
        main()
    except (KeyError, ValueError, configparser.Error) as exc:
        print(f"Configuration error: {exc}", file=sys.stderr)
        sys.exit(2)
    except (EOFError, KeyboardInterrupt):
        print("\nCancelled without saving.", file=sys.stderr)
        sys.exit(1)
