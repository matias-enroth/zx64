#!/usr/bin/env python3
"""ultzip: zx64 for a C64 Ultimate, as a zip of one folder.

    tools/ultzip.py

Writes build/zx64-ultimate.zip: zx64/zx64.d64 (build/zx64.d64), and beside
it zx64/zx64.cfg (extras/ultimate/zx64.cfg) and zx64/README.txt. Unzipped
at the top of the Ultimate's USB stick or SD card, the folder is where the
boot file looks for zx64's files through the Ultimate's DOS
(c64/stub.asm). The d64 holds the ZX81 ROM: the zip is for your own use.
"""
import os
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

README = """zx64 on a C64 Ultimate, with the C64 CP/M cartridge

1. Unzip this at the top of the Ultimate's USB stick or SD card: the
   folder is then /USB0/zx64, /USB1/zx64, /USB2/zx64 or /SD/zx64.
2. zx64.cfg: Load Settings.
3. zx64.d64: Mount, not Run Disk (it turns the cartridge port off).
4. LOAD "ZX81",8 and RUN.

In that place the boot reads zx64 and its monitor straight from the
stick, through the Ultimate's DOS, not the drive. Anywhere else the drive
gives them, as on any C64. zx64.cfg turns the REU on: zx64 loads through
its first 64K, so anything kept there (a GEOS RAM disk, say) is
overwritten. The settings last until the power is switched off. More:
extras/ultimate/README.md in zx64's source.
"""


def main():
    out = os.path.join(ROOT, "build", "zx64-ultimate.zip")
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        z.write(os.path.join(ROOT, "build", "zx64.d64"), "zx64/zx64.d64")
        z.write(os.path.join(ROOT, "extras", "ultimate", "zx64.cfg"), "zx64/zx64.cfg")
        z.writestr("zx64/README.txt", README.replace("\n", "\r\n"))
    print(f"{os.path.relpath(out, ROOT)}: zx64/ with zx64.d64, zx64.cfg and README.txt, "
          "for the top of a C64 Ultimate's USB stick or SD card")


if __name__ == "__main__":
    main()
