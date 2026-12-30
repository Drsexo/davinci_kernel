#!/bin/bash
echo "- Setting up additional goodies..."

# Clone goodies repository
git clone https://github.com/JackA1ltman/NonGKI_Kernel_Build_2nd.git scripts/goodies/assets &> /dev/null

# KernelSU
if [ "${KERNELSU:-true}" = "true" ]; then
    chmod +x scripts/goodies/kernelsu.sh
    source scripts/goodies/kernelsu.sh
else
    echo "-- KernelSU skipped (KERNELSU=false)"
fi

# Baseband Guard
if [ "${BASEBAND:-true}" = "true" ]; then
    chmod +x scripts/goodies/baseband.sh
    source scripts/goodies/baseband.sh
else
    echo "-- Baseband Guard skipped (BASEBAND=false)"
fi

# NoMount
if [ "${NOMOUNT:-true}" = "true" ]; then
    chmod +x scripts/goodies/nomount.sh
    source scripts/goodies/nomount.sh
else
    echo "-- NoMount skipped (NOMOUNT=false)"
fi

# Droidspaces
if [ "${DROIDSPACES:-true}" = "true" ]; then
    chmod +x scripts/goodies/droidspaces.sh
    source scripts/goodies/droidspaces.sh
else
    echo "-- Droidspaces skipped (DROIDSPACES=false)"
fi

# ReKernel
if [ "${REKERNEL:-true}" = "true" ]; then
    chmod +x scripts/goodies/rekernel.sh
    source scripts/goodies/rekernel.sh
else
    echo "-- ReKernel skipped (REKERNEL=false)"
fi

# Misc
if [ "${MISC:-true}" = "true" ]; then
    chmod +x scripts/goodies/misc.sh
    source scripts/goodies/misc.sh
else
    echo "-- Misc goodies skipped (MISC=false)"
fi
