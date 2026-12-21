<!-- SPDX-License-Identifier: MIT-0 -->
# What other Tensor ports found: facts for the Pixel 10's drivers

Other people have brought Darwin up on earlier Pixels and written down how the hardware behind Google's co-processors
is reached. Their code is not here and will not be: most of it carries no licence, some follows GPL sources closely.
What a chip or a firmware expects of its host is a fact, and this file keeps the facts, in our own words, each with
where it was read, for Scion's own drivers to be written from.

**Every address, pin and number below is an earlier phone's** (Tensor G3 "zuma": Pixel 8, 8a; Tensor G4 "zumapro":
Pixel 9 Pro) unless it says frankel. The Tensor G5 is a different SoC: the mechanism carries over, the addresses do
not. Each section ends with what has to be read from a frankel before a line of driver is written. **None of this
has been checked by Scion on any phone.**

Sources, named by letter below:

- **A** Martin Valba's Pixel 8a port, github.com/Martinvlba/hakios-devices-akita, as carried in
  Policeman-sdk/hackios-devices-tegu at ed87244 (`drivers/`), no licence stated: the header comments of each driver.
- **I** iTensor, github.com/appmeloncreator/iTensor, branch `kernel` at 6ccbcda (Pixel 9 Pro), its own work under
  APSL-2.0: `drivers/board/zuma_pcie.c`, `zuma_bcm_sta.c`, `zuma_bt.c`, and its `NOTICE.md`.
- **M** Anders Madsen's Pixel 10 Pro port, github.com/TheAndersMadsen/ios-on-pixel-10 at 803ec976.
- **G** Google's kernel modules for these phones (GPL-2.0), which A and I cite as where they read the hardware's side.

## AoC, the always-on co-processor (A)

Audio (the speaker amplifiers' sample stream), the sensors and, on the Pixel 10, the touch controller's bus sit behind
it. Bringing it up on zuma, as A describes Android doing it:

1. ask the AoC's power on through a request register and read its status;
2. copy Google's signed firmware image into the AoC's reserved memory (a `no-map` carveout in the device tree);
3. have the GSA, Google's security co-processor, authenticate the image: a mailbox of shared registers, the command in
   the first, the argument count in the second, an interrupt bit raised to send and another read for the answer; the
   load command takes the physical addresses of the image's header and body;
4. write the firmware's start parameters at its IPC block;
5. start it, which is **not** a mailbox command but a request to the GSA's hardware-manager service through Trusty;
6. wait for the IPC block's magic; the AoC then lists its services there, each a pair of message rings.

A found the AoC already running when its kernel started, left on by the boot loader or by Android's last boot, and the
GSA mailbox answering. Whether a kernel can simply attach to a running AoC, without loading it again, A does not say.

To read from a frankel: the AoC's node in the stock device tree (request register, carveout, mailbox), whether ABL
leaves it running, the firmware image's name and header generation.

## Trusty, the secure world's OS (A)

Reached by SMC from EL1. Fast calls run to completion; standard calls can return "interrupted" and are resumed with a
no-op or restart call. Memory is shared with it through Arm FF-A: the message buffers registered once, then each
shared page described and its handle used as the address in Trusty's virtio rings. Trusty IPC runs over a virtio
device with two rings; the host sets its status, starts it, posts receive buffers and waits for Trusty's "go online"
before it connects to a service by name. A ran all of it polled, without an interrupt. A's port read a version string,
API version 5 and FF-A 1.0 from its phone.

Scion's shim answers vendor SMCs made by HVC with "not supported" (scion-soc-lga, `start.S`), on purpose: a Trusty
client is a deliberate, reviewed opening of that gate for named calls, not a default.

To read from a frankel: Trusty's API and FF-A versions (read-only fast calls), the service names its GSA offers.
M reports the Pixel 10's GPU firmware being brought up by way of Trusty.

## The cellular modem (A)

zuma has a Samsung Exynos 5300 on PCIe channel 0, with a few megabytes of the phone's RAM shared between the two.
The boot, as A describes it: the shared memory's control words set for a boot, the first-stage loader put where the
modem's ROM fetches it, the modem powered through its pins, the link trained at the ROM's speed and the modem found on
it, the loader's address and size told and a doorbell rung; then the link retrained faster, and the firmware sent stage
by stage through a raw queue (a table of contents, the main image, further images, then the phone's own calibration
and identity data), a start handshake, and after that a command protocol in framed messages on numbered channels.

A's port keeps the phone's calibration and identity data out of its repository and never asks the modem for the
device's identity. Scion's rule is the same and stricter: the driver never writes the modem's stored data, never
reports or alters an identity, and logs none.

The Pixel 10's modem is an Exynos 5400 on PCIe channel 0 by its own stock device tree
([stock-device-tree-facts.md](stock-device-tree-facts.md)). To read from a frankel: the modem's node in
the stock tree (shared memory layout, channel numbers, pins), the PCIe host it hangs on, the firmware's table of
contents. The Tensor G5's PCIe host is not zuma's and needs its own driver first; the Wi-Fi chip needs the same host.

## Wi-Fi: Broadcom BCM4390 over PCIe (I)

The Pixel 9 Pro's chip, and by one public report the Pixel 10 Pro's; frankel's is not confirmed. A FullMAC chip: its
firmware scans, joins and does the WPA2 handshake, and passes Ethernet frames. Bring-up as I describes it: the chip's
power pin raised and given 200 ms, the link trained, the chip's cores found from its tables, its processor halted, the
firmware written into its memory, the calibration file written below the top of memory with a length token, a random
seed and the reset vector, the processor released, and the address of a shared area awaited at the top of its memory.
After that, message rings in host memory: control submit and complete, receive-buffer post and receive complete,
transmit complete, and a transmit flow ring the firmware is asked to create when the first frame is sent.

Scion's Wi-Fi driver is brcmfmac through LinuxKPI, whose PCIe side speaks the same ring protocol. Whether its version
matches this chip's firmware is the first thing to check; if it does, the Pixel 10 needs a chip entry and a PCIe host,
not a second Wi-Fi driver.

To read from a frankel: the chip (PCI id, from Android's `lspci` or the stock tree), its firmware and calibration file
names, the power and wake pins.

## Bluetooth: the Broadcom chip's other half (A, I)

HCI in H4 framing over a UART of its own. From the phone's Bluetooth HAL configuration and traces, as A and I report:
reset, read the chip id, raise the baud rate with a vendor command, enable fast download, enter the download mode and
wait 50 ms, send the firmware file's records (each is an HCI command), launch and wait 250 ms, reset again, then set
the low-power mode and the address. On zuma the chip's power pin goes through a latch that must be pulsed after each
change, which was found by tracing, not from any source. I found the Bluetooth firmware needing the Wi-Fi firmware
already running.

To read from a frankel: which UART, its clock, the power and wake pins and whether a latch sits in between, the
firmware file's name.

## Haptics: Cirrus Logic CS40L26 (A)

frankel's own chip is a CS40L27B at I2C address 0x43, by its stock device tree
([stock-device-tree-facts.md](stock-device-tree-facts.md)); what follows is the CS40L26 of the earlier phones, the
same driver family.

A boosted haptic amplifier with a DSP, on I2C, driving a linear resonant actuator. Registers are 32-bit addresses and
values, big-endian on the bus. The chip boots a ROM firmware that can already play built-in effects through a mailbox
register: one value range plays a ROM effect by number, another a RAM effect, one value stops. Google's driver then
loads Cirrus's RAM firmware and tuning files for the wavetable and the calibrated resonance. The motor's resonant
frequency and resistance defaults are in the device tree and differ by phone; Android stores a per-phone calibration.

Scion's rule for the S9 stands here: haptics off between 21:00 and 08:00 at home, and gain kept within the tree's
limits.

To read from a frankel: that the chip is a CS40L26 at all, its bus and address, reset and interrupt pins, the motor's
defaults.

## Speaker amplifiers and GNSS (A)

Recorded so nobody assumes them: zuma's speakers are two Cirrus CS35L41 on SPI, their audio coming from the AoC's TDM
port, this side being control only; the Pixel 8's GNSS is a Broadcom BCM4775, the 8a's a Samsung part started by the
modem. Which the Pixel 10 has is not known here. A never writes a position to its log; neither will Scion.
