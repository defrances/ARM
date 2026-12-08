#include <stdio.h>
#include <unistd.h>

int main(void)
{
#if defined(__aarch64__)
    const char *arch = "aarch64";
#elif defined(__x86_64__)
    const char *arch = "x86_64";
#else
    const char *arch = "other";
#endif
    volatile unsigned i;
    volatile unsigned sum = 0;

    for (i = 0; i < 100000000u; i++) {
        sum += i;
    }
    printf("hello arch=%s pid=%ld checksum=%u\n", arch, (long)getpid(), sum);
    return 0;
}
