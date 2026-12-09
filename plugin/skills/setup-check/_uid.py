import os


def uid():
    """This user's id; None on a platform without one (native Windows). The one place a skill script reads it, as
    hooks/_devos.py uid() does for the hooks; scripts/check-hooks.py fails on os.getuid anywhere else."""
    getuid = getattr(os, "getuid", None)
    return getuid() if getuid else None
