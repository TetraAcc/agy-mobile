"""Launch a Windows shell process in the current ConPTY with a standard-user token.

Used when the Node Agent itself runs elevated (`-Elevated`) so default remote
terminals still run at Medium Integrity unless an admin explicitly requests an
elevated terminal.
"""

from __future__ import annotations

import ctypes
import subprocess
import sys
from ctypes import wintypes

_SAFER_SCOPEID_USER = 2
_SAFER_LEVELID_NORMALUSER = 0x20000
_SAFER_LEVEL_OPEN = 1
_INFINITE = 0xFFFFFFFF


class _STARTUPINFOW(ctypes.Structure):
    _fields_ = [
        ("cb", wintypes.DWORD),
        ("lpReserved", wintypes.LPWSTR),
        ("lpDesktop", wintypes.LPWSTR),
        ("lpTitle", wintypes.LPWSTR),
        ("dwX", wintypes.DWORD),
        ("dwY", wintypes.DWORD),
        ("dwXSize", wintypes.DWORD),
        ("dwYSize", wintypes.DWORD),
        ("dwXCountChars", wintypes.DWORD),
        ("dwYCountChars", wintypes.DWORD),
        ("dwFillAttribute", wintypes.DWORD),
        ("dwFlags", wintypes.DWORD),
        ("wShowWindow", wintypes.WORD),
        ("cbReserved2", wintypes.WORD),
        ("lpReserved2", ctypes.c_void_p),
        ("hStdInput", wintypes.HANDLE),
        ("hStdOutput", wintypes.HANDLE),
        ("hStdError", wintypes.HANDLE),
    ]


class _PROCESS_INFORMATION(ctypes.Structure):
    _fields_ = [
        ("hProcess", wintypes.HANDLE),
        ("hThread", wintypes.HANDLE),
        ("dwProcessId", wintypes.DWORD),
        ("dwThreadId", wintypes.DWORD),
    ]


def run_restricted(argv: list[str]) -> int:
    if sys.platform != "win32":
        return subprocess.call(argv)

    advapi32 = ctypes.WinDLL("advapi32", use_last_error=True)
    kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)

    h_level = wintypes.HANDLE()
    if not advapi32.SaferCreateLevel(
        _SAFER_SCOPEID_USER,
        _SAFER_LEVELID_NORMALUSER,
        _SAFER_LEVEL_OPEN,
        ctypes.byref(h_level),
        None,
    ):
        raise ctypes.WinError(ctypes.get_last_error())

    h_token = wintypes.HANDLE()
    try:
        if not advapi32.SaferComputeTokenFromLevel(
            h_level,
            None,
            ctypes.byref(h_token),
            0,
            None,
        ):
            raise ctypes.WinError(ctypes.get_last_error())
    finally:
        advapi32.SaferCloseLevel(h_level)

    si = _STARTUPINFOW()
    si.cb = ctypes.sizeof(si)
    pi = _PROCESS_INFORMATION()
    cmdline = subprocess.list2cmdline(argv)
    cmd_buf = ctypes.create_unicode_buffer(cmdline)

    try:
        if not advapi32.CreateProcessAsUserW(
            h_token,
            None,
            cmd_buf,
            None,
            None,
            True,
            0,
            None,
            None,
            ctypes.byref(si),
            ctypes.byref(pi),
        ):
            raise ctypes.WinError(ctypes.get_last_error())
        kernel32.WaitForSingleObject(pi.hProcess, _INFINITE)
        exit_code = wintypes.DWORD(0)
        kernel32.GetExitCodeProcess(pi.hProcess, ctypes.byref(exit_code))
        return int(exit_code.value)
    finally:
        if pi.hProcess:
            kernel32.CloseHandle(pi.hProcess)
        if pi.hThread:
            kernel32.CloseHandle(pi.hThread)
        if h_token:
            kernel32.CloseHandle(h_token)


def main(argv: list[str] | None = None) -> int:
    args = list(sys.argv[1:] if argv is None else argv)
    if not args:
        args = ["powershell.exe", "-NoLogo"]
    return run_restricted(args)


if __name__ == "__main__":
    raise SystemExit(main())
