#!/usr/bin/env python3
"""Point Skyward's own update check at this fork, and stamp its version.

The upstream binary takes the address of its release feed and its own version
from constants fixed when it was built: the feed is kirklin/skyward on GitHub
and the version is whatever the upstream Cargo.toml said. Neither can be set
from device.toml, so this rewrites the two strings in the binary and moves
every reference to them.

The new strings go after the last loadable segment, which is stretched to
cover them; nothing that was in the file before is overwritten. Every address
the patch touches is checked against the upstream build first, so a different
build stops here instead of yielding an image that fails to start.

    python scripts/patch-skyward.py --binary build/skyward-recovery \
        --version 0.5.1-r1 [--out build/skyward-recovery-patched]
"""
import argparse
import struct
import sys

REPO_URL = "https://api.github.com/repos/youyucloud/Skyward-For-malbec/releases/latest"
UPSTREAM_URL = "https://api.github.com/repos/kirklin/skyward/releases/latest"

# Text section: virtual address and file offset differ by this much.
TEXT_VA, TEXT_OFF = 0x412F00, 0x40EF00

# (address of the adrp, address the pair must already point at) for the release feed.
URL_SITES = ((0x4231E4, 0x4FB75), (0x5C8724, 0x1BFAF5))
URL_LENGTHS = (0x423200, 0x5C8730)
URL_FAT_POINTER = 0x9E5E30

# The same for the build's version, which upstream leaves at 0.5.1.
VERSION_SITES = ((0x422F50, 0x4FBD3), (0x42302C, 0x4FBD3), (0x42B9E4, 0x4FBD3), (0x46B064, 0x4FBD3))
VERSION_LENGTHS = (0x422F60, 0x42303C, 0x42B9FC, 0x46B06C)
VERSION_FAT_POINTER = 0x98AE28
UPSTREAM_VERSION = "0.5.1"

MOVZ_5 = 0x528000A4  # movz w4, #5, the three sites that pass it in w4
MOVZ_5_W1 = 0x528000A1  # movz w1, #5


def va2off(va):
    return TEXT_OFF + (va - TEXT_VA)


def dec_adrp(word, pc):
    immlo = (word >> 29) & 3
    immhi = (word >> 5) & 0x7FFFF
    imm = (immhi << 2) | immlo
    if imm & (1 << 20):
        imm -= 1 << 21
    return word & 0x1F, (pc & ~0xFFF) + (imm << 12)


def enc_adrp(rd, pc, target):
    imm = ((target & ~0xFFF) - (pc & ~0xFFF)) >> 12
    if not -0x100000 <= imm < 0x100000:
        sys.exit("the target is out of an adrp's reach")
    imm &= 0x1FFFFF
    return 0x90000000 | ((imm & 3) << 29) | (((imm >> 2) & 0x7FFFF) << 5) | rd


def enc_add(rd, rn, imm12):
    return 0x91000000 | (imm12 << 10) | (rn << 5) | rd


def movz(rd, value):
    return 0x52800000 | (value << 5) | rd


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--binary", required=True)
    ap.add_argument("--version", required=True, help="the version this build reports, such as 0.5.1-r1")
    ap.add_argument("--out", help="where to write the patched binary; the input is patched in place without it")
    args = ap.parse_args()

    data = bytearray(open(args.binary, "rb").read())
    version = args.version.encode()
    if not version or len(version) > 4095:
        sys.exit("the version has to fit in one instruction's immediate")

    def u32(off):
        return struct.unpack_from("<I", data, off)[0]

    def u64(off):
        return struct.unpack_from("<Q", data, off)[0]

    def w32(off, value):
        struct.pack_into("<I", data, off, value)

    # The segment the new strings live in: the last one the loader maps.
    e_phoff = struct.unpack_from("<Q", data, 0x20)[0]
    e_phentsize = struct.unpack_from("<H", data, 0x36)[0]
    last = e_phoff + 5 * e_phentsize
    p_offset = struct.unpack_from("<Q", data, last + 8)[0]
    p_vaddr = struct.unpack_from("<Q", data, last + 16)[0]
    p_filesz = struct.unpack_from("<Q", data, last + 32)[0]
    p_memsz = struct.unpack_from("<Q", data, last + 40)[0]

    def place(blob):
        off = len(data)
        va = p_vaddr + (off - p_offset)
        data.extend(blob)
        return off, va

    def repoint(sites, new_va):
        for pc, old_va in sites:
            off = va2off(pc)
            w1, w2 = u32(off), u32(off + 4)
            rd1, page = dec_adrp(w1, pc)
            rd2, rn, imm12 = w2 & 0x1F, (w2 >> 5) & 0x1F, (w2 >> 10) & 0xFFF
            if rd1 != rd2 or rd1 != rn:
                sys.exit("the instruction pair at %#x is not the one this patch knows" % pc)
            if page + imm12 != old_va:
                sys.exit("%#x points at %#x, not %#x: not the upstream build" % (pc, page + imm12, old_va))
            if enc_adrp(rd1, pc, old_va) != w1 or enc_add(rd1, rn, old_va & 0xFFF) != w2:
                sys.exit("the encoder does not reproduce %#x: refusing to guess" % pc)
            struct.pack_into("<II", data, off, enc_adrp(rd1, pc, new_va), enc_add(rd1, rn, new_va & 0xFFF))

    def relength(addresses):
        for va in addresses:
            off = va2off(va)
            if u32(off) not in (MOVZ_5, MOVZ_5_W1):
                sys.exit("%#x does not carry the length this patch knows" % va)
            w32(off, movz(u32(off) & 0x1F, len(version)))

    # The string the release feed is read from.
    url_off, url_va = place(REPO_URL.encode())
    repoint(URL_SITES, url_va)
    for pc in URL_LENGTHS:
        off = va2off(pc)
        w32(off, movz(u32(off) & 0x1F, len(REPO_URL.encode())))
    ptr, ln = struct.unpack_from("<QQ", data, URL_FAT_POINTER)
    if (ptr, ln) != (0x1BFAF5, len(UPSTREAM_URL)):
        sys.exit("the release feed's pointer is not the upstream one")
    struct.pack_into("<QQ", data, URL_FAT_POINTER, url_va, len(REPO_URL.encode()))

    # The version this build is; newer releases compare against it.
    ver_off, ver_va = place(version)
    repoint(VERSION_SITES, ver_va)
    relength(VERSION_LENGTHS)
    ptr, ln = struct.unpack_from("<QQ", data, VERSION_FAT_POINTER)
    if (ptr, ln) != (0x4FBD3, len(UPSTREAM_VERSION)):
        sys.exit("the version's pointer is not the upstream one")
    struct.pack_into("<QQ", data, VERSION_FAT_POINTER, ver_va, len(version))

    new_filesz = (len(data) - p_offset + 7) & ~7
    if new_filesz > p_memsz:
        sys.exit("the segment has no room left for the new strings")
    struct.pack_into("<Q", data, last + 32, new_filesz)

    out = args.out or args.binary
    open(out, "wb").write(data)
    print("%s: feed %s, version %s" % (out, REPO_URL, args.version))


if __name__ == "__main__":
    main()
