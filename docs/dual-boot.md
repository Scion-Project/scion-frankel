<!-- SPDX-License-Identifier: MIT-0 -->
# Android and iOS on one Pixel 10: the design

Status: **designed, partly built, nothing run on a phone.** Each claim below says whether it is tested, and how.

## What is wanted

- stock Google Android, taking Google's OTA updates as they come;
- iOS beside it, chosen at boot;
- the storage split between the two changeable later without wiping either.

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
- **Size**: `boot` is 64 MiB on this phone, and the loader's payload window is 64 MB. XNU (about 21 MB), the loader, a
  ramdisk and the stock kernel (about 20 MB packed) have to fit together. Not measured with a real stock kernel.
- **After an OTA**: Android writes its new boot image to the other slot and switches to it, which removes the chooser.
  The chooser then has to be put on the new slot again, with the new stock kernel inside it. By hand at first
  (`fastboot flash boot`); an on-phone helper is not designed.

## Where iOS's data lives

Two routes. Neither is built.

**A fixed partition.** Shrink `userdata`, add a partition after it. Facts (from Google's factory image for frankel,
cp3a.261005.005, whose boot loader image carries the partition table; read on a PC, no phone touched): LUN0 holds
everything up to `userdata`, 18.54 GiB of fixed partitions, and `userdata` takes all the rest, so there is no free
space to use. The table is part of the boot loader image, so a factory-image flash likely puts the stock table back
(unverified, and so is whether an OTA or ABL repairs it). `userdata` is f2fs across more than one device under
metadata encryption and cannot be shrunk in place: this route costs one more Android wipe and can never be resized
without another.

**Files inside Android's data, mapped by extent** (the route wanted, because it resizes). Android's own Dynamic System
Updates machinery (gsid, libfiemap) allocates pinned f2fs files in `/data`, records their physical extents under
`/metadata/gsi`, and maps another system onto them. AOSP's `fs_mgr/libfiemap/fiemap_writer.cpp` walks down through the
`default-key` target to the raw device and pins the files with `F2FS_IOC_SET_PIN_FILE`, so such a file's blocks lie
below Android's encryption, where another kernel can read and write them. iOS's volume would be a set of such files:
growing it is Android allocating another, shrinking it is iOS giving one back. The loader needs a read-only reader of
the extent list and XNU a disk made of extents.

Unverified, to be tested in this order before anything is built on it, all on an unlocked phone with Android only:

1. a stock user build lets `gsid` allocate an image of our choosing over adb;
2. pinned files behave on this phone's multi-device, zoned `userdata`;
3. Android never discards, moves or reclaims those blocks behind the other system's back (gsid's cleanup at start,
   the "discard" notification, a factory reset);
4. an OTA still installs with such an image present.

If any of 1 to 3 fails, the fixed partition is the fallback.

## Updating iOS from a distance

Status: **on a cable the pieces exist, not run on a phone; without a cable it is a design, nothing built.**

**On a cable.** With the phone in Android, USB debugging allowed, on a computer that can itself be reached, `run.sh` does
a whole round: restart into fastboot, send the new image to RAM, wait for Android, fetch the log. Nothing is installed.
Its limit: no watchdog is armed in these images, so a hang needs a hand on the Power button.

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

## Sizes on a 128 GB phone (estimate)

A 256 GB frankel's `userdata` is 220.45 GiB (reported by an owner in a public issue), so the phone totals about
239 GiB with the 18.54 GiB of fixed partitions; a 128 GB phone should have about 101 GiB of `userdata`. Read
`fastboot getvar partition-size:userdata` on the phone before sizing anything.
