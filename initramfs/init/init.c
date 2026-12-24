/*
 * Nocturne OS — initramfs PID 1
 *
 * Job: mount the virtual filesystems, find the root filesystem on the disc
 * given on the kernel command line (root=LABEL=... or root=/dev/...), move the
 * mounts into it and hand control to /sbin/init.
 *
 * It also implements the parts of the PS4 Linux loader contract that the
 * initramfs must honour:
 *   time=<epoch>   real time taken from OrbisOS, applied to the RTC clock
 *   nocturne.debug=1  verbose output
 *   nocturne.rescue=1 stay in the initramfs shell (needs busybox)
 *
 * Build: gcc -static -O2 -Wall -Wextra -o init init.c
 */
#define _GNU_SOURCE
#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <linux/loop.h>
#include <linux/fs.h>
#include <sys/ioctl.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mount.h>
#include <sys/reboot.h>
#include <sys/stat.h>
#include <sys/sysmacros.h>
#include <sys/time.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#define SYSROOT "/sysroot"
#define ROOT_LOWER "/root-lower" /* read-only root, lower layer of the overlay */
#define OVERLAY_DIR "/run/overlay"  /* tmpfs, writable upper layer */
#define CMDLINE_MAX 2048
#define EXT4_MAGIC 0xEF53

static int g_debug = 0;
static int g_logfd = -1;

/* Write to the kernel log and to stdout. Errors are not fatal. */
static void msg(const char *fmt, ...)
{
    char buf[1024];
    va_list ap;
    int len, fd;

    va_start(ap, fmt);
    len = vsnprintf(buf, sizeof(buf) - 1, fmt, ap);
    va_end(ap);
    if (len < 0)
        return;
    buf[len] = '\0';

    fputs(buf, stdout);
    fflush(stdout);
    if (g_logfd >= 0) {
        if (write(g_logfd, buf, (size_t)len) < 0) { /* ignore */ }
        fsync(g_logfd);
    }
    fd = open("/dev/kmsg", O_WRONLY | O_CLOEXEC);
    if (fd >= 0) {
        char tagged[1100];
        int n = snprintf(tagged, sizeof(tagged), "nocturne: %s", buf);
        if (write(fd, tagged, (size_t)n) < 0) {
            /* nothing to do */
        }
        close(fd);
    }
}

static void fail(const char *fmt, ...)
{
    char buf[900];
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(buf, sizeof(buf), fmt, ap);
    va_end(ap);
    msg("FATAL: %s\n", buf);
    msg("Boot stopped. Power off the console, then start the loader again.\n");
    for (;;) {
        sleep(3600);
        reboot(RB_POWER_OFF);
    }
}

static int write_file(const char *path, const char *value)
{
    int fd = open(path, O_WRONLY | O_CLOEXEC);
    ssize_t n;
    if (fd < 0)
        return -1;
    n = write(fd, value, strlen(value));
    close(fd);
    return n == (ssize_t)strlen(value) ? 0 : -1;
}

/* Return the value of key= in /proc/cmdline, or NULL. */
static const char *cmdline_get(const char *key, char *out, size_t outlen)
{
    static char cmdline[CMDLINE_MAX];
    static int loaded = 0;
    char *p, *end;
    size_t klen = strlen(key);

    if (!loaded) {
        int fd = open("/proc/cmdline", O_RDONLY | O_CLOEXEC);
        ssize_t n;
        if (fd < 0)
            return NULL;
        n = read(fd, cmdline, sizeof(cmdline) - 1);
        close(fd);
        if (n <= 0)
            return NULL;
        cmdline[n] = '\0';
        loaded = 1;
    }
    p = cmdline;
    while (*p) {
        while (*p == ' ')
            p++;
        end = strchr(p, ' ');
        if (!end)
            end = p + strlen(p);
        if ((size_t)(end - p) > klen && strncmp(p, key, klen) == 0 && p[klen] == '=') {
            size_t vlen = (size_t)(end - p) - klen - 1;
            if (vlen >= outlen)
                vlen = outlen - 1;
            memcpy(out, p + klen + 1, vlen);
            out[vlen] = '\0';
            return out;
        }
        p = end;
    }
    return NULL;
}

/* Read a 16-byte ext4 volume label. Returns 0 on success. */
static int ext4_label(const char *dev, char *label, size_t label_len)
{
    unsigned char sb[1024];
    int fd = open(dev, O_RDONLY | O_CLOEXEC);
    ssize_t n;
    unsigned int magic;

    if (fd < 0)
        return -1;
    n = pread(fd, sb, sizeof(sb), 1024);
    close(fd);
    if (n != (ssize_t)sizeof(sb))
        return -1;
    memcpy(&magic, sb + 0x38, 4);
    if (magic != EXT4_MAGIC)
        return -1;
    memcpy(label, sb + 0x78, 16);
    label[16] = '\0';
    (void)label_len;
    return 0;
}

/* ext4 rejects "rw" and "noatime" inside the mount data string: read-write and
 * atime are VFS flags, not filesystem options. Pass them as flags instead. */
static int mount_flags(const char *source, const char *target, const char *fstype,
                       unsigned long flags, const char *opts)
{
    if (mount(source, target, fstype, flags, opts) == 0) {
        msg("mounted %s on %s (%s)\n", source, target, fstype);
        return 0;
    }
    if (g_debug)
        msg("mount %s on %s failed: %s\n", source, target, strerror(errno));
    return -1;
}

static int mount_ok(const char *source, const char *target, const char *fstype, const char *opts)
{
    return mount_flags(source, target, fstype, 0, opts);
}

/* Keep the backing file open for as long as the loop device is in use. */
static int g_image_fd = -1;

/* Attach an image file to the first free /dev/loopN. Returns 0 on success. */
static int attach_loop(const char *file, char *out, size_t outlen)
{
    int i;

    g_image_fd = open(file, O_RDWR | O_CLOEXEC);
    if (g_image_fd < 0)
        g_image_fd = open(file, O_RDONLY | O_CLOEXEC);
    if (g_image_fd < 0) {
        msg("cannot open image %s: %s\n", file, strerror(errno));
        return -1;
    }
    for (i = 0; i < 8; i++) {
        char path[40];
        int fd;

        snprintf(path, sizeof(path), "/dev/loop%d", i);
        fd = open(path, O_RDWR | O_CLOEXEC);
        if (fd < 0)
            continue;
        if (ioctl(fd, LOOP_SET_FD, g_image_fd) == 0) {
            struct loop_info64 info;
            size_t nlen = strlen(file);
            memset(&info, 0, sizeof(info));
            if (nlen >= LO_NAME_SIZE)
                nlen = LO_NAME_SIZE - 1;
            memcpy(info.lo_file_name, file, nlen);
            if (ioctl(fd, LOOP_SET_STATUS64, &info) != 0 && g_debug)
                msg("LOOP_SET_STATUS64 on %s failed: %s\n", path, strerror(errno));
            close(fd);
            snprintf(out, outlen, "%s", path);
            msg("image %s attached to %s\n", file, path);
            return 0;
        }
        close(fd);
    }
    close(g_image_fd);
    g_image_fd = -1;
    return -1;
}

/* Look for a root filesystem image file on a USB drive.
 *
 * A phone cannot make an ext4 partition, but it can put one 4 GiB file on an
 * exFAT drive. This makes that image bootable without a PC: the initramfs
 * mounts the USB partition, finds the image and attaches it to a loop device. */
static char *find_image_root(void)
{
    static char loopdev[40];
    static const char *names[] = { "nocturne-root.ext4", "rootfs.ext4", "nocturne-root.img" };
    static const char *fstypes[] = { "exfat", "vfat", "ntfs3" };
    static const char *prefixes[] = { "sd", "mmcblk", "nvme", "vd" };
    DIR *dir = opendir("/dev");
    struct dirent *ent;
    size_t i, j;

    if (!dir)
        return NULL;
    mkdir("/media", 0755);
    while ((ent = readdir(dir)) != NULL) {
        char dev[280], mnt[300];
        size_t len = strlen(ent->d_name);
        int match = 0, mounted = 0;

        for (i = 0; i < sizeof(prefixes) / sizeof(prefixes[0]); i++) {
            if (strncmp(ent->d_name, prefixes[i], strlen(prefixes[i])) == 0) {
                match = 1;
                break;
            }
        }
        /* Only partitions: the last character is a digit. */
        if (!match || len == 0 || !isdigit((unsigned char)ent->d_name[len - 1]))
            continue;
        snprintf(dev, sizeof(dev), "/dev/%s", ent->d_name);
        snprintf(mnt, sizeof(mnt), "/media/%s", ent->d_name);
        mkdir(mnt, 0755);
        for (i = 0; i < sizeof(fstypes) / sizeof(fstypes[0]) && !mounted; i++) {
            /* Read-write first: a loop image needs a writable backing file to be
             * mounted read-write, and most systems want a writable root. */
            if (mount(dev, mnt, fstypes[i], 0, NULL) == 0) {
                msg("USB partition %s mounted read-write (%s)\n", dev, fstypes[i]);
                mounted = 2;
            } else if (mount(dev, mnt, fstypes[i], MS_RDONLY, NULL) == 0) {
                msg("USB partition %s mounted read-only (%s)\n", dev, fstypes[i]);
                mounted = 1;
            }
        }
        if (!mounted)
            continue;
        if (g_logfd < 0) {
            char logpath[400];
            snprintf(logpath, sizeof(logpath), "%s/nocturne-boot.log", mnt);
            g_logfd = open(logpath, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0644);
            if (g_logfd >= 0)
                msg("boot log written to %s\n", logpath);
        }
        for (j = 0; j < sizeof(names) / sizeof(names[0]); j++) {
            char path[400];
            int k;
            for (k = 0; k < 2; k++) {
                if (k == 0)
                    snprintf(path, sizeof(path), "%s/%s", mnt, names[j]);
                else
                    snprintf(path, sizeof(path), "%s/linux/%s", mnt, names[j]);
                if (access(path, R_OK) == 0 && attach_loop(path, loopdev, sizeof(loopdev)) == 0) {
                    closedir(dir);
                    return loopdev;
                }
            }
        }
        msg("no root image on %s\n", dev);
        umount(mnt);
    }
    closedir(dir);
    return NULL;
}

static char *find_root_by_label(const char *want)
{
    static char found[300];
    static const char *prefixes[] = { "sd", "nvme", "mmcblk", "vd", "sr" };
    DIR *dir = opendir("/dev");
    struct dirent *ent;
    size_t i;

    if (!dir)
        return NULL;
    while ((ent = readdir(dir)) != NULL) {
        char path[280], label[17];
        int match = 0;
        for (i = 0; i < sizeof(prefixes) / sizeof(prefixes[0]); i++) {
            if (strncmp(ent->d_name, prefixes[i], strlen(prefixes[i])) == 0) {
                match = 1;
                break;
            }
        }
        if (!match)
            continue;
        snprintf(path, sizeof(path), "/dev/%s", ent->d_name);
        if (ext4_label(path, label, sizeof(label)) == 0) {
            msg("block device %s has ext4 label '%s'\n", path, label);
            if (strcmp(label, want) == 0) {
                snprintf(found, sizeof(found), "%s", path);
                closedir(dir);
                return found;
            }
        }
    }
    closedir(dir);
    return NULL;
}

static void make_nodes(void)
{
    /* devtmpfs normally creates these, but create them early so that the
     * console and kmsg writes above always work. */
    mknod("/dev/console", S_IFCHR | 0600, makedev(5, 1));
    mknod("/dev/null", S_IFCHR | 0666, makedev(1, 3));
    mknod("/dev/kmsg", S_IFCHR | 0600, makedev(1, 11));
}

static void apply_time(void)
{
    char buf[64];
    if (cmdline_get("time", buf, sizeof(buf)) != NULL) {
        long long epoch = atoll(buf);
        struct timespec ts;
        if (epoch > 1600000000LL) {
            ts.tv_sec = (time_t)epoch;
            ts.tv_nsec = 0;
            if (clock_settime(CLOCK_REALTIME, &ts) == 0)
                msg("clock set from loader: time=%lld\n", epoch);
        }
    }
}

static void rescue_shell(void)
{
    pid_t pid;
    char *argv[] = { "/bin/sh", "-i", NULL };
    char *envp[] = { "PATH=/sbin:/bin:/usr/sbin:/usr/bin", "HOME=/", NULL };

    msg("Starting rescue shell. Mounts: /dev /proc /sys /run.\n");
    msg("Type 'poweroff -f' to stop the console.\n");
    for (;;) {
        pid = fork();
        if (pid == 0) {
            setsid();
            open("/dev/tty1", O_RDWR);
            execve("/bin/sh", argv, envp);
            execve("/bin/ash", argv, envp);
            _exit(127);
        }
        if (pid > 0)
            waitpid(pid, NULL, 0);
        msg("Rescue shell exited. Restarting in 5 seconds.\n");
        sleep(5);
    }
}

static void jump_root(const char *init)
{
    if (mount("/dev", SYSROOT "/dev", NULL, MS_MOVE, NULL) != 0)
        msg("warning: could not move /dev: %s\n", strerror(errno));
    if (mount("/proc", SYSROOT "/proc", NULL, MS_MOVE, NULL) != 0)
        msg("warning: could not move /proc: %s\n", strerror(errno));
    if (mount("/sys", SYSROOT "/sys", NULL, MS_MOVE, NULL) != 0)
        msg("warning: could not move /sys: %s\n", strerror(errno));
    mount("/run", SYSROOT "/run", NULL, MS_MOVE, NULL);

    if (chdir(SYSROOT) != 0)
        fail("chdir(%s): %s", SYSROOT, strerror(errno));
    if (mount(".", "/", NULL, MS_MOVE, NULL) != 0)
        fail("cannot move root mount: %s", strerror(errno));
    if (chroot(".") != 0)
        fail("chroot failed: %s", strerror(errno));
    msg("Handing over to %s\n", init);
    /* argv[0] must be "init" so a busybox binary runs its init applet. */
    if (strstr(init, "busybox") != NULL)
        execl(init, "init", (char *)NULL);
    else {
        const char *base = init;
        char *slash = strrchr(init, '/');
        if (slash != NULL)
            base = slash + 1;
        execl(init, base, (char *)NULL);
    }
    fail("exec %s failed: %s", init, strerror(errno));
}

/* A loop image on a read-only USB mount can only be attached read-only, and a
 * read-only root stops most init systems. This mounts the image as the lower
 * layer of an overlay whose upper layer is a tmpfs, so the root is writable
 * while the image on the drive stays untouched. */
static int mount_overlay_root(void)
{
    char opts[512];

    mkdir(OVERLAY_DIR, 0755);
    if (mount("tmpfs", OVERLAY_DIR, "tmpfs", 0, "mode=0755,size=1536M") != 0) {
        msg("cannot mount the overlay tmpfs: %s\n", strerror(errno));
        return -1;
    }
    mkdir(OVERLAY_DIR "/upper", 0755);
    mkdir(OVERLAY_DIR "/work", 0755);
    snprintf(opts, sizeof(opts), "lowerdir=%s,upperdir=%s/upper,workdir=%s/work",
             ROOT_LOWER, OVERLAY_DIR, OVERLAY_DIR);
    if (mount("overlay", SYSROOT, "overlay", 0, opts) != 0) {
        msg("overlay mount failed: %s\n", strerror(errno));
        return -1;
    }
    msg("root filesystem is writable through a tmpfs overlay\n");
    return 0;
}

int main(void)
{
    char root_spec[256] = "";
    char init_path[256] = "/sbin/init";
    char buf[256];
    const char *source = NULL;
    int rescue;

    make_nodes();
    msg("\n%s %s (%s) — initramfs\n", "Nocturne OS", "0.9.9", "Belize");
    /* Print kernel version to help diagnose mount failures. */
    {
        char kv[256];
        int kfd = open("/proc/version", O_RDONLY | O_CLOEXEC);
        if (kfd >= 0) {
            ssize_t kn = read(kfd, kv, sizeof(kv) - 1);
            close(kfd);
            if (kn > 0) { kv[kn] = '\0'; msg("kernel: %s", kv); }
        }
    }

    if (cmdline_get("nocturne.debug", buf, sizeof(buf)) && strcmp(buf, "1") == 0)
        g_debug = 1;
    rescue = cmdline_get("nocturne.rescue", buf, sizeof(buf)) != NULL;

    if (mount_ok("devtmpfs", "/dev", "devtmpfs", "mode=0755") != 0)
        mount_ok("tmpfs", "/dev", "tmpfs", "mode=0755");
    mkdir("/proc", 0555);
    mkdir("/sys", 0555);
    mkdir("/run", 0755);
    mkdir(SYSROOT, 0755);
    mkdir(ROOT_LOWER, 0755);
    if (mount_ok("proc", "/proc", "proc", NULL) != 0)
        fail("cannot mount /proc");
    if (mount_ok("sysfs", "/sys", "sysfs", NULL) != 0)
        fail("cannot mount /sys");
    if (mount_ok("tmpfs", "/run", "tmpfs", "mode=0755") != 0)
        fail("cannot mount /run");

    apply_time();
    write_file("/proc/sys/kernel/hostname", "nocturne\n");

    if (cmdline_get("root", root_spec, sizeof(root_spec)) == NULL) {
        if (rescue && access("/bin/sh", X_OK) == 0) {
            msg("no root= on the command line; starting the rescue shell instead\n");
            rescue_shell();
        }
        fail("kernel command line has no root=. Expected root=LABEL=nocturne-root");
    }

    if (strncmp(root_spec, "LABEL=", 6) == 0) {
        msg("looking for filesystem label '%s'\n", root_spec + 6);
        source = find_root_by_label(root_spec + 6);
        if (!source) {
            msg("no partition carries that label; looking for an image file\n");
            source = find_image_root();
        }
        if (!source) {
            if (rescue && access("/bin/sh", X_OK) == 0) {
                msg("no filesystem labelled '%s'; starting the rescue shell\n", root_spec + 6);
                rescue_shell();
            }
            fail("no ext4 filesystem with label '%s' found, and no image file "
                 "(nocturne-root.ext4) on a USB drive.\n"
                 "Check that the USB drive is connected and holds either a partition "
                 "with that label or the image file at its root (docs/05-RECOVERY.md).",
                 root_spec + 6);
        }
    } else if (strncmp(root_spec, "/dev/", 5) == 0) {
        source = root_spec;
    } else {
        fail("unsupported root= value '%s' (use LABEL= or /dev/)", root_spec);
    }

    /* Report the ext4 feature bits so an unsupported feature is visible. */
    {
        char sb[1024];
        int sfd = open(source, O_RDONLY | O_CLOEXEC);
        if (sfd >= 0) {
            if (pread(sfd, sb, sizeof(sb), 1024) == (ssize_t)sizeof(sb)) {
                unsigned int compat, incompat, rocompat, blocks;
                unsigned long long devbytes = 0;
                memcpy(&compat, sb + 96, 4);
                memcpy(&incompat, sb + 100, 4);
                memcpy(&rocompat, sb + 104, 4);
                memcpy(&blocks, sb + 4, 4);
                msg("ext4 features of %s: compat=0x%x incompat=0x%x ro_compat=0x%x\n",
                    source, compat, incompat, rocompat);
                msg("ext4 superblock: blocks=%u (about %u MiB)\n", blocks,
                    (unsigned)(blocks / 256));
                if (ioctl(sfd, BLKGETSIZE64, &devbytes) == 0) {
                    unsigned long long devblocks = devbytes / 4096;
                    msg("backing device size: %llu bytes (%llu blocks)\n", devbytes, devblocks);
                    if (blocks > devblocks) {
                        msg("ERROR: image is truncated or incomplete.\n");
                        msg("The filesystem says %u blocks but the file on the USB drive has %llu blocks.\n",
                            blocks, devblocks);
                        msg("Copy the full nocturne-root.ext4 again and check its size (2048 MiB).\n");
                        fail("root filesystem image is smaller than its ext4 superblock");
                    }
                }
            }
            close(sfd);
        }
    }
    if (mount(source, SYSROOT, "ext4", 0, NULL) != 0) {
        int e = errno;
        msg("ext4 read-write mount of %s FAILED: %s (errno %d)\n", source, strerror(e), e);
        /* Dump kernel messages (EXT4/loop) to reveal the real reason. */
        {
            int kfd = open("/dev/kmsg", O_RDONLY | O_NONBLOCK | O_CLOEXEC);
            if (kfd >= 0) {
                char kbuf[4096];
                ssize_t kn;
                msg("--- kernel messages (ext4/loop) ---\n");
                while ((kn = read(kfd, kbuf, sizeof(kbuf) - 1)) > 0) {
                    kbuf[kn] = '\0';
                    if (strstr(kbuf, "EXT4") || strstr(kbuf, "ext4") ||
                        strstr(kbuf, "loop") || strstr(kbuf, "unsupported"))
                        msg("kmsg: %s", kbuf);
                }
                msg("--- end kernel messages ---\n");
                close(kfd);
            }
        }
        if (mount(source, ROOT_LOWER, "ext4", MS_RDONLY, NULL) != 0) {
            int e2 = errno;
            msg("ext4 read-only mount also FAILED: %s (errno %d)\n", strerror(e2), e2);
            fail("cannot mount root filesystem %s", source);
        }
        msg("mounted %s read-only on %s (ext4)\n", source, ROOT_LOWER);
        if (mount_overlay_root() != 0)
            fail("cannot make the read-only root filesystem writable");
    } else {
        msg("mounted %s on %s (ext4)\n", source, SYSROOT);
    }

    /* Pick an init that actually exists in the mounted root. /sbin/init may be
     * a symlink (Alpine) or missing; fall back to a bundled busybox or shell. */
    if (cmdline_get("init", init_path, sizeof(init_path)) == NULL)
        snprintf(init_path, sizeof(init_path), "/sbin/init");
    {
        const char *candidates[] = { init_path, "/sbin/init", "/bin/busybox.static",
                                     "/bin/busybox", "/sbin/busybox", "/bin/sh", NULL };
        int found = 0;
        size_t ci;
        for (ci = 0; candidates[ci] != NULL; ci++) {
            char full[512];
            struct stat st;
            snprintf(full, sizeof(full), "%s%s", SYSROOT, candidates[ci]);
            if (lstat(full, &st) == 0) {
                snprintf(init_path, sizeof(init_path), "%s", candidates[ci]);
                found = 1;
                break;
            }
        }
        if (!found) {
            msg("warning: no init found in the root filesystem\n");
            snprintf(init_path, sizeof(init_path), "/bin/sh");
        } else {
            msg("using init: %s\n", init_path);
        }
    }

    if (rescue && access("/bin/sh", X_OK) == 0) {
        if (mount("/dev", SYSROOT "/dev", NULL, MS_BIND, NULL) == 0)
            msg("root filesystem mounted at %s for rescue\n", SYSROOT);
        rescue_shell();
    }
    if (rescue)
        msg("rescue requested but the initramfs has no /bin/sh; continuing to boot\n");

    jump_root(init_path);
    return 0;
}
