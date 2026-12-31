# SPDX-License-Identifier: GPL-2.0-only
#
# Image rules for the NETGEAR (Foxconn) boards on the xRX500 SoCs.
#
# Same EVA-era SoC, different boot loader: these boards run a DNI
# U-Boot which boots a plain uImage with bootm, with no preamble or
# EVA packing.
#
# The load address is not the EVA one. This U-Boot's bootm memmoves
# the image from its staging buffer to the load address through the
# cache and jumps without flushing, so a kernel loaded at a cached
# address starts from stale memory and resets at the jump. Vendor
# images load at an uncached address for the same reason. Enter in
# KSEG1; the lzma-loader flushes the caches before anything runs
# cached.
# Per-device: all image .mk files are read before any device is
# evaluated, so a file-scope assignment here would override the AVM
# boards' load address too.

DEVICE_VARS += NETGEAR_BOARD_ID NETGEAR_CHK_REGION NETGEAR_CHK_VERSION

# The vendor "fullimage": the squashfs wrapped in a filesystem-type
# uImage, concatenated with the kernel uImage, each member padded to
# 16 bytes with ASCII "0" as the UGW build did, and the lot wrapped
# in a multi-type uImage. The updater locates the members by their
# uImage headers and writes them to the kernel and rootfs volumes of
# both banks.
define Build/ltqcpe-fullimage
	$(STAGING_DIR_HOST)/bin/mkimage -A MIPS -O Linux -C lzma -T filesystem \
		-e 0x00 -a 0x00 -n 'LTQCPE RootFS' -d $(IMAGE_ROOTFS) $@.rootfs
	rm -f $@.members
	for f in $@.rootfs $(IMAGE_KERNEL); do \
		cat $$f >> $@.members; \
		pad=$$(( (16 - $$(stat -c%s $$f) % 16) % 16 )); \
		if [ $$pad -ne 0 ]; then \
			head -c $$pad /dev/zero | tr '\0' '0' >> $@.members; \
		fi; \
	done
	$(STAGING_DIR_HOST)/bin/mkimage -A MIPS -O Linux -C none -T multi \
		-e 0x00 -a 0x00 -n 'XRX500 Fullimage' -d $@.members $@
	rm -f $@.rootfs $@.members
endef

# NETGEAR .chk header in the vendor layout: board id NUL-padded to 20
# bytes and a real version in the reserved field, both of which the
# vendor updater checks. mkchkimg writes neither, so use our own
# wrapper.
define Build/netgear-versioned-chk
	$(TOPDIR)/scripts/netgear-chk.py --board-id $(NETGEAR_BOARD_ID) \
		--region $(NETGEAR_CHK_REGION) --version $(NETGEAR_CHK_VERSION) \
		--input $@ --output $@.new
	mv $@.new $@
endef

define Device/netgear_d7000-v2
  KERNEL_LOADADDR := 0xa3000000
  KERNEL_ENTRY := 0xa3000000
  KERNEL := kernel-bin | append-dtb | lzma | loader-kernel | uImage none
  KERNEL_INITRAMFS := $$(KERNEL)
  DEVICE_VENDOR := NETGEAR
  DEVICE_MODEL := D7000
  DEVICE_VARIANT := v2
  SOC := xrx500
  DEVICE_DTS := netgear_d7000v2
  # The factory image installs through the vendor web UI or the
  # NMRP/TFTP recovery and writes both banks. The version must be
  # higher than the installed vendor firmware (latest 1.0.0.82) for
  # the web UI to accept it. sysupgrade works from a running OpenWrt:
  # it rewrites the active bank's kernel/rootfs UBI volumes in place.
  DEFAULT := n
  IMAGES := sysupgrade.bin factory.chk
  IMAGE/sysupgrade.bin := sysupgrade-tar | append-metadata
  IMAGE/factory.chk := ltqcpe-fullimage | netgear-versioned-chk
  NETGEAR_BOARD_ID := U12L358T00_NETGEAR
  NETGEAR_CHK_REGION := 1
  NETGEAR_CHK_VERSION := 1.0.0.99_1.0.1
  DEVICE_PACKAGES := kmod-dsa-lantiq-gswip-xrx500 xrx500-phy11g-firmware \
	uboot-envtools kmod-vrx320-ep kmod-vrx320-tc-ptm kmod-ltq-vdsl-vr10 \
	kmod-ltq-vdsl-vr10-mei ltq-vdsl-vr10-app dsl-vr10-firmware-xdsl \
	kmod-usb-storage kmod-usb-storage-uas kmod-fs-vfat kmod-fs-ext4 \
	block-mount usbutils pciutils
endef
TARGET_DEVICES += netgear_d7000-v2
