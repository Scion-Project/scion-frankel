# What the Pixel 10's own device tree says

Facts read from the device trees in Google's factory image for frankel, build CP3A.261005.005: the base tree
(`google,lga`, in `vendor_kernel_boot`) and the frankel overlays in `dtbo` (board id 0x703xx; the facts below are the
same in every frankel revision read). Read on a server, with `dtc`; no phone involved. Nothing of Google's is in this
repository: no tree, no kernel, no firmware. These are names, addresses and pin numbers, each of which the phone would
also tell anyone who asked it.

They correct and narrow [tensor-hardware-facts.md](tensor-hardware-facts.md), which was written from other ports of
other phones. Where the two differ, this file is the one about frankel.

**None of it has been seen on a phone.** A device tree says what Google's kernel is told; it does not say how a chip
behaves.

## The boards in the image

| dtbo board id | root compatible |
| --- | --- |
| 0x703xx | `google,lga-frankel` (Pixel 10) |
| 0x704xx | `google,lga-blazer` (Pixel 10 Pro) |
| 0x705xx | `google,lga-mustang` (Pixel 10 Pro XL) |
| 0x70101 | `google,lga-deepspace` |
| 0x78000 | `google,lga-emulator` |

The stock kernel in the same image is Linux 6.6.127-android15, packed as an LZ4 legacy frame of 17.3 MB, 36.9 MB
unpacked, asking for 37.5 MB to run in.

## Keys

`gpio-keys` on `cpm_pinctrl` (`pinctrl@5280000`, `google,lga-cpm-pinctrl`, 57 pads): volume down pad 0x33, volume up
pad 0x34, power pad 0x30, all active low. The same as blazer's, which is why scion-soc-lga's chooser reads frankel's
keys (its `board.c`).

## Modem

| | |
| --- | --- |
| Node | `cpif`, `samsung,exynos-cp`, name `s5400` (Exynos 5400), with `samsung,exynos-cp-shmem` for the shared memory |
| Link | PCIe, channel 0: the host at `pcie@c500000`, one lane |
| Boot | a SPI bus of its own for the first stage (`cpboot_spi_bus_num` 15) |
| Shared memory | an "IPC" region with a legacy format queue (4 KB each way) and a raw queue (2 MB each way); the offsets of each are properties of the node |
| Signals | AP-to-modem and modem-to-AP "interrupts" are numbered bits of a status word in shared memory (message, wake-up, status, active, display state, PCIe link acknowledge); three pins on `cpm_pinctrl` come back from the modem (wake-up, phone active, warm reset) |
| Power | its own PMIC (`google,s5910-spmi`) on a bit-banged SPMI bus |

So the upper half is Samsung's shared-memory protocol, as on the Exynos phones Scion already knows, and the lower half
is the PCIe link. That is the split the driver will have: one protocol core, a link behind an interface.

## PCIe hosts

Two, both `google,lga-pcie`, with register blocks named `sii`, `top`, `phy_sram`, `dbi`, `atu` and `config`: the
`dbi`/`atu` pair is the layout of a Synopsys DesignWare core. `pcie@c500000` (configuration space at 0x40000000) carries
the modem; `pcie@3c500000` (0x60000000) carries the Wi-Fi chip. Link speed up to generation 4. The PHY takes a
firmware (`phy_fw` clock, `phy_sram` block).

## Wi-Fi and Bluetooth

Wi-Fi: a Broadcom chip on `pcie1`; the node (`android,bcmdhd_wlan`) only names three pins, power, host wake and device
wake. **The tree does not name the chip.** Its PCI id has to come from the phone (`lspci` in Android) or from the
firmware file names in the vendor image.

Bluetooth: `goog,nitrous`, Google's power and low-power glue for a Broadcom Bluetooth chip on a UART: host wake-up,
device wake-up, shutdown and time-sync pins. No latch is described.

## Haptics

A Cirrus Logic **CS40L27B**, not a CS40L26, though Google's driver family and input device are named cs40l26: I2C
address 0x43 on `lsioe_cli10_i2c`, a reset pin and an interrupt on `cpm_pinctrl`. The motor's defaults are in the node:
resonance word 0x208000, resistance word 0x68000, boost limit 2.5 A, boost voltage 11 V. The NFC chip (ST21NFC) is on
the same bus.

## Touch

FocalTech (`focaltech,ts`) on SPI (`lsion_cli20_int3_spi`, 20 MHz), 16 by 36 channels, ten touches, a reset pin and an
interrupt. Coordinates run to 10799 by 24239, ten units to a pixel of the 1080 by 2424 panel. Firmware file
`focaltech_ts_fw.bin`. Google's driver sends the raw frames to user space ("touch offload"); the chip also reports
plain touches on its own, which is what a first driver uses.

## GNSS

`samsung,exynos-gnss`, device name "KEPLER", on a SPI bus of its own (`lsios_cli6_spi`) with one pin each way. A
Samsung GNSS chip driven as a message pipe: the position work is in the chip and in Google's user-space daemon, not in
the kernel.

## Audio

Two Cirrus CS35L43 speaker amplifiers on SPI (`lsion_cli18_int1_spi`), each with a reset pin and an interrupt. The
sample stream comes from the AoC (`google,aoc` at 0x9000000, `google-aoc-snd-pcm`), as on earlier Tensors.

## Display and GPU

Display: `verisilicon,dc9x00` at `sswrp_dpu` + 0x200000, with layer, blender, write-back and panel interrupts named
one by one, and two DSI hosts. The panels are Google's `gs-*` panel drivers; which one is fitted is read from the
panel at boot.

GPU: `google,lga-gpu`, `img,gpu` at 0x34800000 (the Imagination core's registers at 0x34f00000), behind an IOMMU, with
a reserved region for its firmware.

## The secure side

Trusty is described as `android,trusty-smc-v1` with its interrupt, log and virtio children; the GSA as
`google,gs101-gsa-v1` at 0xe010000 with a mailbox. The fingerprint sensor is a Qualcomm ultrasonic one
(`qcom,qbt-handler`). The charger and fuel gauge are a MAX77779 on SPMI; Scion does not write to them.

## Still to read from a phone

- the Wi-Fi chip's PCI id and its firmware and calibration file names;
- which UART the Bluetooth chip is on and its firmware file's name;
- which panel is fitted;
- that each of the above answers where the tree says it is.
