#!/usr/bin/env python3
"""Read live keymap + physical geometry from a Vial keyboard over Linux hidraw.

Pure Python 3 standard library (no pip/system HID dependencies).
Caches the parsed snapshot to ~/.local/state/omarchy/vial-hud-cache.json so
the overlay continues working when the keyboard is unplugged.
"""

from __future__ import annotations

import argparse
import datetime
import glob
import json
import lzma
import math
import os
import select
import struct
import sys
from pathlib import Path
from typing import Any

DEFAULT_CACHE = Path.home() / ".local" / "state" / "omarchy" / "vial-hud-cache.json"

# Basic QMK keycodes (0x0000..0x00FF)
BASIC_KEYCODES: dict[int, tuple[str, str]] = {
    0x0000: ("", "none"),
    0x0001: ("▽", "trns"),
    # Letters
    **{0x0004 + i: (chr(ord("A") + i), "alpha") for i in range(26)},
    # Numbers
    0x001E: ("1", "num"),
    0x001F: ("2", "num"),
    0x0020: ("3", "num"),
    0x0021: ("4", "num"),
    0x0022: ("5", "num"),
    0x0023: ("6", "num"),
    0x0024: ("7", "num"),
    0x0025: ("8", "num"),
    0x0026: ("9", "num"),
    0x0027: ("0", "num"),
    # Editing / Control
    0x0028: ("Ent", "action"),
    0x0029: ("Esc", "action"),
    0x002A: ("Bksp", "action"),
    0x002B: ("Tab", "action"),
    0x002C: ("Spc", "action"),
    0x002D: ("-", "sym"),
    0x002E: ("=", "sym"),
    0x002F: ("[", "sym"),
    0x0030: ("]", "sym"),
    0x0031: ("\\", "sym"),
    0x0032: ("#", "sym"),
    0x0033: (";", "sym"),
    0x0034: ("'", "sym"),
    0x0035: ("`", "sym"),
    0x0036: (",", "sym"),
    0x0037: (".", "sym"),
    0x0038: ("/", "sym"),
    0x0039: ("Caps", "mod"),
    # F1..F12
    **{0x003A + i: (f"F{i + 1}", "fn") for i in range(12)},
    0x0046: ("PrtSc", "fn"),
    0x0047: ("ScrLk", "fn"),
    0x0048: ("Pause", "fn"),
    0x0049: ("Ins", "nav"),
    0x004A: ("Home", "nav"),
    0x004B: ("PgUp", "nav"),
    0x004C: ("Del", "action"),
    0x004D: ("End", "nav"),
    0x004E: ("PgDn", "nav"),
    0x004F: ("→", "nav"),
    0x0050: ("←", "nav"),
    0x0051: ("↓", "nav"),
    0x0052: ("↑", "nav"),
    # Numpad
    0x0053: ("Num", "mod"),
    0x0054: ("/", "num"),
    0x0055: ("*", "num"),
    0x0056: ("-", "num"),
    0x0057: ("+", "num"),
    0x0058: ("Ent", "action"),
    0x0059: ("1", "num"),
    0x005A: ("2", "num"),
    0x005B: ("3", "num"),
    0x005C: ("4", "num"),
    0x005D: ("5", "num"),
    0x005E: ("6", "num"),
    0x005F: ("7", "num"),
    0x0060: ("8", "num"),
    0x0061: ("9", "num"),
    0x0062: ("0", "num"),
    0x0063: (".", "num"),
    0x0064: ("\\", "sym"),
    0x0065: ("Menu", "mod"),
    # F13..F24
    **{0x0068 + i: (f"F{i + 13}", "fn") for i in range(12)},
    # Media (QMK v0.20+ basic range)
    0x00A8: ("Mute", "media"),
    0x00A9: ("Vol+", "media"),
    0x00AA: ("Vol-", "media"),
    0x00AB: ("Next", "media"),
    0x00AC: ("Prev", "media"),
    0x00AD: ("Stop", "media"),
    0x00AE: ("Play", "media"),
    0x00BD: ("Bri+", "media"),
    0x00BE: ("Bri-", "media"),
    # Modifiers
    0x00E0: ("LCtl", "mod"),
    0x00E1: ("LSft", "mod"),
    0x00E2: ("LAlt", "mod"),
    0x00E3: ("LGui", "mod"),
    0x00E4: ("RCtl", "mod"),
    0x00E5: ("RSft", "mod"),
    0x00E6: ("RAlt", "mod"),
    0x00E7: ("RGui", "mod"),
}

SHIFTED_SYMBOLS: dict[int, str] = {
    0x001E: "!",
    0x001F: "@",
    0x0020: "#",
    0x0021: "$",
    0x0022: "%",
    0x0023: "^",
    0x0024: "&",
    0x0025: "*",
    0x0026: "(",
    0x0027: ")",
    0x002D: "_",
    0x002E: "+",
    0x002F: "{",
    0x0030: "}",
    0x0031: "|",
    0x0033: ":",
    0x0034: '"',
    0x0035: "~",
    0x0036: "<",
    0x0037: ">",
    0x0038: "?",
}


def format_mod_prefix(mod_bits: int) -> str:
    parts = []
    if mod_bits & 0x01:
        parts.append("C")
    if mod_bits & 0x02:
        parts.append("S")
    if mod_bits & 0x04:
        parts.append("A")
    if mod_bits & 0x08:
        parts.append("G")
    return "".join(parts)


def decode_keycode(code: int) -> tuple[str, str]:
    """Decode a 16-bit QMK / Vial keycode into (short_label, kind)."""
    if code in BASIC_KEYCODES:
        return BASIC_KEYCODES[code]

    # Modified basic keycodes: 0x0100..0x1FFF
    if 0x0100 <= code <= 0x1FFF:
        mods = (code >> 8) & 0x1F
        base = code & 0xFF
        # Pure Shift + symbol/number -> show shifted glyph directly
        if (mods & 0x0F) == 0x02 and base in SHIFTED_SYMBOLS:
            return (SHIFTED_SYMBOLS[base], "sym")
        base_lbl, _ = BASIC_KEYCODES.get(base, (f"0x{base:02X}", "other"))
        prefix = format_mod_prefix(mods & 0x0F)
        return (f"{prefix}+{base_lbl}" if prefix else base_lbl, "mod")

    # Mod-Tap: 0x2000..0x3FFF
    if 0x2000 <= code <= 0x3FFF:
        mods = (code >> 8) & 0x1F
        base = code & 0xFF
        base_lbl, _ = BASIC_KEYCODES.get(base, ("?", "other"))
        prefix = format_mod_prefix(mods & 0x0F)
        return (f"{base_lbl}/{prefix}" if prefix else base_lbl, "modtap")

    # Layer-Tap: 0x4000..0x4FFF -> LT(layer, kc)
    if 0x4000 <= code <= 0x4FFF:
        layer = (code >> 8) & 0x0F
        base = code & 0xFF
        base_lbl, _ = BASIC_KEYCODES.get(base, ("?", "other"))
        return (f"{base_lbl}/L{layer}", "layer")

    # QMK v0.20+ (Vial proto 6) Layer keycodes
    if 0x5200 <= code <= 0x521F:
        return (f"TO{code & 0x1F}", "layer")
    if 0x5220 <= code <= 0x523F:
        return (f"MO{code & 0x1F}", "layer")
    if 0x5240 <= code <= 0x525F:
        return (f"DF{code & 0x1F}", "layer")
    if 0x5260 <= code <= 0x527F:
        return (f"TG{code & 0x1F}", "layer")
    if 0x5280 <= code <= 0x529F:
        return (f"OSL{code & 0x1F}", "layer")
    if 0x52C0 <= code <= 0x52DF:
        return (f"TT{code & 0x1F}", "layer")
    if 0x52A0 <= code <= 0x52BF:
        return (f"LM{code & 0x1F}", "layer")

    # Legacy QMK (Vial proto < 6) Layer keycodes
    if 0x5100 <= code <= 0x510F:
        return (f"MO{code & 0x0F}", "layer")
    if 0x5300 <= code <= 0x530F:
        return (f"TG{code & 0x0F}", "layer")
    if 0x5400 <= code <= 0x540F:
        return (f"OSL{code & 0x0F}", "layer")

    # Tap Dance
    if 0x5700 <= code <= 0x57FF:
        return (f"TD{code & 0xFF}", "special")

    # Macros
    if 0x7700 <= code <= 0x77FF:
        return (f"M{code & 0xFF}", "special")

    # Special Quantum
    if code == 0x7C00 or code == 0x5C00:
        return ("BOOT", "special")
    if code == 0x7C73:
        return ("CapsW", "mod")

    return (f"{code:04X}", "other")


def find_vial_hidraw() -> str | None:
    """Return /dev/hidrawN for the first connected Vial Raw HID interface."""
    for sys_path in sorted(glob.glob("/sys/class/hidraw/hidraw*")):
        name = os.path.basename(sys_path)
        try:
            uevent = Path(sys_path, "device", "uevent").read_text(errors="ignore")
            if "vial:f64c2b3c" not in uevent:
                continue
            desc = Path(sys_path, "device", "report_descriptor").read_bytes()
            # Usage Page 0xFF60 (Raw HID) + Usage 0x61
            if b"\x06\x60\xff" in desc and b"\x09\x61" in desc:
                return f"/dev/{name}"
        except OSError:
            continue
    return None


def hid_xfer(fd: int, payload: bytes, timeout: float = 1.0) -> bytes:
    buf = bytes([0x00]) + payload.ljust(32, b"\x00")
    os.write(fd, buf)
    ready, _, _ = select.select([fd], [], [], timeout)
    if not ready:
        raise TimeoutError("Timed out reading from Vial HID device")
    return os.read(fd, 32)


def decode_layout_options(definition: dict[str, Any], raw_bits: int) -> dict[int, int]:
    """Decode VIA layout_options bitmask into {option_index: selected_value}."""
    labels = definition.get("layouts", {}).get("labels", [])
    options: dict[int, int] = {}
    bit_pos = 0
    for idx in reversed(range(len(labels))):
        entry = labels[idx]
        if isinstance(entry, list):
            choices = max(1, len(entry) - 1)
            bits = max(1, (choices - 1).bit_length())
        else:
            bits = 1
        mask = (1 << bits) - 1
        options[idx] = (raw_bits >> bit_pos) & mask
        bit_pos += bits
    return options


def parse_kle_keys(
    definition: dict[str, Any],
    layout_options: dict[int, int],
) -> list[dict[str, Any]]:
    """Parse Vial KLE layout array into physical key rectangles with matrix (row, col)."""
    keymap = definition.get("layouts", {}).get("keymap", [])
    keys: list[dict[str, Any]] = []

    r = 0.0
    rx = 0.0
    ry = 0.0
    cur_x = 0.0
    cur_y = 0.0

    for row in keymap:
        if not isinstance(row, list):
            continue
        w = 1.0
        h = 1.0
        for item in row:
            if isinstance(item, dict):
                if "r" in item:
                    r = float(item["r"])
                if "rx" in item:
                    rx = float(item["rx"])
                    cur_x = rx
                    cur_y = ry
                if "ry" in item:
                    ry = float(item["ry"])
                    cur_x = rx
                    cur_y = ry
                if "x" in item:
                    cur_x += float(item["x"])
                if "y" in item:
                    cur_y += float(item["y"])
                if "w" in item:
                    w = float(item["w"])
                if "h" in item:
                    h = float(item["h"])
            elif isinstance(item, str):
                parts = item.split("\n")
                # Skip encoder indicators ('e' in slot 9)
                is_encoder = len(parts) > 9 and parts[9].strip() == "e"
                # Check layout option filter (slot 3: "opt_idx,opt_val")
                keep = not is_encoder
                if keep and len(parts) > 3 and "," in parts[3]:
                    try:
                        opt_idx_s, opt_val_s = parts[3].split(",", 1)
                        opt_idx = int(opt_idx_s.strip())
                        opt_val = int(opt_val_s.strip())
                        if layout_options.get(opt_idx, 0) != opt_val:
                            keep = False
                    except ValueError:
                        pass

                if keep and "," in parts[0]:
                    try:
                        mr_s, mc_s = parts[0].split(",", 1)
                        mr, mc = int(mr_s.strip()), int(mc_s.strip())
                        keys.append(
                            {
                                "x": cur_x,
                                "y": cur_y,
                                "w": w,
                                "h": h,
                                "r": r,
                                "rx": rx,
                                "ry": ry,
                                "row": mr,
                                "col": mc,
                            }
                        )
                    except ValueError:
                        pass

                cur_x += w
                w = 1.0
                h = 1.0
        cur_y += 1.0
        cur_x = rx

    return keys


def normalize_geometry(keys: list[dict[str, Any]]) -> tuple[float, float]:
    """Shift all keys so the rotated bounding box starts at (0, 0). Returns (width, height)."""
    if not keys:
        return (0.0, 0.0)

    min_x = float("inf")
    min_y = float("inf")
    max_x = float("-inf")
    max_y = float("-inf")

    for k in keys:
        rad = math.radians(k["r"])
        cos_r = math.cos(rad)
        sin_r = math.sin(rad)
        rx, ry = k["rx"], k["ry"]
        corners = [
            (k["x"], k["y"]),
            (k["x"] + k["w"], k["y"]),
            (k["x"], k["y"] + k["h"]),
            (k["x"] + k["w"], k["y"] + k["h"]),
        ]
        for cx, cy in corners:
            dx, dy = cx - rx, cy - ry
            tx = rx + dx * cos_r - dy * sin_r
            ty = ry + dx * sin_r + dy * cos_r
            min_x = min(min_x, tx)
            min_y = min(min_y, ty)
            max_x = max(max_x, tx)
            max_y = max(max_y, ty)

    for k in keys:
        k["x"] = round(k["x"] - min_x, 4)
        k["y"] = round(k["y"] - min_y, 4)
        k["rx"] = round(k["rx"] - min_x, 4)
        k["ry"] = round(k["ry"] - min_y, 4)

    return (round(max_x - min_x, 4), round(max_y - min_y, 4))


def read_live_vial(layers_to_read: tuple[int, int] = (0, 1)) -> dict[str, Any]:
    dev_path = find_vial_hidraw()
    if not dev_path:
        raise FileNotFoundError("No connected Vial keyboard found on /dev/hidraw*")

    fd = os.open(dev_path, os.O_RDWR)
    try:
        def_size = struct.unpack("<I", hid_xfer(fd, b"\xfe\x01")[:4])[0]
        raw_def = bytearray()
        for blk in range((def_size + 31) // 32):
            raw_def.extend(hid_xfer(fd, b"\xfe\x02" + struct.pack("<I", blk)))
        definition = json.loads(lzma.decompress(bytes(raw_def[:def_size])))

        layer_count = hid_xfer(fd, b"\x11")[1]
        opt_resp = hid_xfer(fd, b"\x02\x02")
        raw_opts = struct.unpack(">I", opt_resp[2:6])[0]
        layout_options = decode_layout_options(definition, raw_opts)

        rows = int(definition["matrix"]["rows"])
        cols = int(definition["matrix"]["cols"])
        needed_layers = min(layer_count, max(layers_to_read) + 1)
        total_bytes = needed_layers * rows * cols * 2
        buf = bytearray()
        offset = 0
        while offset < total_bytes:
            sz = min(28, total_bytes - offset)
            resp = hid_xfer(fd, struct.pack(">BHB", 0x12, offset, sz))
            buf.extend(resp[4 : 4 + sz])
            offset += sz
    finally:
        os.close(fd)

    def get_code(layer: int, r: int, c: int) -> int:
        if layer >= needed_layers or r >= rows or c >= cols:
            return 0
        idx = (layer * rows * cols + r * cols + c) * 2
        return struct.unpack(">H", buf[idx : idx + 2])[0]

    l0_idx, l1_idx = layers_to_read
    keys = parse_kle_keys(definition, layout_options)
    board_w, board_h = normalize_geometry(keys)

    for k in keys:
        c0 = get_code(l0_idx, k["row"], k["col"])
        c1 = get_code(l1_idx, k["row"], k["col"])
        l0_lbl, l0_kind = decode_keycode(c0)
        l1_lbl, l1_kind = decode_keycode(c1)

        # Hide redundant Layer 1 sub-legends (KC_NO, KC_TRNS, or identical to Layer 0)
        if c1 in (0x0000, 0x0001) or l1_lbl == l0_lbl:
            l1_lbl = ""
            l1_kind = "none"

        k["l0"] = l0_lbl
        k["l0Kind"] = l0_kind
        k["l1"] = l1_lbl
        k["l1Kind"] = l1_kind

    return {
        "ok": True,
        "source": "live",
        "device": dev_path,
        "boardName": definition.get("name", "Vial Keyboard"),
        "updatedAt": datetime.datetime.now().strftime("%H:%M"),
        "layerCount": layer_count,
        "layers": [l0_idx, l1_idx],
        "boardWidth": board_w,
        "boardHeight": board_h,
        "keys": keys,
    }


def save_cache(cache_path: Path, data: dict[str, Any]) -> None:
    cache_path.parent.mkdir(parents=True, exist_ok=True)
    tmp = cache_path.with_suffix(".tmp")
    tmp.write_text(json.dumps(data, ensure_ascii=False, indent=2))
    tmp.replace(cache_path)


def load_cache(cache_path: Path) -> dict[str, Any] | None:
    if not cache_path.is_file():
        return None
    try:
        data = json.loads(cache_path.read_text())
        if isinstance(data, dict) and data.get("keys"):
            data["source"] = "cache"
            data["ok"] = True
            return data
    except (OSError, json.JSONDecodeError):
        return None
    return None


def main() -> int:
    parser = argparse.ArgumentParser(description="Read Vial keyboard layout for Omarchy HUD")
    parser.add_argument("--cache", type=Path, default=DEFAULT_CACHE, help="Cache JSON path")
    parser.add_argument("--layers", default="0,1", help="Two layer indices to show (default: 0,1)")
    args = parser.parse_args()

    try:
        l0, l1 = [int(x.strip()) for x in args.layers.split(",", 1)]
    except ValueError:
        l0, l1 = 0, 1

    try:
        data = read_live_vial((l0, l1))
        try:
            save_cache(args.cache, data)
        except OSError:
            pass
        print(json.dumps(data, ensure_ascii=False))
        return 0
    except Exception as exc:
        cached = load_cache(args.cache)
        if cached:
            cached["warning"] = str(exc)
            print(json.dumps(cached, ensure_ascii=False))
            return 0
        print(json.dumps({"ok": False, "error": str(exc), "keys": []}))
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
