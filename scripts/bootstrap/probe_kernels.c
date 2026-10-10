/*
 * probe_kernels.c — HarmonyOS 内核能力探针（零依赖 bootstrap 工具）
 *
 * 设计要点：
 *   1. 每个探针在 fork 出的子进程中执行——SIGSYS 类强杀（clock_settime/
 *      setreuid 在受限内核上直接杀进程）不会带崩整体探针。
 *   2. 输出 `key status detail` 行格式（空格分隔），供 shell/awk 消费；
 *      裸机构建流无 python，不能用 YAML。
 *   3. status: ok | fail | killed | n/a
 *
 * 编译: clang probe_kernels.c -o probe_kernels
 * 签名: binary-sign-tool 签名后执行（OHOS 未签名 ELF 不可运行）
 * 用法: ./probe_kernels [workdir]
 */
#define _GNU_SOURCE
#include <sys/sendfile.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <netinet/in.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <sched.h>
#include <locale.h>
#include <unistd.h>
#if __has_include(<pty.h>)
#include <pty.h>
#define HAVE_PTY_H 1
#endif

/* ── 框架：fork 隔离执行 ─────────────────────────────────────── */

typedef void (*probe_fn)(const char *workdir);

static const char *g_workdir;

static void report(const char *key, const char *status, const char *detail) {
    printf("%-24s %-7s %s\n", key, status, detail ? detail : "");
    fflush(stdout);
}

/* 子进程失败退出码约定: 1=FAIL(errno 由父进程读管道) 2=ASSERT */
static void run_probe(const char *key, probe_fn fn) {
    int pfd[2];
    char buf[256];
    if (pipe(pfd) != 0) {
        report(key, "fail", "pipe() failed");
        return;
    }
    pid_t pid = fork();
    if (pid == 0) {
        /* 子进程：关闭读端，执行探针 */
        close(pfd[0]);
        if (dup2(pfd[1], STDERR_FILENO) >= 0) {
            /* 把 stderr 重定向到管道（errno 文本写入） */
            fn(g_workdir);
        }
        _exit(0); /* 探针正常返回 = PASS */
    }
    close(pfd[1]);
    ssize_t n = read(pfd[0], buf, sizeof(buf) - 1);
    if (n < 0) n = 0;
    buf[n] = 0;
    /* 去掉换行 */
    for (char *p = buf; *p; p++)
        if (*p == '\n') *p = ' ';
    int status = 0;
    waitpid(pid, &status, 0);
    close(pfd[0]);

    if (WIFSIGNALED(status)) {
        char d[64];
        snprintf(d, sizeof(d), "killed by signal %d", WTERMSIG(status));
        report(key, "killed", d);
    } else if (WEXITSTATUS(status) == 0) {
        report(key, "ok", "");
    } else {
        char d[300];
        if (n > 0)
            snprintf(d, sizeof(d), "errno=%d %s", errno, buf);
        else
            snprintf(d, sizeof(d), "exit=%d", WEXITSTATUS(status));
        report(key, "fail", d);
    }
}

/* 子进程内失败: 直接输出 errno 数值与说明并退出（父进程透传文本） */
#define PROBE_FAIL(msg)                                                       \
    do {                                                                      \
        dprintf(STDERR_FILENO, "%s: errno=%d %s", msg, errno, strerror(errno));\
        _exit(1);                                                             \
    } while (0)

/* ── 各探针实现 ──────────────────────────────────────────────── */

static char ppath(const char *wd, char *out, size_t n, const char *name) {
    return snprintf(out, n, "%s/%s", wd, name);
}

static void t_mkfifo(const char *wd) {
    char p[512];
    ppath(wd, p, sizeof(p), "probe_fifo");
    unlink(p);
    if (mkfifo(p, 0644) != 0) PROBE_FAIL("mkfifo");
}

static void t_hardlink(const char *wd) {
    char src[512], dst[512];
    ppath(wd, src, sizeof(src), "probe_src");
    ppath(wd, dst, sizeof(dst), "probe_link");
    int fd = open(src, O_CREAT | O_WRONLY, 0644);
    if (fd < 0) PROBE_FAIL("open");
    close(fd);
    unlink(dst);
    if (link(src, dst) != 0) PROBE_FAIL("link");
}

static void t_symlink(const char *wd) {
    char src[512], lnk[512];
    ppath(wd, src, sizeof(src), "probe_src");
    ppath(wd, lnk, sizeof(lnk), "probe_sym");
    unlink(lnk);
    if (symlink(src, lnk) != 0) PROBE_FAIL("symlink");
}

static void t_symlink_crossdev(const char *wd) {
    char lnk[512];
    ppath(wd, lnk, sizeof(lnk), "probe_symx");
    unlink(lnk);
    if (symlink("/system", lnk) != 0) PROBE_FAIL("symlink->/system");
}

static void t_af_unix_bind(const char *wd) {
    char p[512];
    ppath(wd, p, sizeof(p), "probe_uds.sock");
    unlink(p);
    int s = socket(AF_UNIX, SOCK_STREAM, 0);
    if (s < 0) PROBE_FAIL("socket");
    struct sockaddr_un addr;
    addr.sun_family = AF_UNIX;
    strncpy(addr.sun_path, p, sizeof(addr.sun_path) - 1);
    if (bind(s, (struct sockaddr *)&addr, sizeof(addr)) != 0) {
        close(s);
        PROBE_FAIL("bind(AF_UNIX file)");
    }
    close(s);
}

/* 所有探针统一签名，无参探针忽略 wd */
#define IGNORE_WD (void)(wd);

static void t_af_unix_abstract(const char *wd) {
    IGNORE_WD
    int s = socket(AF_UNIX, SOCK_STREAM, 0);
    if (s < 0) PROBE_FAIL("socket");
    struct sockaddr_un addr;
    memset(&addr, 0, sizeof(addr));
    addr.sun_family = AF_UNIX;
    addr.sun_path[0] = '\0';
    strcpy(addr.sun_path + 1, "ohos-probe-abstract");
    if (bind(s, (struct sockaddr *)&addr, sizeof(addr)) != 0) {
        close(s);
        PROBE_FAIL("bind(AF_UNIX abstract)");
    }
    close(s);
}

static void t_fork_exec(const char *wd) {
    IGNORE_WD
    pid_t pid = fork();
    if (pid < 0) PROBE_FAIL("fork");
    if (pid == 0) {
        execl("/system/bin/sh", "sh", "-c", "exit 0", (char *)NULL);
        _exit(127); /* exec 失败 */
    }
    int status = 0;
    waitpid(pid, &status, 0);
    if (!WIFEXITED(status) || WEXITSTATUS(status) != 0)
        PROBE_FAIL("fork+exec child status");
}

static void t_openpty(const char *wd) {
    IGNORE_WD
    int mfd, sfd;
#ifdef HAVE_PTY_H
    if (openpty(&mfd, &sfd, NULL, NULL, NULL) != 0) PROBE_FAIL("openpty");
#else
    mfd = posix_openpt(O_RDWR | O_NOCTTY);
    if (mfd < 0) PROBE_FAIL("posix_openpt");
    if (grantpt(mfd) != 0 || unlockpt(mfd) != 0) {
        close(mfd);
        PROBE_FAIL("grantpt/unlockpt");
    }
    sfd = open(ptsname(mfd), O_RDWR | O_NOCTTY);
    if (sfd < 0) { close(mfd); PROBE_FAIL("open pts"); }
#endif
    close(mfd);
    close(sfd);
}

static void t_ptmx_open(const char *wd) {
    IGNORE_WD
    int fd = open("/dev/ptmx", O_RDWR);
    if (fd < 0) PROBE_FAIL("open(/dev/ptmx)");
    close(fd);
}

static void t_chown_self(const char *wd) {
    char p[512];
    ppath(wd, p, sizeof(p), "probe_own");
    int fd = open(p, O_CREAT | O_WRONLY, 0644);
    if (fd < 0) PROBE_FAIL("open");
    close(fd);
    if (chown(p, getuid(), getgid()) != 0) PROBE_FAIL("chown");
}

static void t_getgroups(void) {
    gid_t g[64];
    int n = getgroups(64, g);
    if (n < 0) PROBE_FAIL("getgroups");
}

static void t_sendfile_1m(const char *wd) {
    char src[512], dst[512];
    ppath(wd, src, sizeof(src), "probe_sf_src");
    ppath(wd, dst, sizeof(dst), "probe_sf_dst");
    int fin = open(src, O_CREAT | O_RDWR | O_TRUNC, 0644);
    if (fin < 0) PROBE_FAIL("open src");
    if (ftruncate(fin, 1024 * 1024) != 0) PROBE_FAIL("ftruncate");
    lseek(fin, 0, SEEK_SET);
    int fout = open(dst, O_CREAT | O_RDWR | O_TRUNC, 0644);
    if (fout < 0) PROBE_FAIL("open dst");
    off_t off = 0;
    ssize_t sent = sendfile(fout, fin, &off, 1024 * 1024);
    if (sent != 1024 * 1024) {
        close(fin); close(fout);
        PROBE_FAIL("sendfile");
    }
    close(fin);
    close(fout);
}

static void t_udp_lite(const char *wd) {
    IGNORE_WD
    int s = socket(AF_INET, SOCK_DGRAM, 136 /* IPPROTO_UDPLITE */);
    if (s < 0) PROBE_FAIL("socket(UDPLITE)");
    close(s);
}

static void t_af_inet6(const char *wd) {
    IGNORE_WD
    int s = socket(AF_INET6, SOCK_STREAM, 0);
    if (s < 0) PROBE_FAIL("socket(AF_INET6)");
    close(s);
}

static void t_clock_settime(const char *wd) {
    IGNORE_WD
    struct timespec ts = {0, 0};
    if (clock_settime(CLOCK_MONOTONIC, &ts) != 0) PROBE_FAIL("clock_settime");
}

static void t_setreuid(const char *wd) {
    IGNORE_WD
    if (setreuid((uid_t)-1, (uid_t)-1) != 0) PROBE_FAIL("setreuid(-1,-1)");
}

static void t_sched_setscheduler(const char *wd) {
    IGNORE_WD
    struct sched_param sp = {0};
    if (sched_setscheduler(0, 0 /* SCHED_OTHER */, &sp) != 0)
        PROBE_FAIL("sched_setscheduler");
}

static void t_fcntl_lockf64(const char *wd) {
    char p[512];
    ppath(wd, p, sizeof(p), "probe_lock");
    int fd = open(p, O_CREAT | O_RDWR, 0644);
    if (fd < 0) PROBE_FAIL("open");
    if (lockf(fd, F_LOCK, 8) != 0) { close(fd); PROBE_FAIL("lockf"); }
    lockf(fd, F_ULOCK, 8);
    close(fd);
}

static void t_posix_fallocate(const char *wd) {
    char p[512];
    ppath(wd, p, sizeof(p), "probe_fal");
    int fd = open(p, O_CREAT | O_RDWR, 0644);
    if (fd < 0) PROBE_FAIL("open");
    int rc = posix_fallocate(fd, 0, 1 << 20); /* 返回错误码而非 -1 */
    if (rc != 0) {
        dprintf(STDERR_FILENO, "posix_fallocate: rc=%d %s", rc, strerror(rc));
        close(fd);
        _exit(1);
    }
    close(fd);
}

static void t_locale(const char *wd) {
    IGNORE_WD
    if (setlocale(LC_ALL, "C.UTF-8") == NULL)
        PROBE_FAIL("setlocale(C.UTF-8)");
}

static void t_umask_mktemp_write(const char *wd) {
    const char *home = getenv("HOME");
    if (home == NULL) home = "/data";
    char tpl[512];
    snprintf(tpl, sizeof(tpl), "%s/probe_umask_XXXXXX", home);
    mode_t old = umask(0077);
    char *d = mkdtemp(tpl);
    if (d == NULL) { umask(old); PROBE_FAIL("mkdtemp"); }
    char f[600];
    snprintf(f, sizeof(f), "%s/w.txt", d);
    int fd = open(f, O_CREAT | O_WRONLY, 0666);
    umask(old);
    if (fd < 0) PROBE_FAIL("open in umask077 dir");
    close(fd);
    unlink(f);
    rmdir(d);
}

int main(int argc, char **argv) {
    const char *wd = argc > 1 ? argv[1] : ".";
    g_workdir = wd;
    char wdbuf[512];
    snprintf(wdbuf, sizeof(wdbuf), "%s", wd);

    printf("# HarmonyOS kernel capability probe\n");
    printf("# format: <key> <ok|fail|killed> <detail>\n");

    run_probe("mkfifo", t_mkfifo);
    run_probe("hardlink", t_hardlink);
    run_probe("symlink", t_symlink);
    run_probe("symlink_crossdev", t_symlink_crossdev);
    run_probe("af_unix_bind", t_af_unix_bind);
    run_probe("af_unix_abstract", t_af_unix_abstract);
    run_probe("fork_exec", t_fork_exec);
    run_probe("openpty", t_openpty);
    run_probe("ptmx_open", t_ptmx_open);
    run_probe("chown_self", t_chown_self);
    run_probe("getgroups", t_getgroups);
    run_probe("sendfile_1m", t_sendfile_1m);
    run_probe("udp_lite", t_udp_lite);
    run_probe("af_inet6", t_af_inet6);
    run_probe("clock_settime", t_clock_settime);
    run_probe("setreuid", t_setreuid);
    run_probe("sched_setscheduler", t_sched_setscheduler);
    run_probe("fcntl_lockf64", t_fcntl_lockf64);
    run_probe("posix_fallocate", t_posix_fallocate);
    run_probe("locale_c_utf8", t_locale);
    run_probe("umask_mktemp_write", t_umask_mktemp_write);

    return 0;
}
