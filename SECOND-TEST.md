<!-- SPDX-License-Identifier: MIT-0 -->
# Pixel 10, the second day: from the first look at the storage to iOS's Home screen

The first evening ([FIRST-TEST.md](FIRST-TEST.md)) asks whether the kernel starts. This page goes on from there. **Nothing on it has run on
a phone**; what the emulator showed is said at each step. Android's partitions are never written by any image here.

**Start only when the first evening has shown**: a picture on the panel or a log that lives through the restart (2), the power controller
answering (4), a hang ended by the chip's watchdog (2b), the log over the USB cable (5), and temperatures that settle on one core (9). Without 5 this day has no way to iOS's root;
without 9 it has nothing that protects the phone.

## Rules for every run

- One image at a time, `devices/frankel/run.sh IMAGE`, from RAM. Never flash one. Read the log before the next.
- **Stop at once** if the phone gets hot to the hand: hold Power until the screen goes black. Otherwise Power is the last resort: it costs the log in RAM. Stop for the day if a log has a temperature over 80
  degrees with two cores, `lga_thermal:` saying a sensor no longer answers, or a line that names a **write** to anything but memory.
- Two cores until step 8. `mkimage.sh` refuses more without `lga_thermal=2`.
- The images carry the builder's own iPhone identity, and the root is made of the owner's own IPSW: neither is ever sent to anybody.

## Before the phone is touched

On the Mac, in a checkout of scion-kernel with this repository at `devices/frankel`:

```
make frankel_ufs_defconfig && MACHINE_CONFIG=FRANKEL OS_PROFILE=ios-27 make kernel && make loader
tools/ios27/pixel/build-root.sh root-frankel.img      # its head says what it needs; makes root-frankel.img.inject too
brew install libusb && python3 tools/usb-disk.py root-frankel.img     # waits for the phone: leave it running
```

`CNTFRQ=` in the loader's first line of any earlier log must be **38400000**. Another number: build the root again with
`TIMEBASE_HZ=` that number before step 5, or every clock in iOS runs wrong and what follows says nothing.

M below is `devices/frankel/mkimage.sh -I -K -k hakios-kernel`; `RAMROOT` is the small root of the first evening's images (`-r root.dmg`).

## The steps

| | Image | The question | Expected in the log | Stop, or go another way |
|---|---|---|---|---|
| 1 | `M -r RAMROOT -U 1 -s 60 -o 1-look.img rd=md0 cpus=1 wdt=-1 hello_wait=120` (the first evening's 6) | is the storage's controller up | `ufs: own: lga:` lines, no `not used:` | host down: step 1c. This step is **not needed for iOS over USB**: steps 4 to 7 can go on without the flash |
| 1c | the same with `-U 5 -F ufs-phy-fw.bin` in place of `-U 1` | can the kernel bring it up | `ufs: cold:` to `8 link up`, `NOP IN` | [docs/older-route.md](docs/older-route.md), "The cold image", has each `GAVE UP` |
| 2 | `M -r RAMROOT -U 3 ...`, then `-U 4` | does the flash answer | `NOP IN`; then the units' sizes | an `IS` with a bus error: memory the controller may not reach. Send the log, go on with step 4 |
| 3 | `M -r RAMROOT -U 5 ... rd=md0` | the partition table | `ufs: own: userdata LUN 0 ...` and the names Android has (`adb shell ls /dev/block/by-name`) | another table than Android's: **no step that reads iOS from the flash, ever**, until that is understood |
| 4 | `M -p safe -R usb -s 300 -o 4-root.img -r RAMROOT -j root-frankel.img.inject usb_disk_wait=120`, with **no** `usb-disk.py` running | does the third USB interface come up and wait | the serial port on the Mac; `usb disk: the root is on a computer`, `waiting for the computer (the cable is up`; after two minutes `no image (-1` and a panic for want of a root, Android back | no serial port either: the first evening's 5 again, `lga_usbc:` lines. `no host`: the cable, or no way out for the data pins (`lga_usbc=3`) |
| 5 | the same, `-s 600`, **with** `usb-disk.py root-frankel.img` running | does the root come over the cable, and does launchd start | `usb disk: an image of ... MB, read only`; `overlay: the root is usb, ... only ever read`; `exec launchd` | "asked again" on every question: the endpoint's buffer or the cable (another cable, no hub). `ANOTHER IMAGE`: the file changed |
| 6 | the same, `-s 1800` | how far does iOS get, drawn by two cores | `exec backboardd`, `exec SpringBoard` in the first minutes; `overlay:` lines with the memory its writes take; temperatures under 70; on the glass the boot picture, then the Lock Screen | a panic: its log is the result. No new `exec` for 5 minutes with cool cores: the log, then `lga_wdt=0` and the console (`ps`). `overlay: FULL`: `cow_mb=2048` |
| 7 | the same with `lga_gpio=2 lga_spi=3 lga_touch=3` | **SpringBoard under a finger** | `lga_touch:` lines, the Lock Screen follows a swipe, Home | the panel shows it and does not follow: `lga_touch=2` puts the fingers in the log |
| 8 | the same with `cpus=4`, then `cpus=8`, `-s 300` each | does it hold its temperature | every core `came alive`, temperatures that stop rising under 75 | a steady climb: back to two. `lga_cpufreq=2` (no cluster over 1200 MHz) is the next thing to look at |
| 9 | `M -p daily -R usb ...` | everything of the daily profile together | each driver's lines as in its own first look ([docs/drivers.md](docs/drivers.md)) | take the driver that complains out with `name=` and go on without it |

Only one new thing at each step. Steps 6 and 7 may take several runs: nothing is kept from one to the next, by design, so the first start's
long work (iOS registering its programs) is done again each time.

**Where the time goes.** In the emulator the first registration takes about 40 minutes. How long it takes on the phone over USB 2.0 (about
40 MB a second at most) nobody knows. The panel shows the boot picture meanwhile.

**A root with its programs registered already.** That work can be done once, on the computer: run the root in the emulator from a partition
it may write (`ufs_root=ios ufs_native_allow=ios`) until the Lock Screen is drawn, stop, and keep that image. Started again with its writes in
memory it drew the Lock Screen in about 4 minutes instead of 48, with this file's safe profile and two cores, and a swipe opened the Home
Screen. The journal the kernel leaves has 4096-byte sectors, which macOS does not replay: `fsck_hfs -fy`, then clear the
journal's bit (0x2000 of the attributes) in both volume headers, `diskutil enableJournal`, and `fsck_hfs -fn` finds nothing; then `check-root.sh`. `first-springboard.sh -y -r root-started.img` serves it (that is its name in the kit; the first run of `springboard` should use it). It has run in the
emulator only, and what iOS stored there about its device was stored there too: on anything odd, go back to `root-frankel.img`.

**Steps 5 and 6 as one command.** [`first-springboard.sh`](first-springboard.sh) in a folder with the root, the two images and their sums:
`first-springboard.sh -y look`, then `first-springboard.sh -y`. It checks the sums, serves the root, saves the kernel's log from the serial port,
gives the image to `run.sh` (`fastboot boot`, from RAM) and says at the end which of the expected lines are there. Step 4 is a run of
`look.img` with `run.sh` alone, nothing serving. The images hold the time they were made at: iOS's clock starts there.

## Where iOS lives before the storage is split

**On the computer, over the USB cable, with its writes in the phone's memory** (`-R usb`). That is the one way that needs nothing of the
phone's flash: the driver of the storage need not even start, no partition has to be free, and a restart leaves nothing behind. It costs a
cable, a computer that stays awake, and all that iOS wrote at each restart. scion-kernel's `docs/pixel10-root.md` says how it works.

What was looked at and not taken:

- **All of it in RAM**: the root is 21 GB, the phone has 12.
- **`userdata`** (`fastboot flash userdata`): it is Android's data. The older route ([docs/older-route.md](docs/older-route.md)), for a phone without an Android to keep.
- **`userdata_exp.ai`** (8 GiB) or any other partition with something of Google's in it: it is Android's, and too small for this root.
- **An external USB disk**: needs the phone as a USB host, with power out on the port; that driver is not written.
- **Files inside Android's data**, found by their extents: docs/dual-boot.md; nothing of it is tested.

## After it: iOS's own partition

Once the owner has split the storage himself ([docs/dual-boot.md](docs/dual-boot.md)):

1. `M -p safe -U 5 -R ram:ios`: the partition read, its writes in memory. The same root, now without the cable.
2. `M -p safe -U 5 -R own:ios`: written, that partition alone. The audit takes only `ios*`, `scion*` or `darwin*`; the driver's write guard
   has the same list and refuses every name of Android's whatever is asked. Before it, compare the partition table of step 3 with Android's once more.
3. `M -p daily -U 5 -R own:ios`.

The partition has to hold the root: 21 GB of files today, so 32 GB with room to live in.

## The two profiles

| | `-p safe` (`make frankel_safe_defconfig`) | `-p daily` (`make frankel_daily_defconfig`) |
|---|---|---|
| cores | 2 | 8 |
| heat | `lga_thermal=2`, a line a second | `lga_thermal=2` |
| speed | the boot loader's | follows the load (`lga_cpufreq=3`) |
| drawing | the CPU | the CPU, until the GPU was seen |
| log | USB serial port, screen, RAM | the same |
| a hang | restarts after 60 s | the same |
| touch, sensors, battery, motor | off | on |
| radios, sound, cameras | off | off until each was seen: [docs/drivers.md](docs/drivers.md) |

One kernel for both. A word after the options replaces the profile's; `name=` takes it out.
