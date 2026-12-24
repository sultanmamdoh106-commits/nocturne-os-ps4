# Nocturne OS — top level build
#
# Targets:
#   make validate   static checks on the whole project (no root, no PS4)
#   make initramfs  compile the static init and produce dist/initramfs.cpio.gz
#   make kernel     fetch the PS4 kernel tree and build dist/bzImage
#   make rootfs     build the root filesystem with Buildroot (long, needs host tools)
#   make bootfiles  collect the four files the PS4 loader reads
#   make dist       archive the source tree and the artifacts that were built
#   make clean      remove build/ and dist/

SHELL := /bin/bash
.DEFAULT_GOAL := validate

validate:
	@mkdir -p dist
	@python3 tools/verify.py --report dist/VALIDATION.txt

firmware:
	@bash tools/fetch-firmware.sh

initramfs:
	@bash initramfs/build-initramfs.sh

kernel:
	@bash kernel/build-kernel.sh

rootfs:
	@bash rootfs/build-rootfs.sh

bootfiles: initramfs
	@bash boot/make-boot-files.sh

dist: validate
	@bash tools/archive.sh

clean:
	rm -rf build dist

.PHONY: validate firmware initramfs kernel rootfs bootfiles dist clean
