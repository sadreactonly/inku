// A bounded-memory decoder for a single engine file on firmware without xz.
#include <lzma.h>
#include <stdio.h>

static unsigned char input[65536], output[65536];

int main(void) {
    lzma_stream stream = LZMA_STREAM_INIT;
    lzma_ret result = lzma_stream_decoder(&stream, 16 << 20, LZMA_CONCATENATED);
    while (result == LZMA_OK) {
        if (!stream.avail_in && !feof(stdin)) {
            stream.next_in = input;
            stream.avail_in = fread(input, 1, sizeof input, stdin);
            if (ferror(stdin)) return 1;
        }
        stream.next_out = output;
        stream.avail_out = sizeof output;
        result = lzma_code(&stream, feof(stdin) ? LZMA_FINISH : LZMA_RUN);
        size_t n = sizeof output - stream.avail_out;
        if (fwrite(output, 1, n, stdout) != n) return 1;
    }
    lzma_end(&stream);
    if (result != LZMA_STREAM_END) {
        fprintf(stderr, "XZ decode failed (%d)\n", result);
        return 1;
    }
    return fflush(stdout) != 0;
}
