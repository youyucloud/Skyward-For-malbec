#!/usr/bin/env python3
"""Point Skyward's own update check at this fork, and stamp its version.

The upstream binary takes the address of its release feed and its own version
from constants fixed when it was built: the feed is kirklin/skyward on GitHub
and the version is whatever the upstream Cargo.toml said. Neither can be set
from device.toml, so this rewrites the two strings in the binary and moves
every reference to them.

Both strings go into the 384 bytes of padding the linker left between
.rela.plt and .rodata, which are already mapped by the first loadable
segment. Nothing has to move, and no program header changes: stretching a
segment instead would put the file's own ELF metadata (the section header
table sits in the same page) behind .bss, and every zero-initialised global
would come up garbage. Every address the patch touches is checked against
the upstream build first, so a different build stops here rather than
yielding an image that aborts on start.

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

# Empty space between .rela.plt and .rodata, in the first loadable segment,
# where the file offset equals the virtual address.
URL_AT = 0x5E80
VERSION_AT = 0x5ED0
PADDING_END = 0x6000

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
    url = REPO_URL.encode()
    version = args.version.encode()
    if not version or len(version) > 4095:
        sys.exit("the version has to fit in one instruction's immediate")
    if VERSION_AT + len(version) > PADDING_END or URL_AT + len(url) > VERSION_AT:
        sys.exit("the strings no longer fit in the padding")

    def u32(off):
        return struct.unpack_from("<I", data, off)[0]

    def place(at, blob):
        if any(data[at:at + len(blob)]):
            sys.exit("the padding at %#x is not empty" % at)
        data[at:at + len(blob)] = blob
        return at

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

    def relength(addresses, old_length, new_length):
        for va in addresses:
            off = va2off(va)
            word = u32(off)
            if (word & 0x7F800000) != 0x52800000:
                sys.exit("%#x does not carry a movz" % va)
            if ((word >> 5) & 0xFFFF) != old_length:
                sys.exit("%#x carries %d, not %d" % (va, (word >> 5) & 0xFFFF, old_length))
            struct.pack_into("<I", data, off, movz(word & 0x1F, new_length))

    # The string the release feed is read from.
    url_va = place(URL_AT, url)
    repoint(URL_SITES, url_va)
    relength(URL_LENGTHS, len(UPSTREAM_URL), len(url))
    if struct.unpack_from("<QQ", data, URL_FAT_POINTER) != (0x1BFAF5, len(UPSTREAM_URL)):
        sys.exit("the release feed's pointer is not the upstream one")
    struct.pack_into("<QQ", data, URL_FAT_POINTER, url_va, len(url))

    # The version this build is; newer releases compare against it.
    ver_va = place(VERSION_AT, version)
    repoint(VERSION_SITES, ver_va)
    relength(VERSION_LENGTHS, len(UPSTREAM_VERSION), len(version))
    if struct.unpack_from("<QQ", data, VERSION_FAT_POINTER) != (0x4FBD3, len(UPSTREAM_VERSION)):
        sys.exit("the version's pointer is not the upstream one")
    struct.pack_into("<QQ", data, VERSION_FAT_POINTER, ver_va, len(version))

    out = args.out or args.binary
    open(out, "wb").write(data)
    print("%s: feed %s, version %s" % (out, REPO_URL, args.version))


if __name__ == "__main__":
    main()
