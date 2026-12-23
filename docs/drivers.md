<!-- SPDX-License-Identifier: MIT-0 -->
# The Pixel 10's drivers: how each is built, looked at, used, and what comes before it

**None of these has run on a phone.** The page of each in scion-kernel (`docs/pixel10-*.md`) has its steps and what the log says; this
table is what the device repository owes each: the setting that builds it, the arguments of its first look, those of daily use, and what
has to have been **seen on the phone** before them. `boot_safe.config` and `boot_daily.config` hold the arguments of the two profiles.

**The iOS 27 kernel has all of them in it, whatever the configuration says**: its build compiles every driver the fork's profile names
(`profiles/ios-27.copy`; scion-kernel's `tools/make-kernel.sh` applies `CONFIG_HAKIOS_*` to the iOS 16.5 kernel only). Two kernels of
23 December, from `frankel_defconfig` and from `frankel_ufs_defconfig`, both held the RAM root, the USB disk, sound and the
modem, which only the second asks for. So what keeps a driver off is that its argument is
not on the command line, and that is what `audit-image.py` reads. The configuration still says what is wanted, and the audit holds an image to it.

"The buses" below are `lga_cpm=3` (the power controller), `lga_gpio=2` (pads), `lga_i2c=3`, `lga_spi=3` and `lga_spmi=2` (reads only). All
drivers marked F are in `frankel_ufs_defconfig` alone, because they read files off the phone's own flash (`-U 5`) or belong to iOS's root.

| Part | `CONFIG_HAKIOS_` | First look | Daily | Seen before the daily arguments | Profile |
|---|---|---|---|---|---|
| Power controller | `LGA_CPM` | `lga_cpm=1` | `lga_cpm=3` | `=1` answers with version 2 | both |
| Pads | `LGA_GPIO` | `lga_gpio=1` | `lga_gpio=2` | the keys read right with `=1` | both (safe: 1) |
| I2C, SPI, SPMI | `LGA_I2C`, `_SPI`, `_SPMI` | with their first user | `lga_i2c=3 lga_spi=3 lga_spmi=2` | the first user's chip answered | daily (safe: SPMI) |
| **Temperatures** | `LGA_THERMAL` | `lga_cpm=3 lga_thermal=1` | `lga_thermal=2` | every sensor answers, 25 to 60 degrees; then `=2 lga_thermal_watch=1` on one core settles | both |
| Cores | (kernel) | `cpus=1` | `cpus=8` | temperatures that settle on one and on two cores. **Never more than two without `lga_thermal=2`** (`audit-image.py`) | safe 2, daily 8 |
| CPU speed | `LGA_CPUFREQ` | `lga_cpufreq=1` | `lga_cpufreq=3`; later 4 with `max77779=2` | `=1` names the levels, `=2` holds 1200 MHz and the temperatures fall | daily |
| Watchdog | `LGA_WDT` | `lga_wdt=20 lga_wdt_test=1`: the phone restarts after 20 s | `lga_wdt=60` | that restart, and a run longer than a minute without one | both |
| Idle cores off | `LGA_IDLE_GUARD` | `sweetc2dry=1` | `sweetc2=2` | `sweetc2=1 sweetc2flags=8`, then one core once; needs the shim's change (scion-soc-lga #14) | no |
| Sleep | `LGA_SUSPEND` | `lga_suspend=1` | none yet | the rehearsal ends by itself | no |
| Battery | `BATTERY`, `MAX77779` | `lga_spmi=2 max77779=1` | `max77779=2` | a charge that is Android's | daily |
| Flat battery stop | `BATTGUARD` | | `battery_stop=3` | the battery's line above | daily |
| Display | `LGA_DPU`, `LGA_PANEL` | `lga_panel=1` | on by default | the first probe's picture; `lga_dpu:` lines that name the layer | both |
| USB port, log | `USB_GADGET`, `LGA_USB` | `lga_cpm=3 lga_usb=5` | the same | a serial port on the computer | both |
| USB-C connector | `LGA_USBC` | `lga_spmi=2 lga_usbc=1` | `lga_usbc=2` (default); 3 if the data pins have no way out | which side the plug is in | both |
| Storage F | `UFS` | `-U 1`, then `-U 5` | `-U 5 -R own:NAME` | the partition table, the same as Android's; the split done by the owner | |
| Root in RAM F | `RAM_ROOT`, `USB_DISK` | `-R usb` | (`-R ram:NAME`: safe start) | the USB log; `usb disk:` finds the computer | |
| iOS's partition encrypted F | `LGA_GSA`, `UFS_ENCRYPT_GSA` | `lga_gsa=1`, 2, then 3 with `ufs_native_encrypt=3` | none yet | a written partition of iOS's own, first without it | no |
| Keys | `LGA_KEYS` | `lga_gpio=1 lga_keys=1` | on with `lga_gpio=1` | right name for each press | both |
| Touch | `LGA_TOUCH` | `lga_touch=1`, then 2 | `lga_touch=3` | fingers in the log at the right places | daily |
| Touch beside the always-on core F | `LGA_TOUCH_BUS` | with `lga_aoc=5 lga_touch=2` | the same as sound | touch alone, and the core alone | no |
| Motion, light, compass | `LGA_SENSORS` | `lga_sensors=1 lga_sensors_chips=3` | `lga_sensors=3` | `=2`: flat on a table reads one g. Off supplies: `lga_sensors_power=1`. **Not with `lga_aoc=4` or 5** | daily |
| Vibration | `LGA_HAPTIC` | `lga_i2c=3 lga_haptic=3` | on with `lga_i2c=3` | the chip's number | daily |
| Flashlight | `LGA_FLASH` | `lga_flash=1`, then 2 | `lga_flash=3` | each LED lit once | no |
| Always-on core F | `LGA_AOC`, `LGA_GSA`, `TRUSTY` | `lga_aoc=1`, 2 with `trusty=2`, 3 | `lga_aoc=5 trusty=2` | its services listed with `=4` | no |
| Sound F | `LGA_SOUND`, `GUARD`, `LGA_AMP` | `lga_amp=1`; then `lga_sound=1` to 4 | `lga_sound=5` with `lga_aoc=5 trusty=2`, no `lga_amp=` | 3 s of silence with the amplifiers in reset, then the quiet tone at `lga_sound_below=96` | no |
| Wi-Fi F | `LGA_WIFI`, `WIFI_STA`, `VENDOR_FILE`, `LGA_PCIE` | `lga_wifi=1` to 4 | `lga_wifi=5`; root with `ENABLE_WIFI=1` | the scan hears networks | no |
| Bluetooth F | `LGA_BT` | `lga_bt=1` to 6 | `lga_bt=7 lga_bt_power=1`; root with `ENABLE_BT=1` | Wi-Fi at 5; the chip's name after its patch | no |
| Modem F | `S5400`, `CELL` | `s5400=1`, 2 | `s5400=8 s5400_power=1 s5400_radio=1` | 3 to 6 in order; needs a telephone program on the root (scion-phoned, not merged) with `s5400_user=1` | no |
| GPS | `LGA_GNSS` | `lga_gnss=1` | 2 (default), with `s5400=7` | the modem hands over its firmware | no |
| Cameras F | `LGA_CAMERA` | `lga_camera=1` to 4 | `lga_camera=8 lga_cam_power=1`, `mkimage.sh -j` | `=6` and 7: a frame that shows the room | no |
| GPU | `LGA_GPU`, `PVR`, `TRUSTY` | `lga_gpu=1`, 2 | `lga_gpu=13 trusty=2`; root with `ENABLE_PVR_METAL=1` | steps to 12, the triangle on the glass; the firmware file on the root | no: `lga_gpu=0` |
| Video codec | `LGA_VPU` | `lga_vpu=1`, 2 | none: decodes nothing yet | | no |

The kernel's line holds 607 characters: the daily profile, the storage and the root's words take about 330. `mkimage.sh` refuses a
line over 560.

## Options on the root

The root (`tools/ios27/pixel/build-root.sh` in scion-kernel) draws with the CPU. `ENABLE_PVR_METAL=1` adds the Metal library, which does
nothing for a program that is not in its list, and nothing at all without `lga_gpu=13`. `ENABLE_WIFI`, `ENABLE_BT` start iOS's own services
for the radios. All are off by default. A root built with them still starts with the safe profile: each driver then says it is not there.

## Memory no image may use

The loader keeps XNU out of what other processors on the chip use, from its own list as well as from the boot loader's device tree
(`xnuloader/platforms/frankel.c`; `tools/lga-keep-out-test.sh` compares it with the reserved memory of the stock tree): the always-on
core (0x8d200000, 48 MiB), the modem's three pieces (0xe8000000, 32 MiB; 0xea400000, 12 MiB; 0xf6200000, 4 KiB), and eleven more that no driver's page
named, among them the GPU's and the codec's firmware and the security processor's.
