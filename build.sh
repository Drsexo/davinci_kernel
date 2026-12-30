#!/bin/bash
echo "Nebula build script 2.1 - by drsexo"

# Validate input arguments
echo "- Validating input arguments..."
if [ $# -ne 2 ]; then
    echo ""
    echo "-- Usage: $0 [rom] [device]"
    echo "-- Example: $0 lineageos davinci"
    echo ""
    exit 1
fi

# Export arguments so sourced scripts can access them
echo "- Exporting input arguments..."
export ROM_IMPORT="$1"
export DEVICE_IMPORT="$2"

# Load the kernel source config (kernels/<rom>.conf)
echo "- Loading kernel source config: kernels/$ROM_IMPORT.conf..."
if [ ! -f "kernels/$ROM_IMPORT.conf" ]; then
    echo ""
    echo "-- Fatal: no kernel source config for '$ROM_IMPORT' (kernels/$ROM_IMPORT.conf not found)"
    echo "-- Available kernels: $(find kernels -name '*.conf' 2>/dev/null | sed 's|^kernels/||; s|\.conf$||' | sort | tr '\n' ' ')"
    echo ""
    exit 1
fi
source "kernels/$ROM_IMPORT.conf"

if [ "$ENABLED" != "true" ]; then
    echo ""
    echo "-- '$ROM_IMPORT' is paused (ENABLED=false in kernels/$ROM_IMPORT.conf), skipping."
    echo "-- Nothing was patched or compiled."
    echo ""
    exit 0
fi

# Export the kernel source settings for the sourced scripts
export KERNEL_VERSION
export MAIN_DEFCONFIG ACTUAL_MAIN_DEFCONFIG COMMON_DEFCONFIG DEVICE_DEFCONFIG FEATURE_DEFCONFIG
export ROM_DISPLAY

# Setup Environment
chmod +x scripts/env.sh
source scripts/env.sh

# Setup patches
chmod +x scripts/patches.sh
source scripts/patches.sh

# Setup goodies
chmod +x scripts/goodies.sh
source scripts/goodies.sh

# Build process
chmod +x scripts/compile.sh
source scripts/compile.sh

# Finalize
if [ -d "out/arch/arm64/boot" ]; then
    echo "- Build process finished, listed below are the build artifacts:"
    echo "==============================================="
    ls -alhZ out/arch/arm64/boot/
    echo "==============================================="
else
    echo "- Build process either failed during pre-compile or during compile."
    echo "==============================================="
    ls -alhZ out/arch/arm64/boot/
    echo "==============================================="
    ls -alhZ drivers/
    echo "==============================================="
fi
