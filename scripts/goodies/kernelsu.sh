#!/bin/bash

# Default exports
export SUSFS_PATCH="https://github.com/JackA1ltman/NonGKI_Kernel_Build_2nd/raw/refs/heads/mainline/Patches/Patch/susfs_patch_to_${KERNEL_VERSION}.patch"

echo "-- Setting up KernelSU integration: BakaSU SusFS"

KSU_SETUP_URI="https://raw.githubusercontent.com/Baka-SU/BakaSU/main/kernel/setup.sh"
KSU_SETUP_BRANCH="main"
KSU_HOOK="https://github.com/JackA1ltman/NonGKI_Kernel_Build_2nd/raw/refs/heads/mainline/Patches/susfs_inline_hook_patches.sh"

# Setup KernelSU
echo "-- Running KernelSU setup script..."
curl -LSs --fail --retry 3 "$KSU_SETUP_URI" | bash -s "$KSU_SETUP_BRANCH" &> /dev/null || { echo "Fatal: KSU setup script failed to download/run!"; exit 1; }

# Resolve BakaSU's version
echo "-- Resolving BakaSU version from the setup clone..."
KSU_TAG="unknown"
KSU_SHA="unknown"
KSU_CODE="unknown"
if [ -d "KernelSU/.git" ]; then
    KSU_TAG=$(git -C KernelSU describe --abbrev=0 --tags 2>/dev/null || echo "unknown")
    KSU_SHA=$(git -C KernelSU rev-parse --short=8 HEAD 2>/dev/null || echo "unknown")
    COUNT=$(git -C KernelSU rev-list --count HEAD 2>/dev/null)
    [ -n "$COUNT" ] && KSU_CODE=$((30000 + COUNT + 700))
else
    echo "-- Warning: KernelSU clone not found, unknown BakaSU version!"
fi
echo "-- BakaSU resolved: ${KSU_TAG}-${KSU_SHA} (code ${KSU_CODE})"
cat > /tmp/ksu_resolved.env << RESOLVEDEOF
KSU_RESOLVED_SHA=${KSU_SHA}
KSU_RESOLVED_TAG=${KSU_TAG}
KSU_RESOLVED_CODE=${KSU_CODE}
RESOLVEDEOF

# Enable the necessary KernelSU configs
echo "-- Enabling KernelSU configs..."
echo "CONFIG_KSU=y" >> $MAIN_DEFCONFIG
echo "CONFIG_KSU_MULTI_MANAGER_SUPPORT=y" >> $MAIN_DEFCONFIG
echo "CONFIG_KPM=n" >> $MAIN_DEFCONFIG
echo "CONFIG_KSU_MANUAL_HOOK=y" >> $MAIN_DEFCONFIG
echo "CONFIG_HAVE_SYSCALL_TRACEPOINTS=y" >> $MAIN_DEFCONFIG
echo "CONFIG_THREAD_INFO_IN_TASK=y" >> $MAIN_DEFCONFIG

# SUSFS Logic
echo "-- Setting up SUSFS support for KernelSU..."
echo "-- Applying SUSFS patch to the kernel source..."
wget -qO- "$SUSFS_PATCH" | patch -s -p1 --fuzz=5
echo "CONFIG_KSU_SUSFS=y" >> $MAIN_DEFCONFIG
echo "CONFIG_KSU_SUSFS_SUS_PATH=y" >> $MAIN_DEFCONFIG
echo "CONFIG_KSU_SUSFS_SUS_MOUNT=y" >> $MAIN_DEFCONFIG
echo "CONFIG_KSU_SUSFS_SUS_KSTAT=y" >> $MAIN_DEFCONFIG
echo "CONFIG_KSU_SUSFS_SPOOF_UNAME=y" >> $MAIN_DEFCONFIG
echo "CONFIG_KSU_SUSFS_ENABLE_LOG=y" >> $MAIN_DEFCONFIG
echo "CONFIG_KSU_SUSFS_HIDE_KSU_SUSFS_SYMBOLS=y" >> $MAIN_DEFCONFIG
echo "CONFIG_KSU_SUSFS_SPOOF_CMDLINE_OR_BOOTCONFIG=y" >> $MAIN_DEFCONFIG
echo "CONFIG_KSU_SUSFS_OPEN_REDIRECT=y" >> $MAIN_DEFCONFIG
echo "CONFIG_KSU_SUSFS_SUS_MAP=y" >> $MAIN_DEFCONFIG
echo "CONFIG_KSU_SUSFS_TRY_UMOUNT=y" >> $MAIN_DEFCONFIG

# SUSFS patch workaround
# Check if the patch is already present in path_openat's opening lines
if ! grep -A 20 "static struct file \*path_openat(" fs/namei.c | grep -q "old_dfd"; then
    echo "-- Patching fs/namei.c for susfs_open_redirect..."
    sed -i '/static struct file \*path_openat(/,/^{/ {/^{/a \
#ifdef CONFIG_KSU_SUSFS_OPEN_REDIRECT\n\tint old_dfd __maybe_unused = nd->dfd;\n\tstruct filename *fake_filename __maybe_unused = NULL;\n#endif
}' fs/namei.c
fi
# Check if the susfs_spoof_uname hook is fully present in kernel/sys.c
if ! grep -q "susfs_is_uname_spoof_buffer_set" kernel/sys.c || ! grep -q "susfs_spoof_uname(&tmp);" kernel/sys.c; then
    echo "-- Patching kernel/sys.c for susfs_spoof_uname..."
    git checkout kernel/sys.c
    rm -f kernel/sys.c.rej
    sed -i 's/^SYSCALL_DEFINE1(newuname/#ifdef CONFIG_KSU_SUSFS_SPOOF_UNAME\nextern struct static_key_false susfs_is_uname_spoof_buffer_set;\nextern void susfs_spoof_uname(struct new_utsname* tmp);\n#endif\n&/' kernel/sys.c
    sed -i '/^SYSCALL_DEFINE1(newuname/,/^}/ s/memcpy(&tmp, utsname(), sizeof(tmp));/memcpy(\&tmp, utsname(), sizeof(tmp));\n#ifdef CONFIG_KSU_SUSFS_SPOOF_UNAME\n\tif (static_branch_likely(\&susfs_is_uname_spoof_buffer_set))\n\t\tsusfs_spoof_uname(\&tmp);\n#endif/' kernel/sys.c
    if grep -q "susfs_spoof_uname(&tmp);" kernel/sys.c; then
        echo "-- sys.c susfs_spoof_uname hook injected."
    else
        echo "-- Warning: sys.c spoof hook not found after patching, uname spoofing stays inactive this build!"
    fi
fi

# Check for a SusFS block misplaced by patch fuzz in fs/namespace.c
echo "-- Checking for patch fuzzing in fs/namespace.c..."
ALLOC_LINE=$(awk '/^static int mnt_alloc_group_id/{print NR; exit}' fs/namespace.c)
if [ -n "$ALLOC_LINE" ]; then
    if awk "NR > $ALLOC_LINE && NR < $ALLOC_LINE + 25 && /^[[:space:]]*return;/" fs/namespace.c | grep -q "return;"; then
        echo "-- Detected misplaced SusFS patch in mnt_alloc_group_id. Fixing..."
        START_LINE=$(awk "NR > $ALLOC_LINE && /#ifdef CONFIG_KSU_SUSFS/ {print NR; exit}" fs/namespace.c)
        END_LINE=$(awk "NR > $START_LINE && /#endif/ {print NR; exit}" fs/namespace.c)
        if [ -n "$START_LINE" ] && [ -n "$END_LINE" ]; then
            sed -n "${START_LINE},${END_LINE}p" fs/namespace.c > /tmp/susfs_misplaced_block.c
            sed -i "${START_LINE},${END_LINE}d" fs/namespace.c
            FREE_LINE=$(awk '/^static void mnt_free_id/{print NR; exit}' fs/namespace.c)
            WORK_LINE=$(awk "NR > $FREE_LINE && /(ida_remove|ida_free|spin_lock)/ {print NR; exit}" fs/namespace.c)
            if [ -n "$WORK_LINE" ]; then
                sed -i "$((WORK_LINE - 1))r /tmp/susfs_misplaced_block.c" fs/namespace.c
                echo "-- Successfully moved the SusFS block back to mnt_free_id."
            else
                echo "-- Failed to find injection point in mnt_free_id."
            fi
        else
            echo "-- Could not determine the boundaries of the misplaced block."
        fi
    else
        echo "-- fs/namespace.c is clean, no fix needed."
    fi
fi

# Normalize return statements in SusFS SUS_MAP blocks in fs/proc/task_mmu.c
echo "-- Checking for patch fuzzing in fs/proc/task_mmu.c..."
awk '
/^[a-zA-Z_][a-zA-Z0-9_*[:space:]]+[[:space:]]+[a-zA-Z_][a-zA-Z0-9_]*[[:space:]]*\(/ {
    func_name = $0
}
in_sus_map && /return/ {
    if (func_name ~ /show_smap/) {
        sub(/return[^;]*;/, "return 0;")
    } else {
        sub(/return[^;]*;/, "return;")
    }
}
/#ifdef CONFIG_KSU_SUSFS_SUS_MAP/ { in_sus_map = 1 }
/#endif/ { in_sus_map = 0 }
{ print }
' fs/proc/task_mmu.c > fs/proc/task_mmu.c.tmp && mv fs/proc/task_mmu.c.tmp fs/proc/task_mmu.c

# Apply KSU Hooks
echo "-- Applying KernelSU hooks..."
curl -LSs --fail --retry 3 "$KSU_HOOK" | bash &> /dev/null || { echo "Fatal: KSU hook script failed to download/run!"; exit 1; }

sed -i 's/ksu_handle_stat(&dfd, &fname, &flag);/ksu_handle_stat(\&dfd, \&fname, \&flags);/g' fs/stat.c

if grep -q 'ksu_handle_faccessat(&dfd, &fname, &mode, NULL);' fs/open.c && \
   ! grep -q 'extern int ksu_handle_faccessat' fs/open.c; then
    echo "-- KernelSU: Restoring fs/open.c declarations for faccessat2..."
    sed -i '/^SYSCALL_DEFINE3(faccessat,/i\
#ifdef CONFIG_KSU_SUSFS\
extern struct static_key_true ksu_su_compat_enabled;\
extern bool __ksu_is_allow_uid_for_current(uid_t uid);\
extern int ksu_handle_faccessat(int *dfd, struct filename **filename, int *mode, int *flags);\
extern int filename_lookup(int dfd, struct filename *name, unsigned flags, struct path *path, struct path *root);\
#endif' fs/open.c
    grep -q 'extern int ksu_handle_faccessat' fs/open.c \
        || { echo "Fatal: could not restore fs/open.c faccessat2 declarations!"; exit 1; }
fi

# Export SELinux Symbols
echo "-- Checking and exporting static SELinux symbols..."
unstatic() {
    local file="$1" regex="$2"
    if [ -f "$file" ] && grep -q "static $regex" "$file" 2>/dev/null; then
        sed -i "s/static $regex/$regex/" "$file"
        echo "   -> Exported: $regex"
    fi
}
unstatic "security/selinux/selinuxfs.c" "ssize_t (\*write_op\[\])"
unstatic "security/selinux/selinuxfs.c" "ssize_t (\*const write_op\[\])"
unstatic "security/selinux/selinuxfs.c" "const struct file_operations sel_handle_status_ops"
unstatic "security/selinux/selinuxfs.c" "DEFINE_MUTEX(sel_mutex);"
unstatic "security/selinux/ss/services.c" "struct page \*selinux_status_page;"
unstatic "security/selinux/ss/services.c" "DEFINE_MUTEX(selinux_status_lock);"
unstatic "security/selinux/ss/services.c" "DEFINE_RWLOCK(policy_rwlock);"
unstatic "security/selinux/ss/services.c" "void security_dump_masked_av"
unstatic "security/selinux/ss/services.c" "void context_struct_compute_av"
unstatic "security/selinux/hooks.c" "struct security_operations selinux_ops"
unstatic "security/selinux/hooks.c" "int inode_doinit_with_dentry"

# Apply Lineage Hide after the SELinux symbols are unstatic'd
echo "-- KernelSU: Applying Lineage Hide..."
LINEAGE_HIDE_RAW="https://raw.githubusercontent.com/3515615107/Lineage_Hide/refs/heads/main/patchs"
lineage_hide_dir=$(mktemp -d) || { echo "-- Fatal: could not create temp dir for Lineage Hide!"; exit 1; }
for script in add_sus_lineage_hide.sh selinux_hide_expand.sh; do
    if ! curl -fsSL --retry 3 "$LINEAGE_HIDE_RAW/$script" -o "$lineage_hide_dir/$script"; then
        echo "-- Fatal: could not download Lineage Hide $script!"
        rm -rf "$lineage_hide_dir"
        exit 1
    fi
done
if ! bash "$lineage_hide_dir/add_sus_lineage_hide.sh" "$PWD"; then
    echo "-- Fatal: Lineage Hide procfs patcher failed!"
    rm -rf "$lineage_hide_dir"
    exit 1
fi
if ! bash "$lineage_hide_dir/selinux_hide_expand.sh" "$PWD"; then
    echo "-- Fatal: Lineage Hide SELinux patcher failed!"
    rm -rf "$lineage_hide_dir"
    exit 1
fi
rm -rf "$lineage_hide_dir"
