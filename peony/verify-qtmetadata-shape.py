#!/usr/bin/env python3
"""Structural gate for the patched peony plugin .qtmetadata (pure stdlib).

Usage:
    python3 verify-qtmetadata-shape.py < plugin.so

Reads the plugin .so from stdin and the official reference section
(ref-qtmetadata-official.bin, a 111-byte .qtmetadata dump of the stock
libpeony-menu-plugin-mate-terminal.so from peony-extensions_3.2.2+1009)
from the script's own directory. Asserts the GFB-020 invariants:

  1. framing (first 24 bytes: QTMETADATA magic + version/flags + header
     words + IID start) is byte-identical to the official sample;
  2. the tail 17 bytes (version pair block "04 a1 67" + "version" +
     "65" + "3.2.2" + 0xff terminator) are byte-identical to the
     official sample - i.e. our .so carries exactly the structure the
     host peony plugin-manager's .qtmetadata reader demonstrably
     accepts (the stock plugin loads on the host);
  3. our section is not a verbatim copy of the official one (the class
     name region differs - sanity against a wrong-pair patch).

Exit 0 = pass; 1 = fail (message on stderr).
"""
import os
import struct
import sys


def fail(msg):
    print(f"[verify-qtmetadata-shape] ERROR: {msg}", file=sys.stderr)
    sys.exit(1)


def qtmetadata_of(so: bytes) -> bytes:
    if so[:4] != b"\x7fELF" or so[4] != 2:
        fail("stdin is not a 64-bit little-endian ELF .so")
    e_shoff = struct.unpack_from("<Q", so, 0x28)[0]
    e_shentsize = struct.unpack_from("<H", so, 0x3A)[0]
    e_shnum = struct.unpack_from("<H", so, 0x3C)[0]
    e_shstrndx = struct.unpack_from("<H", so, 0x3E)[0]
    shdrs = [struct.unpack_from("<IIQQQQIIQQ", so, e_shoff + i * e_shentsize)
             for i in range(e_shnum)]
    tab = so[shdrs[e_shstrndx][4]:shdrs[e_shstrndx][4] + shdrs[e_shstrndx][5]]
    for sh in shdrs:
        end = tab.find(b"\x00", sh[0])
        name = tab[sh[0]:end if end != -1 else len(tab)].decode(errors="replace")
        if name == ".qtmetadata":
            return so[sh[4]:sh[4] + sh[5]]
    fail(".qtmetadata section missing from stdin .so")


def main():
    so = sys.stdin.buffer.read()
    if not so:
        fail("empty stdin")
    ours = qtmetadata_of(so)

    ref_path = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                           "ref-qtmetadata-official.bin")
    if not os.path.isfile(ref_path):
        fail(f"reference section not found next to this script: {ref_path}")
    with open(ref_path, "rb") as f:
        ref = f.read()
    if len(ref) < 24 + 17:
        fail(f"reference section too short ({len(ref)}B) - re-dump it")

    if ours[:24] != ref[:24]:
        fail("framing mismatch: our .qtmetadata header differs from the official sample "
             f"(ours {ours[:24].hex()} vs official {ref[:24].hex()})")
    if ours[-17:] != ref[-17:]:
        fail("version pair block mismatch: our tail differs from the official sample "
             f"(ours {ours[-17:].hex()} vs official {ref[-17:].hex()}) - "
             "the host plugin-manager would not see version 3.2.2")
    if ours == ref:
        fail("our section is a verbatim copy of the official one - "
             "the class-name region was lost (wrong plugin .so?)")

    print(f"[verify-qtmetadata-shape] OK: {len(ours)}B section, framing + "
          f"version-pair block byte-identical to official sample "
          f"(class name region ours-only, as expected)")


if __name__ == "__main__":
    main()
