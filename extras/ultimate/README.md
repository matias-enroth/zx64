# ultimate.py: the Ultimate-II+'s REST API from the command line

Drive a C64 or C128 with an Ultimate-II+ from another computer: mount a
disk image, reset the machine, type on it, read and write its memory,
and wait for a byte to change. One Python 3 file, nothing to install,
for the REST API of the Ultimate's firmware 3.11 and later.

It is for test runs on a machine nobody sits at: mount, reset,
start the program, wait for it to say it's done, read the result.

## Commands

    ultimate.py info
    ultimate.py mount FILE [--drive a] [--mode readwrite|readonly|unlinked] [--type d64|g64|d71|g71|d81]
    ultimate.py unmount [--drive a]
    ultimate.py reset
    ultimate.py readmem ADDR LEN [-o FILE]
    ultimate.py writemem ADDR FILE
    ultimate.py drive-mode 1541|1571|1581 [--drive a]
    ultimate.py load-rom FILE [--drive a]
    ultimate.py pause | resume
    ultimate.py type TEXT [--c64]
    ultimate.py wait ADDR VALUE [--timeout S] [--delay S]
    ultimate.py run IMAGE [--drive a] [--wait ADDR VALUE] [--timeout S] [--delay S]

- **`mount`** sends the image to the Ultimate and puts it in the drive;
  the type comes from the file's extension unless `--type` says.
- **`readmem`** prints a hex dump, or writes the bytes to `-o`. `ADDR` is
  hex (`$1C01`, `0x1C01` or `1C01`), `LEN` decimal or hex.
- **`pause`** and **`resume`** stop and restart the CPU (the DMA line;
  the timers run on).
- **`type`** puts `TEXT` into the kernal's keyboard buffer, ten keys at
  a time, each lot once the last has been read: a C128's, or with
  `--c64` a C64's (a C128 in C64 mode too). Letters in either case are
  BASIC's; `\n` or `{return}` is RETURN, `{N}` the PETSCII code N.
- **`wait`** polls a byte until it has the value, and exits 1 after
  `--timeout` seconds (default 30).
- **`run`** mounts an image unlinked and resets; a C128 then starts it
  from its boot sector. With `--wait ADDR VALUE` it first writes VALUE
  XOR `$FF` there, so a flag left from the last run doesn't count, then
  waits as `wait` does.

Each command exits 0 on an HTTP 2xx, and 1 with the status and the body
otherwise.

## Setting it up

    export ULTIMATE_HOST=192.168.1.64       # or host:port

A network password, if the Ultimate has one, comes from
`$ULTIMATE_PASSWORD`, or else the first line of
`~/.config/zx64/ultimate-password` (`$ULTIMATE_PASSWORD_FILE` names
another file). It is sent as the `X-Password` header, to the Ultimate
only (no proxies), and never printed.

From Python:

```python
from ultimate import Ultimate
u = Ultimate("192.168.1.64", None)
u.mount("game.d64", "a")
u.reset()
u.wait(0xC000, 0xA5, 60)
print(u.readmem(0x0400, 1000))
```

Also `.writemem`, `.unmount`, `.pause`, `.resume`, `.type`, `.run`, and
`.request(method, path, params, body)` for the rest of the API.

## Two things the API doesn't say

- **Every read or write of memory is a DMA**, `pause` too. On a C128 the
  Z80 doesn't survive one: it runs on, fetching garbage. On a C64 with
  the CP/M cartridge, the Z80 can lose a byte at each one, as at the
  menu's freeze (above). While a C128's
  Z80 may be running, give `--delay` seconds without polling first, and
  poll only for a flag set once the 8502 has the bus again.
- **On a C128, `readmem` and `writemem` see the RAM bank the MMU's
  `$D506` bits 6-7 pick**, not `$FF00`'s, with ROM and I/O where `$FF00`
  maps them. Below `$0400` is common RAM, the same in both banks.

## zx64.cfg: zx64 on a C64 Ultimate

The Ultimate only passes I/O to a cartridge that pulls GAME or EXROM,
and the CP/M cartridge doesn't, so zx64 says `NO Z80`. `zx64.cfg` sets
the Ultimate up for it. It also turns off a cartridge chosen in the
Ultimate's menu, which would otherwise start beside the CP/M cartridge,
and turns on the Command Interface and the REU.

`make ultimate` makes `build/zx64-ultimate.zip`: a folder `zx64` with
`zx64.d64`, `zx64.cfg` and a `README.txt`.

1. Unzip it at the top of the Ultimate's USB stick or SD card.
2. `zx64.cfg`: **Load Settings**.
3. `zx64.d64`: **Mount**, not Run Disk (it turns the cartridge port off).
4. `LOAD "ZX81",8` and `RUN`.

From `zx64/zx64.d64` at the top of `USB0`, `USB1`, `USB2` or `SD`, the
boot file reads ZX64 and the monitor through the Ultimate's DOS (its
Command Interface), not the drive, if they are the same build as the
boot file. Anywhere else, the drive gives them as on any C64. With the
REU on, the DOS loads each file into the REU and the boot file copies it
into place from there: `RUN` to the `K` cursor in about 3 s.

After such a boot, `LOAD`, F5's monitor files, the monitor's `L` and F7's
ROM come through the DOS too, while the disk in the drive is that d64:
zx64 compares the drive's BAM with the file's before each one. With
another disk mounted, or for a moment after a `SAVE` (the drive writes
the file a little later), they come from the drive. `SAVE`, `W` and `$`
always use the drive. With the REU on, each file goes into the REU and
from there into place: a game loads near instantly. zx64 uses the REU's
first 64K for that: anything kept there, a GEOS RAM disk for one, is
overwritten. The Ultimate keeps the REU's contents until the power is
switched off.

The settings last until the power is switched off. After a Run Disk,
set Cartridge Preference to `Auto`, then start again from step 2.

The Ultimate's menu freezes the C64 while it is up. When the bus comes
back, the CP/M cartridge's Z80 can lose a byte, as after a CPU switch,
and go on from the wrong place: the ZX81's keys are then dead after the
menu, about one visit in 150. With the picture on HDMI, set User
Interface Settings, Interface Type to `Overlay on HDMI`: the menu is
drawn over the picture and the C64 runs on, so swapping disks in the
menu is safe.

With a JiffyDOS 1571 ROM in the Ultimate's flash, loading is faster.
Add a line under `[Drive A Settings]`, with your file's name:

    ROM for 1571 mode=JiffyDOS_1571.bin

The Ultimate's REST API can apply the same settings.

## Seen working

An Ultimate-II+ with firmware 3.15a, in a flat PAL C128: zx128's test
runs on the real machine, unattended: mounting, resetting, typing,
polling and reading the screen. `type --c64` is untried on a
real C64. `test_ultimate.py` tests every command against a stub of
the API (`python3 -m unittest test_ultimate.py`, 24 tests).

A C64 Ultimate with firmware 1.2.1 and the CP/M cartridge replica: zx64
with `zx64.cfg`, as in [testing.md](../../docs/testing.md).

## About

ultimate.py runs the C128 builds' tests of [zx64](../../README.md), a
ZX81 on the C64's CP/M cartridge and on the C128's own Z80, on the real
machine. API documentation:
[1541u-documentation](https://1541u-documentation.readthedocs.io/en/latest/api/api_calls.html).
MIT licence, see [LICENSE](../../LICENSE).
