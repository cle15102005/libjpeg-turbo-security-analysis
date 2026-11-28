#define _GNU_SOURCE

#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <stddef.h>
#include <unistd.h>
#include <fcntl.h>
#include <string.h>
#include <limits.h>

#include <turbojpeg.h>
#ifdef USE_HONGGFUZZ
#include "libhfuzz.h"
#endif

#define MAX_INPUT_SIZE (1024 * 1024)
#ifndef TJLOAD_PIXEL_FORMAT
#define TJLOAD_PIXEL_FORMAT TJPF_GRAY
#endif

static void process_input(const uint8_t *data, size_t size)
{
    char filename[] = "/tmp/tjloadimage_XXXXXX";
    int fd;
    size_t written = 0;
    unsigned char *image = NULL;

    int width = 0;
    int height = 0;
    int pixelFormat = TJLOAD_PIXEL_FORMAT;

    if (data == NULL || size == 0 || size > MAX_INPUT_SIZE)
        return;

    fd = mkstemp(filename);
    if (fd < 0)
        return;

    while (written < size) {
        ssize_t n = write(fd, data + written, size - written);

        if (n <= 0) {
            close(fd);
            unlink(filename);
            return;
        }

        written += (size_t)n;
    }

    close(fd);

    image = tjLoadImage(
        filename, &width, 1, &height, &pixelFormat, 0
    );

    if (image != NULL)
        tjFree(image);

    unlink(filename);
}

#ifndef USE_HONGGFUZZ

__AFL_FUZZ_INIT();

int main(void)
{
    unsigned char *input = __AFL_FUZZ_TESTCASE_BUF;

    while (__AFL_LOOP(1000)) {
        size_t size = __AFL_FUZZ_TESTCASE_LEN;
        process_input(input, size);
    }

    return 0;
}

#endif

#ifdef USE_HONGGFUZZ

int main(void)
{
    const uint8_t *input = NULL;
    size_t size = 0;

    for (;;) {
        HF_ITER(&input, &size);
        process_input(input, size);
    }

    return 0;
}

#endif
