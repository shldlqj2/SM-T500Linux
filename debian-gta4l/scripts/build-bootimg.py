#!/usr/bin/env python3
"""Build the SM-T500 Android v2 boot image from Debian and U-Boot payloads."""

import argparse
import gzip
import hashlib
import os
from pathlib import Path
import struct
import tarfile
import time
import zlib


PAGE_SIZE = 4096
BOOT_LIMIT = 96 * 1024 * 1024
HEADER_SIZE = 1660
KERNEL_ADDR = 0x00008000
# deviceinfo reserves the larger address for the FIT. Stock uses 0x02000000.
RAMDISK_ADDR = 0x20000000
TAGS_ADDR = 0x01E00000
DTB_ADDR = 0x01F00000
LINUX_ADDR = 0x80000000
FDT_MAGIC = 0xD00DFEED
DEFAULT_CMDLINE = (
    "root=PARTLABEL=userdata rw rootwait console=ttyMSM0,115200 "
    "console=tty0 quiet loglevel=3 rcupdate.rcu_expedited=1 kpti=off "
    "clk_ignore_unused pd_ignore_unused"
)


def padding(size, alignment):
    return b"\0" * (-size % alignment)


def check_fdt(data, label):
    if len(data) < 56:
        raise ValueError(f"{label}: truncated device tree")
    (magic, total, off_struct, off_strings, off_reserved, version, compatible,
     _cpu, len_strings, len_struct) = struct.unpack_from(">10I", data)
    if (
        magic != FDT_MAGIC or not 56 <= total <= len(data)
        or not 16 <= compatible <= 17 <= version
        or not 40 <= off_reserved <= total - 16 or off_reserved % 8
        or not 56 <= off_struct <= total - 4 or off_struct % 4
        or not 0 < len_struct <= total - off_struct
        or not 40 <= off_strings <= total or len_strings > total - off_strings
        or struct.unpack_from(">I", data, off_struct)[0] != 1
    ):
        raise ValueError(f"{label}: invalid flattened device tree header")
    return total


class Fdt:
    """Minimal flattened device tree encoder for the inline FIT."""

    def __init__(self):
        self.structure = bytearray()
        self.strings = bytearray()
        self.offsets = {}

    def begin(self, name):
        name = name.encode("ascii") + b"\0"
        self.structure.extend(struct.pack(">I", 1) + name + padding(len(name), 4))

    def end(self):
        self.structure.extend(struct.pack(">I", 2))

    def prop(self, name, value):
        if name not in self.offsets:
            self.offsets[name] = len(self.strings)
            self.strings.extend(name.encode("ascii") + b"\0")
        if isinstance(value, str):
            value = value.encode("ascii") + b"\0"
        elif isinstance(value, int):
            value = struct.pack(">I", value)
        self.structure.extend(struct.pack(">III", 3, len(value), self.offsets[name]))
        self.structure.extend(value)
        self.structure.extend(padding(len(value), 4))

    def blob(self):
        self.structure.extend(struct.pack(">I", 9))
        reservations = bytes(16)
        off_struct = 40 + len(reservations)
        off_strings = off_struct + len(self.structure)
        total = off_strings + len(self.strings)
        header = struct.pack(
            ">10I", FDT_MAGIC, total, off_struct, off_strings, 40, 17, 16, 0,
            len(self.strings), len(self.structure),
        )
        return b"".join((header, reservations, self.structure, self.strings))


def make_fit(kernel, initramfs, dtb, timestamp):
    fit = Fdt()
    fit.begin("")
    fit.prop("description", "SM-T500 Debian")
    fit.prop("timestamp", timestamp)
    fit.prop("#address-cells", 1)
    fit.begin("images")
    images = (
        ("kernel-1", "Debian Linux", "kernel", "gzip", kernel),
        ("ramdisk-1", "Debian initramfs", "ramdisk", "none", initramfs),
        ("fdt-1", "sm6115-samsung-gta4l", "flat_dt", "none", dtb),
    )
    for name, description, image_type, compression, data in images:
        fit.begin(name)
        fit.prop("description", description)
        fit.prop("data", data)
        fit.prop("type", image_type)
        fit.prop("arch", "arm64")
        fit.prop("compression", compression)
        if image_type != "flat_dt":
            fit.prop("os", "linux")
        if image_type == "kernel":
            fit.prop("load", LINUX_ADDR)
            fit.prop("entry", LINUX_ADDR)
        fit.begin("hash-1")
        fit.prop("algo", "sha256")
        fit.prop("value", hashlib.sha256(data).digest())
        fit.end()
        fit.end()
    fit.end()
    fit.begin("configurations")
    fit.prop("default", "conf-1")
    fit.begin("conf-1")
    fit.prop("description", "Boot Debian on SM-T500")
    for prop, image in zip(("kernel", "ramdisk", "fdt"), images):
        fit.prop(prop, image[0])
    fit.end()
    fit.end()
    fit.end()
    blob = fit.blob()
    if check_fdt(blob, "FIT") != len(blob):
        raise ValueError("FIT header size does not match payload")
    return blob


def boot_header(uboot, fit, uboot_dtb, cmdline):
    if b"\0" in cmdline or len(cmdline) > 1535:
        raise ValueError("command line must have no NULs and fit in 1535 ASCII bytes")
    header = bytearray(PAGE_SIZE)
    header[:8] = b"ANDROID!"
    struct.pack_into(
        "<10I", header, 8, len(uboot), KERNEL_ADDR, len(fit), RAMDISK_ADDR,
        0, 0, TAGS_ADDR, PAGE_SIZE, 2, 0,
    )
    header[64:64 + min(len(cmdline), 512)] = cmdline[:512]
    header[608:608 + len(cmdline[512:])] = cmdline[512:]
    image_id = hashlib.sha1()
    for section in (uboot, fit, b"", b"", uboot_dtb):
        image_id.update(section)
        image_id.update(struct.pack("<I", len(section)))
    header[576:596] = image_id.digest()
    struct.pack_into("<IQIIQ", header, 1632, 0, 0, HEADER_SIZE, len(uboot_dtb), DTB_ADDR)
    return header


def read_payload(path):
    if not 0 < path.stat().st_size <= BOOT_LIMIT:
        raise ValueError(f"{path}: empty or larger than the boot partition")
    return path.read_bytes()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--kernel", type=Path, required=True, help="arm64 Linux Image.gz")
    parser.add_argument("--initramfs", type=Path, required=True, help="Debian initrd.img")
    parser.add_argument("--dtb", type=Path, required=True, help="Linux DTB")
    parser.add_argument("--uboot", type=Path, required=True, help="u-boot-nodtb.bin.gz")
    parser.add_argument("--uboot-dtb", type=Path, required=True, help="U-Boot DTB")
    parser.add_argument("--cmdline", default=DEFAULT_CMDLINE)
    parser.add_argument("--out", type=Path, required=True, help="output Android boot.img")
    parser.add_argument("--odin-tar", type=Path, help="optional Odin AP USTAR archive")
    args = parser.parse_args()
    try:
        inputs = (args.kernel, args.initramfs, args.dtb, args.uboot, args.uboot_dtb)
        outputs = (args.out, args.odin_tar) if args.odin_tar is not None else (args.out,)
        for output, others in zip(outputs, (inputs, (*inputs, args.out))):
            if any(output.resolve() == p.resolve() or
                   (output.exists() and p.exists() and output.samefile(p)) for p in others):
                raise ValueError(f"output overlaps another path: {output}")
        if sum(path.stat().st_size for path in inputs) + PAGE_SIZE > BOOT_LIMIT:
            raise ValueError(f"input payloads exceed the {BOOT_LIMIT:,}-byte boot partition")
        kernel, initramfs, dtb, uboot, uboot_dtb = map(read_payload, inputs)
        if kernel[:2] != b"\x1f\x8b" or gzip.decompress(kernel)[56:60] != b"ARM\x64":
            raise ValueError("kernel must be a gzip-compressed arm64 Image")
        if uboot[:2] != b"\x1f\x8b" or not gzip.decompress(uboot):
            raise ValueError("U-Boot must be a nonempty gzip-compressed binary")
        check_fdt(dtb, "Linux DTB")
        check_fdt(uboot_dtb, "U-Boot DTB")
        timestamp = int(os.environ.get("SOURCE_DATE_EPOCH", time.time()))
        fit = make_fit(kernel, initramfs, dtb, timestamp)
        cmdline = args.cmdline.encode("ascii")
        header = boot_header(uboot, fit, uboot_dtb, cmdline)
        sections = (uboot, fit, uboot_dtb)
        size = len(header) + sum(len(blob) + (-len(blob) % PAGE_SIZE) for blob in sections)
        if size > BOOT_LIMIT:
            raise ValueError(f"boot image needs {size:,} bytes, limit is {BOOT_LIMIT:,}")

        with args.out.open("wb") as image:
            image.write(header)
            for blob in sections:
                image.write(blob)
                image.write(padding(len(blob), PAGE_SIZE))
        print(f"{args.out}: {size:,} bytes ({len(fit):,}-byte FIT)")
        if args.odin_tar is not None:
            with tarfile.open(args.odin_tar, "w", format=tarfile.USTAR_FORMAT) as archive:
                info = tarfile.TarInfo("boot.img")
                info.size, info.mode, info.mtime = size, 0o644, timestamp
                with args.out.open("rb") as image:
                    archive.addfile(info, image)
            print(f"{args.odin_tar}: USTAR archive with boot.img")
    except (OSError, ValueError, EOFError, zlib.error, struct.error) as error:
        parser.exit(1, f"{parser.prog}: {error}\n")


if __name__ == "__main__":
    main()
