import os


def uid():
    """None on native Windows; scripts/check-hooks.py fails on os.getuid outside this file and hooks/_devos.py."""
    getuid = getattr(os, "getuid", None)
    return getuid() if getuid else None
