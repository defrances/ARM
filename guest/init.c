#define _GNU_SOURCE
#include <errno.h>
#include <stdio.h>
#include <string.h>
#include <sys/mount.h>
#include <sys/reboot.h>
#include <sys/utsname.h>
#include <time.h>

static void print_cpuinfo(void)
{
    FILE *cpuinfo = fopen("/proc/cpuinfo", "r");
    char line[512];

    if (cpuinfo == NULL) {
        printf("cpuinfo_open_errno=%d\n", errno);
        return;
    }
    while (fgets(line, sizeof line, cpuinfo) != NULL) {
        if (strstr(line, "model name") != NULL || strstr(line, "flags") != NULL ||
            strstr(line, "CPU implementer") != NULL || strstr(line, "CPU part") != NULL ||
            strstr(line, "Features") != NULL || strstr(line, "Hypervisor") != NULL ||
            strstr(line, "hypervisor") != NULL) {
            fputs(line, stdout);
        }
    }
    fclose(cpuinfo);
}

int main(void)
{
    struct utsname name;
    struct timespec start;
    struct timespec stop;
    volatile unsigned i;
    volatile unsigned sum = 0;
    long elapsed_ms;

    setvbuf(stdout, NULL, _IOLBF, 0);
    if (mount("proc", "/proc", "proc", 0, "") != 0) {
        printf("mount_proc_errno=%d\n", errno);
    }
    if (mount("sysfs", "/sys", "sysfs", 0, "") != 0) {
        printf("mount_sys_errno=%d\n", errno);
    }

    puts("LAB_BOOT_OK");
    if (uname(&name) == 0) {
        printf("UNAME %s %s %s %s\n", name.sysname, name.release, name.version, name.machine);
    }
    print_cpuinfo();

    clock_gettime(CLOCK_MONOTONIC, &start);
    for (i = 0; i < 20000000u; i++) {
        sum += i;
    }
    clock_gettime(CLOCK_MONOTONIC, &stop);
    elapsed_ms = (stop.tv_sec - start.tv_sec) * 1000 + (stop.tv_nsec - start.tv_nsec) / 1000000;
    printf("LOOP checksum=%u elapsed_ms=%ld\n", sum, elapsed_ms);
    puts("LAB_BOOT_DONE");
    fflush(stdout);
    reboot(RB_AUTOBOOT);
    return 0;
}
