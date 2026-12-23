<!-- SPDX-License-Identifier: MIT-0 -->
# Android and iOS on one Pixel 10: what the owner does

Status: **a proposal, tried on disk images only. No step here has been done on this phone.** Why it is so: [dual-boot.md](dual-boot.md).
Every step that writes is typed by the owner, or done with him present and his yes to that step. The times are estimates.

**Now or later?** Now: A and B in one go, right after the fresh installation, before Android is set up. A needs a wipe of Android in any case, and
if something fails in B on an empty Android, nothing is lost. Later changes of the split (B alone) do not wipe, but then there is something to lose.

## Before

- The phone charged above 60 %, a cable that has never failed, the computer on mains.
- The factory image and the full OTA **of the build that is on the phone**, checked against Google's checksums.
- Anything in Android that matters, saved. Part A erases it.
- Still to be made for the phone: a small program that does the shrink with its check, and writes the table. The tools of today
  refuse to touch anything but disk images. It comes after the owner's yes to this page.
- Never typed in this whole procedure after the split: `flash-all`, `fastboot erase userdata`, and `fastboot flash userdata` in the boot loader's own fastboot.

## A. The wipe, and iOS's first partition (about an hour; Android gone for about 20 minutes)

1. Install the factory image (`flash-all`). Start Android once, skip every account, allow USB debugging. **From here on `flash-all` is not used again.**
2. Root for this hour: KernelSU's `init_boot` for the same build is flashed (`fastboot flash init_boot`). It is a changed copy of
   Google's; the original is kept beside it. It cannot be started from RAM alone: the boot loader takes that part from the flash.
3. Read only, to the computer, and read back: the table (first 6 and last 5 blocks of unit 0), and `persist`, `efs`, `efs_backup`,
   `modem_userdata`, `misc`, `frp`, `metadata`, `trusty_persist`, `bl_data`, `devinfo`. They hold the phone's identity: they stay on his computer.
4. `split.py plan ... --claim` on the saved table. It must say exactly: one entry changed, `userdata_exp.ai` to `ios_system`. Any refusal ends the day.
5. The table is written (11 blocks), read back, and the phone goes straight to fastboot: `fastboot -w`. Android makes `/data` again at its first start.
6. Check: Android starts; `/data` is one device; the table reads as planned; phone calls, Wi-Fi and fingerprint work.
7. **The rehearsal of the way back.** The first 8 KB of `userdata` are saved to the computer as they lie there (encrypted: they must not contain
   f2fs's mark). `fastboot reboot fastboot`; `fastboot getvar is-userspace` must say `yes`, else stop; `fastboot flash userdata` with that same file;
   restart. Android has to start as before. **If it does not: `fastboot -w`, no shrink, and we talk.**

## B. Room for iOS (about 30 minutes; Android gone for one restart)

1. No update pending (Settings, System, Software update), root as in A2, charged above 60 % and on the cable. Later on also a fresh backup of what matters.
2. `split.py plan ... --ios 32 --used <what Android holds>`: only `userdata` shorter and `ios_data` new.
3. The first 8 KB of `userdata` saved again, to the computer, right before the next step.
4. On the running Android: the volume is shrunk, **checked for the kernel's leftover record**, and only then the table written; restart.
5. Check as in A6, and later on a few of the owner's own files.
6. Root removed: Google's own `init_boot` flashed back (`fastboot flash init_boot`). Android is stock again but for the table.

iOS's images go to `ios_system` and `ios_data` after that; the chooser goes into `boot` last, when iOS has started from RAM.

## What can go wrong

| what | what happens | the way back |
|---|---|---|
| The cut of power while the table is written | on images: the old or the new table, always whole | the same command again, or the old table from the backup |
| The cut of power while the volume is shrunk | on images: it starts, at the old or the new size, every file there | the shrink again |
| The same, in the few milliseconds between the volume's two records of its size | on images: **Android does not start** and does not mend it; every file is still there | the 8 KB of B3 written back as in A7; tested on images, on the phone only after A7 |
| Android says its data is damaged and offers to erase it | usually the table and the volume do not agree, or Google's table came back | **do not accept**. The saved table is written back |
| Android does not start at all | fastboot still works: none of this writes a boot loader | Google's `boot` and `init_boot` flashed; then the saved table |
| The table is broken on both ends | no Android, no root; perhaps no partition known to fastboot | the factory image's boot loader package has a table; whether flashing it writes it is not known. **The one risk without a tried way back** |
| An OTA | iOS stays, the chooser is gone, Android starts directly | the chooser made again with the new build's kernel, `fastboot flash boot` |

## All the way back to stock

1. iOS's data saved. Root as in A2.
2. The saved Google table is written back (`split.py back` shows how on an image).
3. `fastboot -w`, or `flash-all` of the build installed or a newer one. Both systems' data is gone; the phone is as from the shop, still unlocked.

The boot loader stays unlocked throughout, and Android shows it. Locking it again is not part of this.
