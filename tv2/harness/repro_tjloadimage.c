#include <stdio.h>
#include <turbojpeg.h>

int main(int argc, char **argv)
{
    int width = 0;
    int height = 0;
    int pixelFormat = TJPF_GRAY;

    if (argc != 2) {
        fprintf(stderr, "Usage: %s input.ppm\n", argv[0]);
        return 2;
    }

    fprintf(stderr, "[+] Calling tjLoadImage with TJPF_GRAY\n");
    fprintf(stderr, "[+] Input: %s\n", argv[1]);

    unsigned char *image = tjLoadImage(
        argv[1], &width, 1, &height, &pixelFormat, 0
    );

    if (image == NULL) {
        fprintf(stderr, "[-] tjLoadImage returned NULL\n");
        return 1;
    }

    fprintf(stderr, "[+] Loaded: %d x %d, pixelFormat=%d\n",
            width, height, pixelFormat);

    tjFree(image);
    fprintf(stderr, "[+] Buffer released\n");
    return 0;
}
