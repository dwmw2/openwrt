#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Wrap a firmware payload in a NETGEAR .chk header.

The header layout matches the vendor "packet4" tool used for the
NETGEAR (Foxconn) xRX500 boards such as the D7000v2: a 60-byte
big-endian header whose board id field is NUL-padded to 20 bytes and
whose reserved field encodes the region and a seven-component version
number. mkchkimg writes a shorter, unpadded header with filler bytes
in the version field; the vendor updater displays and compares the
version, so this script reproduces the vendor layout exactly.
"""
import argparse
import struct
import sys

MAGIC = 0x2A23245E
BOARD_ID_LEN = 20


def ngr_checksum(data):
    c0 = c1 = 0
    for b in data:
        c0 += b
        c1 += c0
    b_ = (c0 & 0xFFFF) + ((c0 >> 16) & 0xFFFF)
    c0 = ((b_ >> 16) + b_) & 0xFFFF
    b_ = (c1 & 0xFFFF) + ((c1 >> 16) & 0xFFFF)
    c1 = ((b_ >> 16) + b_) & 0xFFFF
    return ((c1 << 16) | c0) & 0xFFFFFFFF


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--board-id", required=True)
    p.add_argument("--region", type=int, default=1)
    p.add_argument("--version", required=True,
                   help="firmware version, e.g. 1.0.0.99_1.0.1")
    p.add_argument("--input", required=True)
    p.add_argument("--output", required=True)
    args = p.parse_args()

    board = args.board_id.encode()
    if len(board) > BOARD_ID_LEN:
        sys.exit(f"board id longer than {BOARD_ID_LEN} bytes")
    board = board.ljust(BOARD_ID_LEN, b"\x00")

    ver = [int(x) for x in args.version.replace("_", ".").split(".")]
    if len(ver) != 7 or not all(0 <= x <= 255 for x in ver):
        sys.exit("version must be seven numbers 0-255, e.g. 1.0.0.99_1.0.1")
    reserved = bytes([args.region] + ver)

    hdr_len = 40 + BOARD_ID_LEN
    with open(args.input, "rb") as f:
        payload = f.read()
    kc = ngr_checksum(payload)

    def header(hc):
        return struct.pack(">II8sIIIIII", MAGIC, hdr_len, reserved,
                           kc, 0, len(payload), 0, kc, hc) + board

    hc = ngr_checksum(header(0))
    with open(args.output, "wb") as f:
        f.write(header(hc) + payload)


if __name__ == "__main__":
    main()
