# SPDX-License-Identifier: GPL-3.0-or-later
"""The menu's settings against the registers: every bound value fits its bits, no two settings share a bit, and the defaults give the machine's DIP switch
bytes as the MiSTer MRA (Midway, Set 1) has them, which are also the registers' reset values."""
import pathlib
import re
import tomllib
import unittest

CORE = pathlib.Path(__file__).resolve().parent.parent / "cores/galaga"
DESC = tomllib.loads((CORE / "app/desc.toml").read_text(encoding="utf-8"))


class Settings(unittest.TestCase):
    def test_registers(self):
        regs, used = {}, {}
        for s in DESC["core_setting"]:
            b = s.get("reg_bind")
            if not b:
                continue
            shift, mask = b.get("shift", 0), b["mask"]
            raw = b.get("bytes", list(range(len(s["values"]))))
            self.assertEqual(len(raw), len(s["values"]), s["key"])
            self.assertEqual(len(set(raw)), len(raw), s["key"])
            self.assertLessEqual(mask << shift, 0xFF, s["key"])          # the SDK writes (byte & mask) << shift
            for v in raw:
                self.assertEqual(v & mask, v, s["key"])
            self.assertEqual(used.get(b["reg"], 0) & (mask << shift), 0, s["key"])
            used[b["reg"]] = used.get(b["reg"], 0) | mask << shift
            regs[b["reg"]] = regs.get(b["reg"], 0) | raw[s.get("default", 0)] << shift
        self.assertEqual(regs, {"machine.cfg": 0x00, "machine.dswa": 0x08, "machine.dswb": 0x68})
        v = (CORE / "rtl/galaga_regs.v").read_text()
        self.assertTrue(re.search(r"dswa_r = 8'h08, dswb_r = 8'h68", v))

    def test_picture_and_rom(self):
        v = DESC["video"]
        self.assertEqual((v["w"], v["h"]), (288, 288))
        self.assertEqual((v["x0"], v["y0"]), ((1920 - 288 * v["scale"]) // 2, (1080 - 288 * v["scale"]) // 2))
        self.assertEqual(DESC["rom"][0]["sizes"], [43008])

    def test_unit_names(self):
        """All VHDL goes into one library: a unit of this core with a host unit's name would replace it without an error (it happened with dpram)."""
        def units(files):
            return {n.lower() for f in files if f.suffix == ".vhd" for n in re.findall(r"(?im)^\s*(?:entity|package)\s+(?!body\b)(\w+)\s+is", f.read_text(encoding="latin-1"))}
        root = CORE.parent.parent
        host = units(root / f for f in tomllib.loads((CORE / "stage.toml").read_text())["files"].values())
        own = units(CORE / f for f in tomllib.loads((CORE / "core.toml").read_text())["rtl"])
        self.assertIn("dpram", host)
        self.assertGreater(len(own), 15)
        self.assertEqual(own & host, set())


if __name__ == "__main__":
    unittest.main()
