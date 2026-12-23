<!-- SPDX-License-Identifier: MIT-0 -->
# Android and iOS on one Pixel 10: room for iOS, on the empty phone

Status: **tried on disk images only. No step here has been done on this phone.** Why it is so: [dual-boot.md](dual-boot.md).
For a 128 GB phone with Google's build CP4A.261205.008.B3, freshly installed and **empty**: everything in Android is erased. About 45 minutes,
the changing of the table itself a few seconds. Everything is typed on the Mac, in the folder prepared for this:

    cd ~/pixel10-split      # lga-split/ (scion-kernel, tools/), init_boot-google.img, init_boot-root.img, KernelSU.apk

**The size to choose** (step 5): **32 GiB for iOS**, which leaves Android 77 of today's 109. iOS can get more later without a wipe of Android; Android getting
room back later most likely costs one. The other choice is 40 for iOS, 69 for Android. Google's 8 GiB of preloaded AI packages go either way; Android
can most likely fetch them again by itself (not proven).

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

1. After `flash-all`, start Android and skip everything: no account, no fingerprint, no PIN. Turn on USB debugging, and "Always allow" for this Mac.
2. `adb reboot bootloader`, then `fastboot flash init_boot init_boot-root.img`, then `fastboot reboot`.
   This is Google's own start image with KernelSU added. Google's goes back in step 6.
3. `adb install KernelSU.apk`. Open KernelSU on the phone, Superuser, and allow **Shell**.
4. `adb shell su -c id` has to say `uid=0(root)`.

## 2. The save (reads only)

    python3 lga-split/split.py save save

Seen: three files with their numbers, and `Google's table, both copies whole: 35 partitions, 31147008 blocks.`
Copy the folder `save` to a second place. It is the way back.

## 3. First rehearsal: the table written over itself (changes nothing)

    python3 lga-split/split.py rehearse save

Seen: `nothing: every block is written with what it holds`, and a last line with `--yes` and a number. The same command again with that ending:

    python3 lga-split/split.py rehearse save --yes NUMBER

Seen: `Done: written, and read back`. Then `adb reboot`: Android has to start as before. If it does not: stop; the storage does not take writes as we think.

## 4. Second rehearsal: 8 KB through fastbootd (changes nothing)

This is the way a later, smaller change could be mended if Android did not start. Now it costs at most an empty Android.

    adb reboot fastboot
    fastboot getvar is-userspace                              # has to say: yes. If not: fastboot reboot, and skip this step
    fastboot flash userdata save/userdata-first-8k.bin
    fastboot reboot

Android has to start as before. If it asks to erase the data: say yes, tell us, and begin again at 1. The split can still be done; the later changes without a wipe wait.

## 5. The split (only after your yes)

    python3 lga-split/split.py split save

Seen: `userdata_exp.ai` gone, `userdata` 77.28 GiB, `ios` 32.00, and a number. **This is the moment to say yes or no.** For the other size add `--ios 40`, here and
in the next line.

    python3 lga-split/split.py split save --yes NUMBER

Seen: `Done: written, and read back from the storage; both copies are whole.`, and two sizes for step 6. Anything else: do not restart; run the same command without `--yes`, it says what is there.
Changed your mind? As long as step 6 has not begun, `restore` (below) and nothing is lost.

## 6. Google's start image back, and a new Android

    adb reboot bootloader
    fastboot flash init_boot init_boot-google.img
    fastboot reboot fastboot
    fastboot getvar is-userspace                              # yes. If not: stop here
    fastboot getvar partition-size:userdata                   # 0x1351A1A000, as step 5 said (0x1151A1A000 with 40 for iOS)
    fastboot getvar partition-size:ios                        # 0x8000FB000 (0xA000FB000)
    fastboot erase userdata
    fastboot erase metadata
    fastboot reboot

If a size is missing or another one: do not erase, ask. The first start takes a few minutes. If Android offers "Factory data reset" by itself: accept, it does the same.

Then look: it starts to the welcome page; a call, Wi-Fi, fingerprint work; with USB debugging on, `adb shell df -h /data` says about 77G (69G). Now the phone can be set up for daily use.

## From now on

- **Never** `flash-all`, never the boot loader package: they may write Google's table back. Updates come as usual, over the air. After one, iOS's room is still there.
- "Erase all data" in Android's settings only empties Android. iOS's room stays.

## If something goes wrong

| what is seen | what to do |
|---|---|
| The cable came off or the Mac stopped during step 5 | the phone finishes by itself. Run step 5's first command again: it says `already so`, or goes on |
| The phone went off during step 5 | start it. On images it came up with the old or the new table, always a whole one. Old: Android starts, step 5 again. New: go to step 6 |
| Android does not start after step 5 | that is expected, its data has moved. Go to step 6 |
| Android does not start after step 6 | `adb` and root are gone, fastboot is not. Recovery, "Wipe data/factory reset", once. If that does not help: ask, erase nothing else |
| fastboot shows no partitions at all | both copies of the table are gone: never seen in any cut on images. Stop. **The one case without a tried way back** |

## All the way back to Google's table

With root as in step 1 (`split.py` needs Android running):

    python3 lga-split/split.py restore save                   # shows it, with a number
    python3 lga-split/split.py restore save --yes NUMBER

Then `adb reboot bootloader` and `flash-all` of the build that is installed, or a newer one: with Google's table it may be used again. Everything of both systems is
gone, and the phone is as from the shop, still unlocked.
