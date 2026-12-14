#!/usr/bin/env bash
# The system half of cleanup.sh, run as root through pkexec:
#
#   cleanup-root.sh <keep> [pacman] [debug] [coredumps]
#
# pacman: keeps the last <keep> versions of each package in the pacman cache
# and drops every version of uninstalled ones. debug: uninstalls the debug
# symbol packages makepkg built (pkgtype=debug) that nothing else needs; the
# names are worked out here, never taken from the caller. coredumps: deletes
# systemd's saved crash dumps. Nothing else is accepted. Exits 1 if something
# failed, 3 if a pacman item was skipped because pacman is running.

set -u
cd / || exit 1

keep=${1:-}
if ! [[ $keep =~ ^[0-9]$ ]]; then
    echo "usage: cleanup-root.sh <keep 0-9> [pacman] [debug] [coredumps]" >&2
    exit 2
fi
shift

failed=0
skipped=0
for item in "$@"; do
    case $item in
        pacman)
            # A running pacman's partial downloads are in the cache. Checked
            # again here, as the password prompt can take a while.
            if [ -e /var/lib/pacman/db.lck ]; then
                echo "cleanup-root.sh: pacman is running, skipped its cache" >&2
                skipped=1
                continue
            fi
            paccache -rqk "$keep" || failed=1
            paccache -rquk0 || failed=1
            ;;
        debug)
            if [ -e /var/lib/pacman/db.lck ]; then
                echo "cleanup-root.sh: pacman is running, skipped the debug packages" >&2
                skipped=1
                continue
            fi
            mapfile -t pkgs < <(pacman -Qtt | while read -r name ver; do
                [[ $name == *-debug ]] && grep -qx 'pkgtype=debug' "/var/lib/pacman/local/$name-$ver/desc" 2>/dev/null && echo "$name"
            done)
            if [ ${#pkgs[@]} -gt 0 ]; then
                pacman -Rns --noconfirm -- "${pkgs[@]}" >/dev/null || failed=1
            fi
            ;;
        coredumps)
            find /var/lib/systemd/coredump -mindepth 1 -maxdepth 1 -name 'core.*' -delete || failed=1
            ;;
        *)
            echo "cleanup-root.sh: unknown item $item" >&2
            exit 2
            ;;
    esac
done

[ $failed -eq 1 ] && exit 1
[ $skipped -eq 1 ] && exit 3
exit 0
