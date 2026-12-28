<!-- SPDX-License-Identifier: MIT-0 -->
# Android and iOS on one Pixel 10: room for iOS, on the empty phone

Status: **tried on disk images only. No step here has been done on this phone.** Why it is so: [dual-boot.md](dual-boot.md).
For a 128 GB phone with Google's build CP4A.261205.008.B3, freshly installed and **empty**: everything in Android is erased. About 45 minutes,
the changing of the table itself a few seconds. Everything is typed on the Mac, in the folder prepared for this:

    cd ~/pixel10-split      # lga-split/ (scion-kernel, tools/), init_boot-google.img, init_boot-root.img, KernelSU.apk

**The size to choose** (step 5): **32 GiB for iOS**, which leaves Android 69 for itself, of today's 101. The other choice is 40 for iOS, 61 for Android.
**Google's 8 GiB of AI packages stay** (the partition `userdata_exp.ai`): no step here writes into them. The price: **another size later, for either side,
wipes Android again**, and iOS's data has to be saved and put back. So choose with room to spare.

**The root of step 1, in one line**: KernelSU is an open-source program that gives `adb` full power over Android for this hour; it sits in a changed copy of
Google's own start image and is gone when step 6 puts Google's back. It is KernelSU 3.3.2 from github.com/tiann/KernelSU (releases; the checksums are the ones published
there), put into Google's `init_boot` of this build with its own tool on the Mac. Done a second time it gave the same file to the byte.

    shasum -a 256 -c SHA256SUMS      # every line has to end in OK
    # init_boot-root.img    c630be22452c5fe863e3e03a1f0addf0636971691c803acb4fe0b268c72b7b84
    # init_boot-google.img  2715464af0b8a862323e5e920523e239d7ee850977cd92bec8498eb5794cae23
    # KernelSU.apk          6ec8cf9be90b88328e9298702b43be42c1d12f8843c34dddf8de6bee38115790

**Stop** at any line that says `REFUSED`, `FAILED` or `STOPPED`, or at anything that looks other than written here. Leave the phone on and on the cable, and ask.
Nothing before step 5 changes the table. Before the start: battery above 60 %, a good cable, **no other phone on the Mac**.

## 1. Android for an hour, with root (10 minutes)

0. The other slot holds the same build already ([FIRST-TEST.md](../FIRST-TEST.md), the day, step 4), and automatic system updates are off. An update after this
   point would take the root away.
1. After `flash-all`, start Android and skip everything: no account, no fingerprint, no PIN. Turn on USB debugging, and "Always allow" for this Mac.
2. `adb reboot bootloader`, then `fastboot flash init_boot init_boot-root.img`, then `fastboot reboot`.
   This is Google's own start image with KernelSU added. Google's goes back in step 6.
3. `adb install KernelSU.apk`. Open KernelSU on the phone, Superuser, and allow **Shell**.
4. `adb shell su -c id` has to say `uid=0(root)`.

## 2. The save (reads only)

    python3 lga-split/split.py save save

Seen: three files with their numbers, `Google's table, both copies whole: 35 partitions, 31147008 blocks.`, and
`userdata_exp.ai: holds a volume: Google's AI packages.` If the last one says `EMPTY`: Android has given the packages up already. Ask before step 6.
Copy the folder `save` to a second place. It is the way back.

## 3. First rehearsal: the table written over itself (changes nothing)

    python3 lga-split/split.py rehearse save

Seen: `nothing: every block is written with what it holds`, and a last line with `--yes` and a number. The same command again with that ending:

    python3 lga-split/split.py rehearse save --yes NUMBER

Seen: `Done: written, and read back`. Then `adb reboot`: Android has to start as before. If it does not: stop; the storage does not take writes as we think.

## 4. Left out

(It rehearsed the repair of a later change without a wipe. With Google's AI partition kept there is no such change.)

## 5. The split (only after your yes)

    python3 lga-split/split.py split save

Seen: `userdata` 69.28 GiB, `ios` 32.00, `userdata_exp.ai: stays, not one block of it is written`, and a number. **This is the moment to say yes or no.**
For the other size add `--ios 40`, here and in the next line.

    python3 lga-split/split.py split save --yes NUMBER

Seen: `Done: written, and read back from the storage; both copies are whole.`, `userdata_exp.ai: holds a volume`, and three sizes for step 6.
Anything else: do not restart; run the same command without `--yes`, it says what is there.
Changed your mind? As long as step 6 has not begun, `restore` (below) and nothing is lost.

## 6. Google's start image back, and a new Android

    adb reboot bootloader
    fastboot flash init_boot init_boot-google.img
    fastboot reboot fastboot
    fastboot getvar is-userspace                              # yes. If not: stop here
    fastboot getvar partition-size:userdata_exp.ai            # 0x200000000, as step 5 said
    fastboot getvar partition-size:userdata                   # 0x1151A1A000 (0xF51A1A000 with 40 for iOS)
    fastboot getvar partition-size:ios                        # 0x8000FB000 (0xA000FB000)
    fastboot erase userdata
    fastboot erase metadata
    fastboot reboot

If a size is missing or another one: do not erase, ask. Erase these two and nothing else: never `userdata_exp.ai`.
The first start takes a few minutes. If Android offers "Factory data reset" by itself: accept, it does the same.

Then look: it starts to the welcome page; a call, Wi-Fi, fingerprint work; with USB debugging on, `adb shell df -h /data` says about 77G
(69G), some 9 of them used already: 8 are the AI partition. And `adb shell getprop persist.vendor.intelligence` says `on`: the packages are in use. If it says
anything else, Android may have given their room to its data; nothing else is broken, but do not set the phone up yet, ask
([dual-boot.md](dual-boot.md), "If the AI packages are gone"). Now the phone can be set up for daily use.

## From now on

- **Never** `flash-all`, never the boot loader package: they may write Google's table back. Updates come as usual, over the air. After one, iOS's room is still there.
- "Erase all data" in Android's settings only empties Android. iOS's room stays, and so do the AI packages.
- Another size: the way back below as far as `restore`, then step 5 with the new size, then step 6. Android is empty after it. iOS's volume has to be made again too.

## If something goes wrong

| what is seen | what to do |
|---|---|
| The cable came off or the Mac stopped during step 5 | the phone finishes by itself. Run step 5's first command again: it says `already so`, or goes on |
| The phone went off during step 5 | start it. On images it came up with the old or the new table, always a whole one. Old: Android starts, step 5 again. New: go to step 6, and then finish the table (below), before iOS is put on the phone |
| Android does not start after step 5 | that is expected, its data has moved. Go to step 6 |
| Android does not start after step 6 | `adb` and root are gone, fastboot is not. Recovery, "Wipe data/factory reset", once. If that does not help: ask, erase nothing else |
| fastboot shows no partitions at all | both copies of the table are gone: never seen in any cut on images. Stop. **The one case without a tried way back** |

### Finishing the table after the phone went off in step 5

Android and fastboot read a table that was cut halfway, so step 6 looks right. But its two copies can still differ in how many entries they say they
have (64 and 128), and then iOS's kernel writes nothing: its guard says `the primary and the backup say different things`. Android does not start
between the cut and step 6, so it is finished after it: root again (step 1, 2 to 4; nothing is erased by it), then

    python3 lga-split/split.py split save                     # with the same --ios as in step 5

It says `the table is already so`: nothing to do. Or `nothing more: what a cut left half done is finished`, with a number: the same command with `--yes`
and that number. Only the table's own blocks are written; the new Android's data stays, although the program says it is lost. Then Google's start image
back (`fastboot flash init_boot init_boot-google.img`). On images only, like everything here.

## All the way back to Google's table

With root as in step 1 (`split.py` needs Android running):

    python3 lga-split/split.py restore save                   # shows it, with a number
    python3 lga-split/split.py restore save --yes NUMBER

Then `adb reboot bootloader` and `flash-all` of the build that is installed, or a newer one: with Google's table it may be used again. Everything of both systems is
gone, and the phone is as from the shop, still unlocked.
