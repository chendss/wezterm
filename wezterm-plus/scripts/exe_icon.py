"""Copy the first icon group of a Windows executable into an .ico file."""

from __future__ import annotations

import ctypes
import struct
from ctypes import wintypes
from pathlib import Path

RT_ICON = 3
RT_GROUP_ICON = 14
LOAD_LIBRARY_AS_DATAFILE = 0x2


def extract_icon(exe: Path, ico: Path) -> None:
    k32 = ctypes.WinDLL("kernel32", use_last_error=True)
    ptr = ctypes.c_void_p
    enum_proc = ctypes.WINFUNCTYPE(wintypes.BOOL, ptr, ptr, ptr, ptr)
    k32.LoadLibraryExW.restype = ptr
    k32.LoadLibraryExW.argtypes = [wintypes.LPCWSTR, ptr, wintypes.DWORD]
    k32.FreeLibrary.argtypes = [ptr]
    k32.EnumResourceNamesW.argtypes = [ptr, ptr, enum_proc, ptr]
    k32.FindResourceW.restype = ptr
    k32.FindResourceW.argtypes = [ptr, ptr, ptr]
    k32.LoadResource.restype = ptr
    k32.LoadResource.argtypes = [ptr, ptr]
    k32.LockResource.restype = ptr
    k32.LockResource.argtypes = [ptr]
    k32.SizeofResource.restype = wintypes.DWORD
    k32.SizeofResource.argtypes = [ptr, ptr]

    module = k32.LoadLibraryExW(str(exe), None, LOAD_LIBRARY_AS_DATAFILE)
    if not module:
        raise ctypes.WinError(ctypes.get_last_error())

    def resource(name, kind) -> bytes:
        info = k32.FindResourceW(module, name, kind)
        if not info:
            raise ctypes.WinError(ctypes.get_last_error())
        data = k32.LockResource(k32.LoadResource(module, info))
        return ctypes.string_at(data, k32.SizeofResource(module, info))

    groups = []

    def first(_module, _kind, name, _param):
        groups.append(resource(name, RT_GROUP_ICON))
        return False

    try:
        k32.EnumResourceNamesW(module, RT_GROUP_ICON, enum_proc(first), None)
        if not groups:
            raise ValueError(f"{exe} has no icon")
        group = groups[0]
        count = struct.unpack_from("<H", group, 4)[0]
        directory = struct.pack("<HHH", 0, 1, count)
        images = b""
        offset = 6 + 16 * count
        for i in range(count):
            entry = group[6 + 14 * i : 20 + 14 * i]
            image = resource(struct.unpack_from("<H", entry, 12)[0], RT_ICON)
            directory += entry[:8] + struct.pack("<II", len(image), offset + len(images))
            images += image
    finally:
        k32.FreeLibrary(module)
    ico.write_bytes(directory + images)
