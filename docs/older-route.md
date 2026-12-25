<!-- SPDX-License-Identifier: MIT-0 -->
# Pixel 10: the older route (iOS 16.5's kernel, November). NOT for a phone whose Android is to stay

> **Do not follow this page on the owner's phone.** It was written before the decision of 21 December ([FIRST-TEST.md](../FIRST-TEST.md)): it unlocks
> and goes straight on to test images, without Google's stable build in between, and one of its steps writes a system image over Android's
> `userdata`. Its images were never rebuilt. It is kept for what only it has: what each line on the screen and in the log means, and the
> cold start of the storage ("The cold image"), which [SECOND-TEST.md](../SECOND-TEST.md) refers to.

## Files (on the build machine, `~/s9/p10/`; `SHA256SUMS`)

**State on 9 December:** these were built on 6 November from branches that have since been merged (scion-kernel
`p10/dc9x00-findings`), before the panel's brightness driver (8 December). On the build machine only the two probes and an
older `xnu-frankel.img` (`old/`) are still there. Rebuild all of them from main (`mkimages.sh` beside them) before this route
is used; none has been rebuilt for the decision above.

| File | What it is | Takes |
|---|---|---|
| `p10-probe-nokick.img` | the shim alone: reads the display controller, paints four bands over about 8 s, **starts no frame**, holds 10 s, restarts | ~20 s |
| `p10-probe.img` | the same, **with one frame started** (`scion.kick=1`) between the third and fourth band | ~20 s |
| `xnu-frankel.img` | the route without storage: shim, loader, XNU 8796 (iOS 16.5's kernel), a small RAM root (init, no SpringBoard); the shim starts a frame at each stage and console line and the kernel's frame kicker (`lga_kick=30`) at 30 a second; returns after 120 s | ~2 min |
| `xnu-frankel-ufs-look.img` | the same kernel with its UFS driver **only looking** (step 1): reads Google's host registers (state ABL left it in), writes none, sends nothing; needs nothing on the phone | ~2 min |
| `xnu-frankel-ufs.img` | the route to SpringBoard: the UFS driver takes the host as ABL left it, **read only**, reads the partition table and mounts `userdata` as the root; **needs the system image in `userdata`** (below) | 10 min |
| `xnu-frankel-ufs-h8.img` | the same with `ufs_native_h8exit=1`: the link taken out of Hibern8 first (for a phone whose ABL leaves it there); only if the log of the one above says the device did not answer NOP OUT | |
| `xnu-frankel-ufs-cold.img` | the same with `ufs_native_cold=1`: **the host brought up from nothing**: power domains through the CPM, device reset, reference clock, M-PHY firmware, link startup. Only if the look says the host is down, or `-h8` got no NOP IN. Below: "The cold image" | 10 min |

Run them in this order, stopping when one does not get through. All are boot images (header v4, 64 MiB, AVB footer made with a test key), for
`fastboot boot` only. **Never `fastboot flash` one.** The UFS images are built by `mkimage.sh -U` after an audit (`audit-image.py --ufs-ro`)
that refuses any command line or configuration that could write to the storage; the driver refuses every write for this SoC as well, and
there is no boot argument that turns that off.

## Commands (a computer with Android platform-tools; the phone on USB)

```
adb shell getprop ro.bootloader ; adb shell getprop ro.product.device     # write both down; "frankel"
adb reboot bootloader
fastboot getvar product ; fastboot getvar max-download-size ; fastboot getvar unlocked
fastboot flashing unlock                    # THE WIPE. Confirm on the phone (volume keys, power). It restarts into setup.
# the phone starts Android's setup: power it off, then hold Power + Volume-down to reach fastboot again
fastboot boot p10-probe-nokick.img          # 1. watch the bottom half of the screen and photograph it, 8 to 15 s in
fastboot boot p10-probe.img                 # 2. the same
fastboot boot xnu-frankel.img               # 3. photograph at about 10 s, 30 s, 60 s, 110 s
fastboot boot xnu-frankel-ufs-look.img      # 4. the same; the log (below) says what the UFS host looks like
# only if 4's log shows the host up (HCE 1, no "not used"): write the system image (next section), then
fastboot boot xnu-frankel-ufs.img           # 5. a long run: a minute for the mount, SpringBoard minutes after, if it gets that far
fastboot boot xnu-frankel-ufs-h8.img        # 6. only if 5 says the device did not answer NOP OUT
fastboot boot xnu-frankel-ufs-cold.img      # 7. only if 4 says the host is down, or 6 got no NOP IN; "The cold image" first
```
The order is always **look, then h8, then cold**, because each does more to the phone than the one before.

If `fastboot boot` says the image is too large, send `max-download-size`. If the phone **stays in fastboot** after the transfer, ABL refused the image
(see Recovery); send that and the two getvar lines.

## What you see

**`xnu-frankel.img`**: small bars at the top left, one per stage: **blue** the shim runs (MMU on, framebuffer found), **green** the payload is
in RAM, **yellow** the loader is about to start. Under them, text: the shim's lines, the loader's banner (`platform frankel, GICv3`, `CurrentEL=1`),
the kernel's start, then the kernel's own lines **if the kernel's display driver starts frames** (the log's `lga_dpu:` lines say who the
controller is and which layer was taken over; the `disp:` line every five seconds says how many frames were started, whether the frame counter
and the panel's pulse were seen, and at what rate). A stop shows where it stopped.
Honest odds of the whole picture the first time: **low, under one in ten**; the far end is mostly unknown (ABL's state, the SMMU, the kicker).
ARMv9.2 features were checked as far as QEMU can show (`-cpu max`: pointer authentication, BTI, MTE, SVE, SME on; XNU 8796 ran to SpringBoard
with no fix needed), which says nothing about Google's cores. **SpringBoard cannot come out of `xnu-frankel.img`**: the system image is 2.5 GB.

**The panel's brightness** (only once `xnu-frankel.img` shows the kernel's own lines; not in the files above). The panel's driver starts
by itself on the phone. For a first look that sends nothing but reads, make an image with `lga_panel=1` among its boot-arguments
(`mkimage.sh` takes them after its options): the log's `lga_panel:` lines give the DSI host's
identity, the panel's power mode, its identity bytes (0xDA, 0xDB, 0xDC: which panel and revision) and the brightness the boot loader set.
If the power mode has bits 4 and 2 set, a second image with `lga_panel_brightness=40`
should leave the screen visibly dimmer, and one with `=220` brighter, the log reading back the DBV it sent. A panel that
does not say which of the two it is stays inside the range both of Google's frankel panels take (DBV 184 to 3427) and at the boot loader's rate; one that
does is set to 120 Hz (`lga_panel_hz=0`: not). If the picture is wrong only once iOS draws, try `sweetfb_flip=0` (one buffer) first. Written and host-tested in scion-kernel
(`drivers/display/panel/lga/hakios.lga_panel.c`, docs/pixel10-bringup.md "The panel"), never run on a phone.

**`xnu-frankel-ufs-look.img`** and **`xnu-frankel-ufs.img`**: the same screen, and in the log the lines `ufs: own: lga:` (the host's top-level
registers, which M-PHY firmware ABL loaded, the multi circular queue bit), then either `not used: <why>` (the driver found the host down or
in a state it does not take: it stops there and nothing was sent) or NOP IN, the partition table (`ufs: own: userdata LUN 0 ...`) and, with
the system image in `userdata`, the lines of init mounting it. What QEMU cannot show: whether ABL leaves the host up at all (Google's kernel
assumes it does; PixOS found a Pixel 6a's shut down by ABL and Hibern8), whether DMA from RAM works (an S2MPU stopped PixOS's on the 6a),
whether the host really takes single-doorbell commands as written, and every timing.

## The cold image

`xnu-frankel-ufs-cold.img` is the first image here that **turns things on**. Read this first.

**What it does to the hardware.** Mails to the CPM (Google's power controller) for three power domains and the PHY's reset; an SMC to EL3 for two clock gates (on only); the reset pad low then high, a hardware reset of the UFS device; the `UFS_PWR_EN` pad high; firmware into the PHY's SRAM (gone at the next power off). It is the sequence Google's kernel runs when it resumes the host, from its source: nothing here has ever run on a phone.

**The rails: no voltage is set.** There is **no PMIC write in this image**, of any rail: not to the UFS's and not to any other. Google's kernel does not set these either: L1S, L24S, S11S and S13S are `google,monitor-only`, left at the PMIC's own values. What this image can do to a rail is what Google's does: drive `UFS_PWR_EN`, which switches VCC and VCCQ on at those values. It never drives it low, so it never cuts the flash's power. `audit-image.py` refuses an image whose code mentions a PMIC, OTP, fuses or the secure world.

**The risk.** Nothing non-volatile is written: no storage, no fuses, no OTP, no PMIC, no secure-world memory, and no signature is bypassed; a restart undoes all of it. What could go wrong: a mail the CPM dislikes, a read of a block that is not powered, or EL3 refusing the call can stop the phone: it then hangs or restarts (Recovery, below). That the CPM or the PMIC cannot be upset into something lasting is a reading of Google's source and not a test: **this is the one image here with a risk that is not zero and not fully known.** Use a phone you can lose.

**What the log says** (`ufs: cold:` lines; each failure ends with `GAVE UP:` and a dump, the host is disabled, the kernel goes on without storage):

| Last line | It means | Send |
|---|---|---|
| no `ufs: cold:` line, and the phone restarts or stops at `1` or `3` | a mailbox or a block's read took the core down | the log: this route needs another answer |
| `GAVE UP: the CPM did not take the mailbox's reset` or `no answer from the CPM` | the CPM does not serve this client now | the dump. No way round it from here |
| `EL3 refused the clock` | the secure firmware says no; **stop**: nothing here may change that | the a0, a1 line |
| `3 ... ABL's firmware is in` | the PHY was left running: **the softer path**, no firmware loaded | good news; the rest of the log |
| `the PHY's SRAM did not say...`, `the M-PHY did not come ready` | power or clock is not what the source says | the dump |
| `DME_LINKSTARTUP`: `no device`, three times | the PHY runs, the device does not answer: reset, VCC or calibration | the dump, whether `phy-cal-data` was found |
| `8 link up` | **the host is up from nothing** | the lines after it |
| then `NOP IN` | DMA works and the device answers | |
| then `not used: the device does not answer NOP OUT`, `IS` with a bus error | DMA does not reach RAM: `inf_smmu`, or an S2MPU as on the 6a | the host dump |
| then `ufs: own: userdata LUN 0` | the partition table was read through a host brought up here | |

The link stays in its slow gear (PWM-G1): the partition table and a mount, **not SpringBoard** in 600 s. The firmware comes from your factory image, for the phone's own build if you can, and is never committed: `python3 -I devices/frankel/ufs-phy-fw.py vendor_boot.img ufs-phy-fw.bin`; `~/s9/pixel10-fw/ufs-phy-fw.bin` here is `cp3a.261005.005`'s, the same bytes as Google's public source.

## Writing the system image to `userdata`: only if you choose to

`xnu-frankel-ufs.img` reads the system image (`userland/system.apfs`, 2.5 GB, made from **your own** IPSW: it never leaves your machine) from
the phone's `userdata` partition, from its first block, as raw bytes. Nothing in the test writes it; you do, once, before that image, from
the computer, and **it destroys what is in `userdata`**, which is already empty after the unlock's wipe. Nothing else is written. No script does
this: a script would do what one `fastboot` line does, with more to go wrong. The commands (not run on a Pixel 10 yet, so the exact wording of
fastboot's answers is not known):

```
fastboot getvar product                      # must say frankel; stop if it does not
fastboot getvar partition-size:userdata      # hex; system.apfs (ls -l) must be smaller
fastboot flash userdata system.apfs          # the one exception to "never fastboot flash"; names userdata only
fastboot reboot                              # Android finds no file system there and offers to reset: say yes, or stay in fastboot
```

To get Android's `userdata` back afterwards: "Wipe data/factory reset" in recovery (from fastboot: Recovery mode, then at the
"No command" screen hold Power and press Volume-up once), then restart; or Google's factory image for the phone's build
(Android Flash Tool), which wipes as well. Not `fastboot erase`: it is on the list of what this route never runs. Note the partition's name on the phone: it is `userdata`, with that spelling; the kernel's log lists the
partition table it read.

