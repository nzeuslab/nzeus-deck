# Copy-and-go installer for NZEUS Deck: design

*2026-11-18, NZEUS LAB. Status: approved 2026-11-18.*

## Why

The original [HiChip port](../WRITEUP.md) required a 16 GB card snapshot,
a WSL build and direct writes to a hidden area. Several settings depended on
the test card's size, CID and partition layout. The installer should let
owners of the same board install NZEUS Deck in a few minutes and restore the
stock system just as easily.

## Who it's for

Owners of the **green R36S V2.7 clone, HiChip E3100, board HC16E3100V20**
with its stock SD card. Not Rockchip R36S units: they already have ArkOS and
similar systems.

## Goals
- Install = download a zip, run one installer on Windows (or follow 3 copy
  steps on Mac/Linux), put the card back, power on, and the NZEUS Deck home
  screen appears.
- Uninstall = run one uninstaller (or copy 2 files back) and the console boots
  its stock system again.
- Support different stock card sizes and layouts, including the 64 GB test card.
- Every change is a file change on the card's normal FAT32 partition, plus the
  factory's sector-0 scramble, which the installer undoes and redoes itself.

## Non-goals
- Running the stock game menu alongside NZEUS. Uninstalling restores the stock menu.
- A one-click installer for Mac/Linux in v1 (manual steps only).
- Rockchip R36S, other HiChip consoles.
- Using the upper 128 MiB of RAM.
- Changing the lab kernel or its hidden Linux partition.

## Anti-goals (a failure even if it works)
- Anything that writes the NOR flash or can brick a console.
- Any change that can't be undone from a PC by copying files.
- Shipping the console maker's files (stock kernel, AVP firmware, device
  trees, games) or the maker's driver `driver_r36sx*.so`.
- Shipping personal data, including SSH keys, Wi-Fi credentials, card IDs,
  settings or WhatsApp keys. The image must pass `privacy-scan-image.sh`.
- Publishing the kernel wrapper key (see Decisions).

## Constraints (facts from the R36S work)
- The factory bootloader (in NOR, never touched) loads `cubegm/advapi32.dll`
  from the FAT32 partition: a ChaCha20-wrapped legacy uImage + CRC32, no
  signature. Key = derived from the factory bootloader
  (`ports/r36s-hichip/boot-analysis/image_codec.py`). The same modern card booted on
  both test consoles. Other units remain unverified.
- It also reads `cubegm/Bubbles.scr` (SD device tree, only selected properties)
  and `cubegm/ApplicationFrame.dll` (AVP co-processor firmware). Rule: never
  replace `Bubbles.scr`. `ApplicationFrame.dll` may be swapped for the NZEUS
  stand-in made by `ports/r36s-hichip/purelinux/prepare_avpstub.py`; that stand-in is
  what frees the RAM (about 117 MiB usable instead of about 39).
- Sector 0 of stock cards is XOR-scrambled with `EF BE AD DE`
  (`nz_region.py unscramble`), so Linux's normal partition parser sees nothing.
- Kernel has VFAT, FAT, NLS 437/ISO8859-1, loop, ext4, devtmpfs
  (`ports/r36s-hichip/artifacts/kernel.config`).
- FAT32 files are limited to 4 GiB − 1 byte.
- Boot today: RAM initramfs (`ports/r36s-hichip/sdroot/init` + `nz-sdboot`) checks a
  header and the card CID, then mounts `mmcblk0p3` read-only and switch_roots;
  on ANY failure it stays in the RAM rescue system with a USB root shell.
- A generic Debian root already exists: built with `NZ_NO_AUTHORIZED_KEYS=1`,
  222 packages, privacy-clean, 4 GiB ext4 (`rootfs/debian/FRESH_CARD_2026-10-14.md`).

## Approaches considered
1. **Copy-and-go (chosen):** Linux's root file system is one image file on the
   FAT32 partition; install = copy files. Easiest, fully undoable from any
   PC. Trade-off: Linux writes to the FAT32 partition, so pulling the power at
   a bad moment could damage FAT32 files.
2. **Windows installer writing the hidden area** (today's method,
   generalised): keeps FAT32 read-only, but needs admin rights, raw disk
   writes, card snapshots and per-card layout maths. Harder for users and the
   most work. Rejected.
3. **Full SD-card image for Etcher/Raspberry Pi Imager:** would have to
   contain the maker's boot files and device trees. Rejected (can't
   redistribute them, and it would wipe the card).

## Design

### What goes on the card (all on the FAT32 partition)
| Path | What |
|---|---|
| `cubegm/advapi32.dll` | NZEUS kernel, wrapped for the factory bootloader. The original is saved first. |
| `cubegm/ApplicationFrame.dll` | NZEUS AVP stand-in (frees RAM). The original is saved first. |
| `nzeus/nzroot.img` | Debian 12 root, ext4, sized to fit FAT32 (≤ 4 GiB − 1; target 3.5 GiB). Replaced by updates. |
| `nzeus/nzdata.img` | An ext4 image mounted at `/data` for Deck settings, Wi-Fi, the clock and logs. The installer creates it once. Updates preserve it. |
| `nzeus/backup/` | the user's original `advapi32.dll` and `ApplicationFrame.dll` + `SHA256SUMS` |
| `nzeus/VERSION`, `nzeus/install-log.txt` | release version, what the installer did |

### New boot path in the initramfs ("fatroot")
1. Read sector 0 of `/dev/mmcblk0`. If it isn't a valid MBR, unscramble it
   (XOR `EF BE AD DE`) and check again.
2. Find the FAT32 partition. Make a loop device over it (offset + size limit
   on `/dev/mmcblk0`), mount vfat read-write, `noatime`.
3. Check that `/nzeus/nzroot.img` exists and is a sensible size. Loop-mount
   it as ext4 (journal replay is fine), then switch_root. The FAT32 mount
   moves into the new system at `/sdcard`, so users can reach their files.
4. Any failure: the existing behaviour (RAM rescue system + USB root shell),
   plus a plain message on screen saying what failed.
- The public kernel boots fatroot only and omits `blkdevparts=`. The lab
  kernel still uses the hidden area. Both builds share initramfs scripts where possible.

### Installer (Windows): `install.bat` → `install.ps1` (built into Windows, no downloads)
1. Ask Windows for admin rights once. Find removable disks whose sector 0
   unscrambles to one FAT32 partition; if several, ask which one. Open the card
   (unscramble sector 0) and check it holds `cubegm/advapi32.dll` and
   `cubegm/Bubbles.scr`.
2. Require FAT32 and enough free space for `nzroot.img` plus 100 MB. For an
   existing NZEUS installation, offer update or uninstall.
3. Save the two original `cubegm` files to `nzeus/backup/` with SHA-256s, and
   read them back to check.
4. Copy the NZEUS files and verify every one by SHA-256 read-back.
5. Scramble sector 0 again and verify it by reading it back. Prompt the user
   to eject the card, insert it into the console and power on. If the screen
   stays black for two minutes, the recovery step is `uninstall.bat`.
- `uninstall.bat` → `uninstall.ps1`: put both originals back (verified), delete
  `nzroot.img`, and ask whether to delete `nzdata.img` (default: keep, it holds
  their files).
- Update = install over an NZEUS card: replace kernel, AVP stand-in and
  `nzroot.img`; keep `nzdata.img` and `nzeus/backup/`.
- Mac/Linux v1: `INSTALL.md` with the same steps by hand.

### Building the release with `make-release.sh` in WSL
Builds the public kernel and initramfs, wraps the kernel with the key read
from **the builder's own NOR backup**, builds the generic Debian root
(`NZ_NO_AUTHORIZED_KEYS=1`) at release size, makes the AVP stand-in, runs the
privacy scan, and writes `NZEUS-Deck-<version>.zip` and `SHA256SUMS`.
The ZIP belongs in GitHub Releases and stays outside the Git repository.

## Decisions
- The public build stores the images on FAT32 and allows Linux to write there.
- Windows uses the built-in PowerShell installer. Mac and Linux use manual steps.
- **The key isn't published, and the installer doesn't check it.** If a
  console's key were different, the bootloader's CRC check fails, the console
  doesn't boot, and uninstall restores the stock files. The installer leaves
  NOR unchanged.
- The first release keeps the Deck apps. Claude and WhatsApp stay off until
  the owner configures a connection to a host device.

## Tests
**PC (automated):**
- fatroot init: a test harness in the style of `sdroot/test-sdroot-init.py`
  with fake card images (scrambled and plain MBR, FAT32 from `mkfs.vfat`, a
  real small ext4 image). Cases: success; no FAT32; image missing; image
  corrupt/truncated; data image missing (made fresh) ; card read error/timeout.
  The existing tests for the lab build must also pass unchanged.
- installer/uninstaller: run against a fake drive folder. Cases: fresh install;
  second run = update; uninstall restores byte-identical originals; not an
  R36S card; not enough space; a copy interrupted half-way and run again.
- release: zip contents list, SHA256SUMS, privacy scan, no maker files, no
  NOR dump, no key.
- existing suites still pass (Deck 709, region 70, WhatsApp 14).

**Supervised hardware tests**
- Monitor every boot in person. Identify the spare SD card by CID before
  writing a stock backup to it. Check that it boots the stock system on BLACK.
- Use only the files in the release ZIP to run `install.bat`. Boot on
  BLACK: home screen, sound, Wi-Fi with the dongle, power-off, restart, files
  in `/sdcard`. Pull the power once mid-use, boot again.
- `uninstall.bat`, and stock boots again. Then repeat the install on GREEN.

## Implementation details to decide
How the public kernel's command line is set, the exact
image size, loop device numbering, the on-screen message mechanism,
PowerShell details, and folder layout of the release scripts.

## Stock cards in Windows
Stock cards keep sector 0 XOR-scrambled, so Windows shows an empty, unformatted
disk (`rootfs/PLAN.md` §1; NZEUS 0.9's `r36s_card.ps1` "Open"/"Close").
The installer and uninstaller each run **open → copy →
close in one go**, after a single Windows admin prompt. The card always goes
back in the console scrambled, exactly as the factory expects, so it doesn't
matter whether the bootloader would accept an unscrambled card (untested).
The open/close code reuses `r36s_card.ps1`'s checks: exactly one FAT32
partition, its size matches the FAT boot sector, the card is removable, and
sector 0 is read back after every write. If anything fails half-way, the
installer closes the card again before stopping. Mac/Linux: a small Python
`r36s_card.py open|close` run with sudo, then the same manual copy steps.
This changes the goal "any PC can undo it" to "any PC can undo it with the
uninstaller (or the open/close script)".
