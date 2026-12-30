// Thin Linux C11 FFI helpers for Bloodspace.
// Decision logic stays in Blood. This file only wraps kernel/POSIX interfaces
// unavailable in Blood 0.0.25 std.os (openat2, statvfs, fstatfs, renameat2, geteuid).
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <linux/openat2.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/statfs.h>
#include <sys/statvfs.h>
#include <sys/syscall.h>
#include <unistd.h>

#ifndef SYS_openat2
#define SYS_openat2 437
#endif

#ifndef RENAME_NOREPLACE
#define RENAME_NOREPLACE (1 << 0)
#endif

uint32_t bs_linux_abi_version(void) {
    return 1u;
}

uint32_t bs_linux_geteuid(void) {
    return (uint32_t)geteuid();
}

static int bs_copy_cpath(const uint8_t *path, size_t len, char *out, size_t cap) {
    if (len == 0) return -EINVAL;
    if (len >= cap) return -ENAMETOOLONG;
    if (memchr(path, 0, len) != NULL) return -EINVAL;
    memcpy(out, path, len);
    out[len] = '\0';
    return 0;
}

static int64_t bs_timespec_to_ns(struct timespec ts) {
    const int64_t ns_per_sec = 1000000000LL;
    int64_t sec = (int64_t)ts.tv_sec;
    int64_t nsec = (int64_t)ts.tv_nsec;
    if (nsec < 0 || nsec >= ns_per_sec) {
        return sec < 0 ? INT64_MIN : INT64_MAX;
    }
    if (sec > INT64_MAX / ns_per_sec) return INT64_MAX;
    if (sec < INT64_MIN / ns_per_sec) return INT64_MIN;
    int64_t base = sec * ns_per_sec;
    if (base > INT64_MAX - nsec) return INT64_MAX;
    if (base < INT64_MIN + nsec) return INT64_MIN;
    return base + nsec;
}

int32_t bs_linux_statvfs(
    const uint8_t *path,
    size_t len,
    uint64_t *out_bsize,
    uint64_t *out_frsize,
    uint64_t *out_blocks,
    uint64_t *out_bfree,
    uint64_t *out_bavail,
    uint64_t *out_files,
    uint64_t *out_ffree,
    uint64_t *out_flag
) {
    char p[4096];
    int rc = bs_copy_cpath(path, len, p, sizeof p);
    if (rc != 0) {
        errno = -rc;
        return -1;
    }
    struct statvfs vfs;
    if (statvfs(p, &vfs) != 0) {
        return -1;
    }
    *out_bsize = (uint64_t)vfs.f_bsize;
    *out_frsize = (uint64_t)vfs.f_frsize;
    *out_blocks = (uint64_t)vfs.f_blocks;
    *out_bfree = (uint64_t)vfs.f_bfree;
    *out_bavail = (uint64_t)vfs.f_bavail;
    *out_files = (uint64_t)vfs.f_files;
    *out_ffree = (uint64_t)vfs.f_ffree;
    *out_flag = (uint64_t)vfs.f_flag;
    return 0;
}

int32_t bs_linux_openat2(
    int32_t dirfd,
    const uint8_t *rel,
    size_t rel_len,
    uint64_t flags,
    uint64_t resolve_flags
) {
    char p[4096];
    int rc = bs_copy_cpath(rel, rel_len, p, sizeof p);
    if (rc != 0) {
        errno = -rc;
        return -1;
    }
    struct open_how how;
    memset(&how, 0, sizeof how);
    how.flags = flags | (uint64_t)O_CLOEXEC;
    how.mode = 0;
    how.resolve = resolve_flags;
    long fd = syscall(SYS_openat2, dirfd, p, &how, sizeof how);
    if (fd < 0) {
        return -1;
    }
    return (int32_t)fd;
}

int32_t bs_linux_fstatat_full(
    int32_t dirfd,
    const uint8_t *rel,
    size_t rel_len,
    uint32_t at_flags,
    uint64_t *out_dev,
    uint64_t *out_ino,
    uint64_t *out_mode,
    uint64_t *out_nlink,
    uint64_t *out_uid,
    uint64_t *out_gid,
    uint64_t *out_size,
    uint64_t *out_blocks,
    int64_t *out_mtime_ns,
    int64_t *out_ctime_ns
) {
    char p[4096];
    int rc = bs_copy_cpath(rel, rel_len, p, sizeof p);
    if (rc != 0) {
        errno = -rc;
        return -1;
    }
    struct stat st;
    if (fstatat(dirfd, p, &st, (int)at_flags) != 0) {
        return -1;
    }
    *out_dev = (uint64_t)st.st_dev;
    *out_ino = (uint64_t)st.st_ino;
    *out_mode = (uint64_t)st.st_mode;
    *out_nlink = (uint64_t)st.st_nlink;
    *out_uid = (uint64_t)st.st_uid;
    *out_gid = (uint64_t)st.st_gid;
    *out_size = st.st_size < 0 ? 0u : (uint64_t)st.st_size;
    *out_blocks = st.st_blocks < 0 ? 0u : (uint64_t)st.st_blocks;
    *out_mtime_ns = bs_timespec_to_ns(st.st_mtim);
    *out_ctime_ns = bs_timespec_to_ns(st.st_ctim);
    return 0;
}

int32_t bs_linux_fstat_full(
    int32_t fd,
    uint64_t *out_dev,
    uint64_t *out_ino,
    uint64_t *out_mode,
    uint64_t *out_nlink,
    uint64_t *out_uid,
    uint64_t *out_gid,
    uint64_t *out_size,
    uint64_t *out_blocks,
    int64_t *out_mtime_ns,
    int64_t *out_ctime_ns
) {
    struct stat st;
    if (fstat(fd, &st) != 0) {
        return -1;
    }
    *out_dev = (uint64_t)st.st_dev;
    *out_ino = (uint64_t)st.st_ino;
    *out_mode = (uint64_t)st.st_mode;
    *out_nlink = (uint64_t)st.st_nlink;
    *out_uid = (uint64_t)st.st_uid;
    *out_gid = (uint64_t)st.st_gid;
    *out_size = st.st_size < 0 ? 0u : (uint64_t)st.st_size;
    *out_blocks = st.st_blocks < 0 ? 0u : (uint64_t)st.st_blocks;
    *out_mtime_ns = bs_timespec_to_ns(st.st_mtim);
    *out_ctime_ns = bs_timespec_to_ns(st.st_ctim);
    return 0;
}

int32_t bs_linux_fstatfs_magic(int32_t fd, uint64_t *out_magic) {
    struct statfs sfs;
    if (fstatfs(fd, &sfs) != 0) {
        return -1;
    }
    *out_magic = (uint64_t)sfs.f_type;
    return 0;
}

int32_t bs_linux_renameat2_noreplace(
    int32_t olddirfd,
    const uint8_t *oldrel,
    size_t oldlen,
    int32_t newdirfd,
    const uint8_t *newrel,
    size_t newlen
) {
    char op[4096];
    char np[4096];
    int rc = bs_copy_cpath(oldrel, oldlen, op, sizeof op);
    if (rc != 0) {
        errno = -rc;
        return -1;
    }
    rc = bs_copy_cpath(newrel, newlen, np, sizeof np);
    if (rc != 0) {
        errno = -rc;
        return -1;
    }
    return (int32_t)renameat2(olddirfd, op, newdirfd, np, RENAME_NOREPLACE);
}

int32_t bs_linux_unlinkat(int32_t dirfd, const uint8_t *rel, size_t rel_len, uint32_t flags) {
    char p[4096];
    int rc = bs_copy_cpath(rel, rel_len, p, sizeof p);
    if (rc != 0) {
        errno = -rc;
        return -1;
    }
    return (int32_t)unlinkat(dirfd, p, (int)flags);
}

int32_t bs_linux_close_fd(int32_t fd) {
    return (int32_t)close(fd);
}

int32_t bs_linux_fsync_fd(int32_t fd) {
    return (int32_t)fsync(fd);
}
