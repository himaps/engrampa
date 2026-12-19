#!/usr/bin/env python3
"""Patch the .qtmetadata section of the BambooZIP peony plugin .so (pure stdlib).

IO convention (no file paths at all, to stay a pure data filter):
    python3 patch-qtmetadata.py <version> < plugin.so > plugin.so.patched
    - stdin  : the unpatched .so
    - stdout : the patched .so (original bytes if nothing to do - idempotent)
    - argv[1]: the plugin version string; must be "3.2.2" (see below)

Why: the host peony plugin-manager does MetaData.value("version") != VERSION
-> continue (GFB-020). Our build container's Qt 5.12 moc emits a .qtmetadata
section WITHOUT any version pair (it silently drops the Q_PLUGIN_METADATA FILE
argument and does not serialize Q_CLASSINFO), so the plugin is silently
skipped on the host.

The official Kylin peony plugins (peony-extensions 3.2.2+1009) DO carry the
pair. Byte comparison of their .qtmetadata vs ours (both dumped from real
debs) shows the pair block sitting right before the trailing 0xff:

    official: ... [class] 04 a1 67 "version" 65 "3.2.2" ff
    ours    : ... [class] ff

This filter inserts that exact 18-byte block (a byte clone of the official
sample - the layout the host parser demonstrably accepts) before the
terminator, growing the section by 18 bytes. The growth is done by a full
ELF shift (section data after the insertion point, the section header
table, program headers, .symtab st_value and relocation r_offset all move
by +18); no external tools needed.

The control bytes (04 a1 67 / 65) were reverse-read from the official
libpeony-menu-plugin-mate-terminal.so and are valid ONLY for key "version"
(7 chars) with a 5-char value such as "3.2.2". If the target host version
ever needs a differently-sized value, re-derive the block from a fresh
official sample first.
"""
import struct
import sys


# byte clone of the official plugin's pair block: key "version", value "3.2.2"
PAIR_BLOCK = bytes.fromhex("04a167") + b"version" + bytes.fromhex("65") + b"3.2.2"


def log(msg):
    print(f"[patch-qtmetadata] {msg}", file=sys.stderr)


def fail(msg):
    log(f"ERROR: {msg}")
    sys.exit(1)


def parse(so: bytes):
    """Return (e_phoff, e_phentsize, e_phnum, e_shoff, e_shentsize, e_shnum,
    e_shstrndx, shdrs, section names, shstrtab bytes)."""
    if so[:4] != b"\x7fELF" or so[4] != 2:
        fail("unsupported ELF (need 64-bit little-endian)")
    (e_type, e_machine, e_version, _e_entry, e_phoff, e_shoff, _e_flags,
     _e_ehsize, e_phentsize, e_phnum, _e_shentsize_x, _e_shnum_x,
     _e_shstrndx_raw) = \
        struct.unpack_from("<HHIQQQIHHHHHH", so, 0x10)
    e_shentsize = struct.unpack_from("<H", so, 0x3A)[0]
    e_shnum = struct.unpack_from("<H", so, 0x3C)[0]
    e_shstrndx = struct.unpack_from("<H", so, 0x3E)[0]
    shdrs = [struct.unpack_from("<IIQQQQIIQQ", so, e_shoff + i * e_shentsize)
             for i in range(e_shnum)]
    tab = so[shdrs[e_shstrndx][4]:shdrs[e_shstrndx][4] + shdrs[e_shstrndx][5]]
    names = []
    for sh in shdrs:
        end = tab.find(b"\x00", sh[0])
        names.append(tab[sh[0]:end if end != -1 else len(tab)].decode(errors="replace"))
    return (e_phoff, e_phentsize, e_phnum, e_shoff, e_shentsize, e_shnum,
            e_shstrndx, shdrs, names, tab)


def find_qtmetadata(names):
    for i, n in enumerate(names):
        if n == ".qtmetadata":
            return i
    return -1


def main():
    if len(sys.argv) != 2:
        fail(f"usage: {sys.argv[0]} <version> < plugin.so > patched.so")
    ver = sys.argv[1]
    if ver != "3.2.2":
        fail(f"version {ver!r}: the PAIR_BLOCK control bytes are only derived "
             f"for \"3.2.2\" (5-char value). Re-derive from a fresh official sample.")

    data = bytearray(sys.stdin.buffer.read())
    if not data:
        fail("empty stdin")

    (phoff, phentsize, phnum, shoff, shentsize, shnum, shstrndx,
     shdrs, names, _tab) = parse(bytes(data))
    qm = find_qtmetadata(names)
    if qm < 0:
        fail(".qtmetadata section missing - moc did not emit plugin metadata")
    sh_off, sh_size = shdrs[qm][4], shdrs[qm][5]
    content = bytes(data[sh_off:sh_off + sh_size])

    if ver.encode() in content:
        log(f"version {ver!r} already embedded - no-op, passing original through")
        sys.stdout.buffer.write(bytes(data))
        return
    if not content.endswith(b"\xff"):
        fail(f"unexpected .qtmetadata tail {content[-4:]!r} - expected 0xff terminator")

    new_content = content[:-1] + PAIR_BLOCK + b"\xff"
    delta = len(new_content) - len(content)
    sec_end = sh_off + sh_size

    # ---- 1. shift bytes: [sec_end, end) -> +delta; splice new section bytes
    out = bytearray(data[:sh_off] + new_content + data[sec_end:])

    # ---- 2. program headers (in the unchanged prefix)
    for i in range(phnum):
        p_type, p_flags, p_offset, p_vaddr, p_paddr, p_filesz, p_memsz, p_align = \
            struct.unpack_from("<2IQQQQQQ", out, phoff + i * phentsize)
        new_off = p_offset + delta if p_offset >= sec_end else p_offset
        new_filesz = p_filesz + delta if (p_offset < sec_end and p_offset + p_filesz >= sec_end) else p_filesz
        new_memsz = p_memsz + delta if (p_offset < sec_end and p_offset + p_memsz >= sec_end) else p_memsz
        struct.pack_into("<2IQQQQQQ", out, phoff + i * phentsize,
                         p_type, p_flags, new_off, p_vaddr, p_paddr,
                         new_filesz, new_memsz, p_align)

    # ---- 3. section headers (table itself shifted by delta; sh_offset per rule)
    # Elf64_Shdr layout: sh_name(I,0) sh_type(I,4) sh_flags(Q,8) sh_addr(Q,16)
    #                    sh_offset(Q,24) sh_size(Q,32) sh_link(I,40) sh_info(I,48)
    #                    sh_addralign(Q,56) sh_entsize(Q,64)
    new_shoff = shoff + delta
    struct.pack_into("<Q", out, 0x28, new_shoff)          # e_shoff
    for i in range(shnum):
        sh = shdrs[i]
        off = new_shoff + i * shentsize
        sh_offset = sh[4] + delta if sh[4] >= sec_end else sh[4]
        sh_size_new = sh[5] + delta if i == qm else sh[5]
        struct.pack_into("<Q", out, off + 24, sh_offset)
        struct.pack_into("<Q", out, off + 32, sh_size_new)

    # ---- 4. .symtab st_value for symbols pointing into the shifted region
    sym = next((i for i, n in enumerate(names) if n == ".symtab"), -1)
    if sym >= 0:
        so_off = shdrs[sym][4] + delta
        so_size = shdrs[sym][5]
        ssz = shdrs[sym][9]
        for j in range(so_size // ssz):
            _st_name, _st_info, _st_other, _st_shndx, st_value, _st_size = \
                struct.unpack_from("<IBBHQQ", out, so_off + j * ssz)
            if st_value and st_value >= sec_end:
                struct.pack_into("<Q", out, so_off + j * ssz + 0x8, st_value + delta)

    # ---- 5. relocations r_offset into the shifted region
    for i, n in enumerate(names):
        if n not in (".rela.dyn", ".rela.plt", ".rela.textrel"):
            continue
        r_off = shdrs[i][4] + delta
        r_size = shdrs[i][5]
        for j in range(r_size // 24):
            r_offset, _r_info = struct.unpack_from("<QQ", out, r_off + j * 24)
            if r_offset >= sec_end:
                struct.pack_into("<Q", out, r_off + j * 24, r_offset + delta)

    # ---- verify by re-parsing the output bytes
    _phoff, _pe, _pn, _shoff, _se, _sn, _sx, pshdrs, pnames, _ptab = parse(bytes(out))
    pqm = find_qtmetadata(pnames)
    if pqm < 0:
        fail("verification: .qtmetadata vanished after patch")
    g_off, g_size = pshdrs[pqm][4], pshdrs[pqm][5]
    got = out[g_off:g_off + g_size]
    if got != new_content:
        fail(f"verification failed: section {len(got)}B != expected {len(new_content)}B")

    sys.stdout.buffer.write(bytes(out))
    log(f"patched: .qtmetadata now {len(got)}B (pair block + 0xff terminator, version {ver!r})")


if __name__ == "__main__":
    main()
