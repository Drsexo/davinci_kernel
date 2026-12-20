#!/bin/bash

# Lineage_Hide procfs scrub, applied with the upstream script.

LINEAGE_HIDE_REF="${LINEAGE_HIDE_REF:-main}"

lh_die() { echo "-- Fatal: $*"; exit 1; }

cd "${KERNEL_DIR:-.}" || lh_die "could not enter the kernel root"

echo "-- Setting up Lineage_Hide kernel patches..."
LINEAGE_HIDE_RAW="https://raw.githubusercontent.com/3515615107/Lineage_Hide/${LINEAGE_HIDE_REF}/scripts/kernel_patch/add_sus_lineage_hide.sh"
curl -sL --fail --retry 3 "$LINEAGE_HIDE_RAW" -o /tmp/lineage_hide_patch.sh \
    || lh_die "could not fetch add_sus_lineage_hide.sh from Lineage_Hide ${LINEAGE_HIDE_REF}"

bash /tmp/lineage_hide_patch.sh "$PWD" || lh_die "Lineage_Hide add_sus_lineage_hide.sh failed"
rm -f /tmp/lineage_hide_patch.sh
