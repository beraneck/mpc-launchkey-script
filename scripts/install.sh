#!/bin/sh
# Copy the script to the MPC over SSH (developer mode).
# Usage: scripts/install.sh <mpc-address>
set -eu

mpc=${1:?usage: $0 <mpc-address>}
dest="/sdcard/MPC Documents/Devices/Novation"
src=$(dirname "$0")/../Novation

ssh "root@$mpc" "mkdir -p '$dest'"
# scp fails on the space in the path
for f in launchkeyMk4.ini launchkeyMk4.lua; do
    ssh "root@$mpc" "cat > '$dest/$f'" < "$src/$f"
done

if ssh "root@$mpc" 'systemctl is-active --quiet lkbridge'; then
    echo "Warning: the lkbridge service is running and also drives the Launchkey DAW port."
fi
echo "Installed in $dest. Turn Unverified Controller Scripts off and on to reload."
