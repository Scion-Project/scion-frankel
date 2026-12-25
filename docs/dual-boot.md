<!-- SPDX-License-Identifier: MIT-0 -->
# Android and iOS on one Pixel 10: the design

Status: **designed, partly built, nothing run on this phone.** The division of the storage is proven on disk images only. Each claim below
says whether it is tested, and how. What the owner does, step by step: [dual-boot-order.md](dual-boot-order.md).

## What is wanted

- stock Google Android, taking Google's OTA updates as they come;
- iOS beside it, chosen at boot;
- Google's preloaded AI packages kept (the owner's decision of 2026-12-23), although it means that **another split later wipes Android again**.

## What that costs

The boot loader has to be **unlocked**, and stays unlocked. A locked Pixel starts only images signed by Google or by a
key the owner enrolled, refuses `fastboot set_active`, and an OTA rewrites the whole boot chain of the other slot: a
second system cannot live beside a locked stock Android that still takes OTAs. Unlocking wipes the phone once, and
relocking would wipe it again. With the boot loader unlocked, Android shows the orange warning at boot and apps that ask
for a device-integrity verdict may refuse; nothing here changes or hides that verdict.

## How it boots

    ABL (Google's boot loader)
      -> boot_<slot>: Scion's image = shim + payload { loader.efi, kernel, ramdisk, android-kernel }
           -> the chooser (scion-soc-lga, shim/chooser/): Android | iOS, volume keys, 5 s, Android if untouched
                Android: the stock kernel from the payload, entered at EL2 with ABL's device tree and ramdisk untouched
                iOS:     xnuloader, XNU

- **The chooser**: built and merged (scion-soc-lga PR 5). Tested on the host and in QEMU with a stand-in kernel at EL2
  and EL1. Not tested: a real Android kernel, any phone. Its README lists what is unverified.
- **The image**: `mkimage.sh` here does not yet put the stock kernel in the payload. To do: take `kernel` out of the
  phone's own stock `boot.img`, wrap it (`mksegment.py`), add it as `android-kernel`, and give the image the stock
  boot image's vbmeta footer. Anders Madsen's Pixel 10 Pro port found Android's KeyMint refusing to start (vold
  error -33) when the boot image carried a test-key footer, and starting once the stock footer was put back
  (TheAndersMadsen/ios-on-pixel-10, docs/DUALBOOT.md). Unverified here.
- **Size**: it fits. `boot` is 64 MiB, and the loader's window for the payload 63 MiB. Measured on the images of 2026-12-23: the shim 0.60 MiB,
  the loader 0.16, XNU 21.13, the small root in RAM 16.00, together 37.89 MiB; the stock kernel of CP4A.261205.008.B3 as it is packed in
  Google's `boot.img` 19.49. With both 57.4 MiB, so 6.6 MiB are free; without the root in RAM, once iOS starts from its own partition, 22.6.
- **After an OTA**: Android writes its new boot image to the other slot and switches to it, which removes the chooser.
  The chooser then has to be put on the new slot again, with the new stock kernel inside it. By hand at first
  (`fastboot flash boot`); an on-phone helper is not designed. iOS's partitions are not touched by it. The stock kernel and the footer
  in the chooser's image have to be the new build's: Android's keys are bound to the patch level the footer states, so an old footer
  under a new Android may keep `/data` from opening (follows from how KeyMint is specified; not tried).
- **Rollback protection**: on an unlocked phone a boot image that does not verify is not fatal (AOSP, `external/avb/README.md`), and the chooser
  carries the footer of the build that is installed, so nothing here asks for an older version. Google's boot loader itself cannot always
  be put back to an older one: never flash an older factory build's.

## Where iOS's data lives

In **partitions of its own** (the owner's decision). The other route considered, files inside Android's data mapped by extent, is dropped: it
hangs on Android never moving those blocks, and iOS's files would live and die with Android's.

### What is on the phone now

| fact | how it is known |
|---|---|
| Unit 0 holds Android. Its last two partitions are `userdata_exp.ai` (8 GiB) and `userdata` (the rest); no space is free | the partition table inside the factory image's boot loader package, CP4A.261205.008.B3, read on a PC |
| On a 128 GB phone `userdata` is 101.3 GiB | a frankel owner's log (GrapheneOS issue 7235) gives a volume of 28,646,165 blocks; a disk image of ours with that table gives the same number to the block |
| `/data` is **one f2fs volume over both partitions**, the second as a file `/data/userdata_exp.ai` | the same log names both; the factory image's fstab asks for it (`device=exp_alias:`) |
| 2 MB segments, one to a section; not a zoned disk | the same log. A 1 TB Pixel 10 Pro Fold does have a zoned unit (omamobile issue 1044): look for `/dev/block/by-name/zoned_device` first |
| All of it is encrypted below the filesystem (`default-key`, a key wrapped by the phone's hardware), also f2fs's own tables | fstab: `metadata_encryption=:wrappedkey_v0` |
| Nothing at the start makes the filesystem larger. `fsck.f2fs -a` runs before each mount | AOSP `fs_mgr.cpp`, android16-qpr2 |
| An OTA carries no partition table and neither of the two partitions | the list of partitions in the full OTA of the same build |
| The factory image's boot loader package carries the table | read on a PC. Whether flashing it on an unlocked phone writes the table again is **not known**; a log of a Pixel 6a shows that step |

A Pixel 10 Pro of the same family has run with this table changed: `userdata` made shorter with a wipe, `ios_system` and `ios_data`
after it; Android started, and iOS from its partition (Anders Madsen, TheAndersMadsen/ios-on-pixel-10, docs/DUALBOOT.md and
research/ios26-phaseb-r1/A7.md). His Android gets no updates.

### The layout

    Google's:  ... userdata_exp.ai (8 GiB) | userdata ...............................
    ours:      ... userdata_exp.ai (8 GiB) | userdata ........ | ios (32 GiB)

`userdata_exp.ai` stays as it is: place, size, numbers, contents. `userdata` begins where it began and ends earlier. Android makes `/data` again over
both, as Google ships it.

`split.py split --drop-ai` is the other way, the one this page had before: the AI partition goes, `/data` is `userdata` alone, 8 GiB larger, and its size can
change later without a wipe.

**One partition for iOS, called `ios`.** The kernel mounts one HFS Plus volume that holds the root and all of iOS's data (`mkimage.sh -R own:ios`), and its write guard only
opens a partition whose name begins with `ios`, `scion` or `darwin`. The root as it is built today is a volume of 32 GB with 21 GB of files, so 8 GiB beside it
would hold nothing. (Earlier versions of this page had two partitions, `ios_system` and `ios_data`: no script or image uses those names.)

### The first split needs no shrink

The phone is empty, so Android's `/data` is not made smaller but made again, by Android itself, in the smaller partition:

| question | answer, read in the factory image and in AOSP (android16-qpr2 and android17-qpr2) |
|---|---|
| Who may make `/data`? | Android's own start: `/data` and `/metadata` are marked `formattable` in the fstab |
| When? | when the mount fails and the partition's first 4 KB are empty (`fs_mgr.cpp`, `partition_wiped`) |
| What empties them? | `erase userdata` in **fastbootd**, public source: all of it discarded, zeros in the first block. It is what `flash-all` itself does at its end (`fastboot-info.txt` in the factory image: `erase userdata`, `erase metadata`), so nothing new is asked of the phone. The recovery system's "Wipe data" ends in the same place |
| How large? | the partition: vold maps it at its real size and calls `make_f2fs` without a length |
| The keys? | new. `/metadata` was erased too, so vold finds no key and makes one; the old ones are deleted in the phone's key store first (`ro.crypto.metadata_init_delete_all_keys.enabled`) |

The table itself is written from the running Android, as root, with a start image (`init_boot`) that carries KernelSU for that hour; Google's own goes back
right after. Not used for it: `fastboot flash partition:0`, which belongs to the closed boot loader, and nobody outside knows what else it does.

### What the wipe does to Google's AI packages: nothing

The partition holds an f2fs volume of its own, not encrypted: 541 files, 6.3 GiB. Android mounts it by the partition's name. In `/data` it is only a
file that keeps its room taken.

| step | what it does to `userdata_exp.ai` | how it is known |
|---|---|---|
| the change of the table | nothing: its entry stays, no block of it is written | **proven on images**: a record of every block written |
| `erase userdata`, `erase metadata` in fastbootd | nothing: it empties the partition that is named. This program is not even allowed to open the AI partition | the source; the rules (SELinux) in this build's recovery system |
| Android makes `/data` | nothing: Google's `make_f2fs` leaves it out when it empties the devices ("Skip Discarding as aliased") and only notes that its room is taken | **proven on images** with this build's own `make_f2fs` and Google's own image in the partition: not one block of it written or discarded |
| a full `/data`, deleting, trimming, cleaning up | nothing | **proven on a small image**, with this build's kernel |
| "Erase all data", or "Wipe data" in the recovery system | nothing: `userdata` and `metadata` only | the source |
| `flash-all` | nothing: the list of what it flashes and erases does not name the partition | `fastboot-info.txt` in the factory image |
| Android at each start | mounts the volume for writing, then for reading only: its own bookkeeping may change, not by us | `storage.intelligence.rc` in the factory image |

**What does lose them** is Android itself. If the volume does not mount at a start, or when Android decides it needs the packages no longer, it deletes that file:
the 8 GiB go to `/data` and the contents are gone until somebody puts them back. After a wipe the feature is `on` again, so the partition has to
be whole **before** the first start.

**If the AI packages are gone** (`split.py` says `EMPTY`, or `persist.vendor.intelligence` is not `on`): Google's image can go back only together with a wipe, after the two
erases and before the start, because otherwise `/data` is using that room. In step 6, in place of the last `fastboot reboot`:

    fastboot reboot bootloader
    fastboot flash userdata_exp.ai userdata_exp.ai.img        # from the zip inside the factory image of the build that is installed, 6.4 GB
    fastboot reboot

Not tried on a phone. It has to be the boot loader's fastboot: fastbootd may not open the partition. Whether the boot loader takes it, nobody here knows. If it
refuses, nothing is lost but the packages: start Android, which then goes on without them.

### Proven on disk images

In a virtual machine, with this build's own kernel (6.12.81), Google's own `make_f2fs`, `fsck.f2fs` and `resize.f2fs`, and the same kind of
encryption under it (a software key): scion-kernel `tools/lga-split`.

**The first split, with the AI partition kept**, on an image as large as the phone's unit 0, on QEMU's UFS device with a second unit beside it, Google's own
`userdata_exp.ai.img` in its partition. `split.py` is the program the owner types; the cable and KernelSU are stood in for, the writing on the phone's side is done by Android's own shell and toybox:

| what | result |
|---|---|
| save, rehearsal and split while Google's `/data` (two partitions) is mounted, then `restore` | the table is the saved one to the byte; every file of that `/data` right |
| a second split; a save or split on another unit | refused, nothing written |
| the table read again by the kernel; `userdata` erased as fastbootd does; a new key; `make_f2fs` with vold's options | `/data` is as large as the two partitions, to the block; files right after a restart, Android's check has nothing to mend |
| marks at the beginning and end of iOS's partition | untouched by all of that |
| all the way back with Google's `/data` made again | mounts |
| `userdata_exp.ai` through all of the above | not one block of it written or discarded; its volume mounts, its 541 files are there (their contents compared in samples) |
| the order of the writes, from the record of the disk | each of the 11 blocks was on the medium before the next was written, the backup table first |
| **both systems on one disk** (tried with the AI partition dropped; `ios` lies in the same place): that split disk, Android started on it once, a root of iOS written into `ios`, then the Pixel 10 kernel of this port with `ufs_root=ios ufs_native_allow=ios` | iOS mounts `ios` by its name, writes to it and reaches its Lock Screen and Home Screen. All it wrote lies inside `ios`; the tables were not touched. Then Android's kernel again: `/data` mounts, 0 of 299 files wrong, Android's check has nothing to mend |
| the table as each of the 22 writes of split and restore left it (23 states), given to the kernel as at a start | the old or the new table each time; from each, `split` and `restore` end where they should (46 of 46) |

Not in a virtual machine, but against a phone made of files, on Linux and on macOS: the power cut before and after every write by way of the program itself,
another model, build, disk size or table, a locked or starting phone, a battery at 59 %, an unfinished update, two phones, no root, a pulled cable, a
damaged save, another phone's save, a full disk on the computer. Each is refused with nothing written, or goes on. 80 mistakes planted in the program are each caught.

**Later changes.** The first two rows are this phone's case: it cannot be done without a wipe. The others need a `/data` of `userdata` alone (`--drop-ai`). They are from an earlier
layout (an `ios_system` in front of `userdata`); the moves of `userdata`'s end are the same.

On an image as large as the phone's unit 0 (118.8 GiB), without cuts:

| what | result |
|---|---|
| `/data` of two partitions, as Google ships it, shrunk by the kernel | refused (24 and 8 GiB), or **the whole filesystem stops** (7 and 1 GiB, EIO). With the AI file deleted first: 24 and 8 GiB refused; 7 GiB goes through and leaves a volume `fsck.f2fs` finds errors in |
| the same on a small image split with the AI partition kept: 0.05, 0.2 and 0.9 GiB | our tool refuses before it asks the kernel. Asked all the same, the kernel stops the filesystem at the first two (EIO) and refuses the third; after a restart every file is right |
| `/data` of `userdata` alone, 24 GiB given up while mounted | 6.5 s; all 300 MB of checksummed files right, `fsck.f2fs` finds nothing |
| the same with an update pending (checkpoints off) | refused by the kernel, as wanted |
| 32 GiB given up | 3.9 s; Android keeps 69.3 GiB; files right, nothing found; and again after giving it back with `grow` |
| grown back with `resize.f2fs` | files right, nothing found; but it rewrites tables in place, so a cut in it was not trusted and `f2fs.py`'s `grow` is used instead |

On a small image (2 GiB `userdata`, files put at its very end), cut after every recorded write, and again with a random half of the writes since the
last flush lost. Each state was started as Android starts it (its own check, then the mount), every file compared, and then the space taken for iOS
or given back:

| what was cut | states tried | result |
|---|---|---|
| the shrink: files moved, the kernel's new size, the writes that settle it (each write; then 36 of the last writes again, both ways on) | 357 | every file right in each; all start, except at the one moment below, which the saved 8 KB mend |
| the table's change, and the first restart after it | 92 | all right |
| giving back: the table, then the volume | 52 | all right |

Found on the way, and dealt with:

- **The kernel's leftover record.** After a shrink the last checkpoint can name a segment that is gone; the next mount fails (`Wrong journal entry on
  segno`). Android's own check mended every one here. The tool writes a little more until no checkpoint names such a segment, reads both, and
  only then changes the table.
- **The kernel's unprotected moment**: the next section.
- Our own growing counted free space twice when Android had been started after a cut in the middle of it. Corrected; the table above is after that.

Not shown by images: the phone's hardware key in place of the software one, the real UFS's behaviour in a power cut (a 4 KB block whole or not at
all is assumed), Android itself starting on the result.

### The one moment of a shrink that needs a way back (only after `--drop-ai`)

The kernel writes the volume's two superblocks with the new size, and then a checkpoint. A power cut between the two leaves a volume that does
not mount (`Wrong user_block_count`), and Android's own check (`-a`) does not mend it. Every file is still there. Android would offer to erase
the data: **no**. The way back, tested on images: the first 8 KB of `userdata`, saved right before the shrink as they lie on the storage
(encrypted), are written back at the same place. This goes with the old table only; the new one is written later, when the checkpoint is whole. The same key and place give the same bytes, so nobody needs the key. The volume then has its old
size, and the shrink is done again. It is a matter of milliseconds, but a phone that is caught by it does not start.

How those 8 KB are written when Android does not start:

| route | what is known | verdict |
|---|---|---|
| `fastboot reboot fastboot`, then `fastboot flash userdata` with the 8 KB file | This is **fastbootd**, the program in the recovery system, whose source is public. `Flash()` opens the partition and writes the bytes it got, from the start; there is no erase and no resize (`fastboot/device/flashing.cpp`, `commands.cpp`; the same on android16-qpr2, android17-qpr2 and main). After it, only the memory-tagging note in `misc` is reset. The wiping of the security chip belongs to `erase`, not to `flash` | **the first choice**, not tried on a phone. Only when `fastboot getvar is-userspace` answers `yes` |
| the same command in the **boot loader's** fastboot | closed; whether it erases first is not known | **never** |
| `fastboot erase userdata`, `fastboot -w`, `fastboot format` | erase everything and the keys | **never**, here |
| an image of our own: Linux with a small program that writes only these 8 KB, checked before and after | It cannot be started from RAM alone: this boot loader takes the first programs from the flashed `init_boot` (seen by Anders Madsen). So it would be an `init_boot` of ours, flashed, and Google's flashed back after it. It has to load Google's UFS modules itself | possible, **not built**; built and rehearsed first if the first route fails its rehearsal |
| our own kernel (XNU) | does not write this storage yet | not now |

**The rehearsal costs nothing**: on the fresh phone, with an empty `/data` and before any shrink, the 8 KB are saved and the very same bytes are
flashed back through fastbootd. Nothing changes if all is as the source says; if Android does not start after it, only an empty `/data` is lost.
**No shrink before this has worked**, and the first shrink is done on that same empty `/data`.

### Later changes

**With the AI partition kept, every other size costs one wipe of Android**, in both directions, and iOS's volume is made again because its beginning moves. The kernel does not
make a volume of two partitions smaller, and the tool refuses before it is asked. The steps: save iOS's data; `split.py restore`; `split.py split --ios N`; the two erases. The AI
packages stay through it.

The rest of this section is for a phone split with `--drop-ai`. The steps are proven on images as told above; **no program for the phone exists for them yet**.

- **More for iOS**: Android is running, with root for that hour. The volume is shrunk by the kernel, checked, then the table is changed and the
  phone restarted. No wipe of Android. A shrink with an update pending is refused by the kernel; wait until it is finished.
- **More for Android**: the table first, then the volume, which has to be unmounted while its encryption is open. On the phone that is a moment
  early in Android's start. A way in exists in principle (Magisk's documented `overlay.d`: a script of ours before `/data` is mounted), but it is **not tried**.
  Until it is, giving space back to Android may cost one more wipe of Android, not of iOS.
- **iOS's side**: `ios` begins at the border, so its *beginning* moves, and no filesystem can grow or shrink at its beginning. The way
  proposed: the kernel sees iOS's room in pieces of 1 GiB counted **from the end**, so a piece added at the beginning is the last one to the filesystem.
  HFS Plus in XNU grows and shrinks at its end while mounted (`hfs_resize.c`, open source); APFS containers do on a Mac (`diskutil apfs resizeContainer`), iOS's
  APFS is closed and untried. **Not built**: until it is, changing the split means saving iOS's data and making its volume again.
- **A factory reset** in Android makes `/data` again inside `userdata` as it then is; iOS stays. The new volume can later grow only as far as
  its own tables reach, so after a reset the border should be moved back once with a wipe, or left.

### What puts Google's table back

- An OTA has no table in it. That the new boot loader leaves a changed table alone at its first start is not known.
- **`flash-all`, or flashing the boot loader package, may write Google's table, and `flash-all` wipes `userdata`: with Google's table that is
  iOS's space too.** Not used after the split; updates are installed as OTAs (also by hand: `adb sideload`).
- If Google's table does come back without a wipe, both systems' data is still there: Android asks for a key it does not have and offers
  a reset. Answer **no**; the saved table is written again and both start.

## Updating iOS from a distance

Status: **on a cable the pieces exist, not run on a phone; without a cable it is a design, nothing built.**

**On a cable.** With the phone in Android, USB debugging allowed, on a computer that can itself be reached, `run.sh` does
a whole round: restart into fastboot, send the new image to RAM, wait for Android, fetch the log. Nothing is installed.
A hang is ended by the chip's watchdog (`scion.wdt=` until the kernel's drivers run, then `lga_wdt=`), once image `2b-watchdog` has shown that it does.

**Without a cable.** Android cannot do it: writing `boot` or iOS's space needs root there, and this design keeps Android
stock. So iOS updates itself, and the part that changes often stays out of the `boot` partition:

- `boot` holds the chooser, the loader, the stock Android kernel and a small rescue kernel. It changes only by cable.
- iOS's kernel and its files live in iOS's own space, in two sets, A and B. An update writes the set not in use.
- The updater runs in iOS, fetches over Wi-Fi, and checks a signature against a key built into the image before it writes.
  The loader checks the kernel again before it starts it.
- A new set is started **once on trial**. iOS marks it good after it has been up with the network working; a set never
  marked good is not started again, and the loader goes back to the other one.
- The chooser starts Android if nobody touches it. After an update iOS leaves a one-time "iOS next" note, which the
  chooser clears before acting on it, so a failed trial followed by a restart ends in Android.
- A trial that hangs has to restart by itself: the SoC's watchdog has to be armed by the loader and fed by the kernel.

- iOS's user data is shared by both sets, so a new kernel may write what the old one cannot read. It has happened once:
  keychain items wrapped since xnu PR 196 do not open in a kernel from before it. A release that does this has to say
  so, and keep to the old format until its set is marked good, or going back loses what was saved during the trial.

It waits for: where iOS's data lives (above), the loader reading that space, writes to storage from XNU on this phone,
Wi-Fi on this phone, and the watchdog. Updates never write Android's partitions, the modem's, or the secure firmware's.

## Sizes on a 128 GB phone

Unit 0 is 31,147,008 blocks of 4 KB (118.8 GiB; measured on a Pixel 10 Pro by Anders Madsen). Google's fixed partitions with `userdata_exp.ai` take 17.5,
`userdata` 101.3. iOS 27.3's root as it is built for this phone today has 21 GB of files in a 32 GB volume, and that is the least `ios` can be.

| for iOS | Android's `/data` as it says itself (109.3 now) | of it left beside the AI packages (101.3 now) |
|---|---|---|
| **32 GiB: the proposal** | 77.3 GiB | 69.3 GiB |
| 40 GiB | 69.3 GiB | 61.3 GiB |
| 48 GiB | 61.3 GiB | 53.3 GiB |

A new, empty `/data` shows about 1 GiB less as free: f2fs keeps that for itself (68.1 measured on the image, with 32 for iOS).

**Choose with room to spare on both sides**: every later change wipes Android.
