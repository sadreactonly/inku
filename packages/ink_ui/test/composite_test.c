#include <stdint.h>
#include <stdio.h>
#include <string.h>

void ink_blit(uint8_t *, const uint8_t *, int, int, int, int, int);
void ink_clear_region(uint8_t *, int, int, int, int);

uint8_t *ink_save_screen(const uint8_t *, uint8_t *, int);
void ink_restore_screen(uint8_t *, uint8_t *, int);

int main(void) {
    uint8_t display[257], work[258];
    for (int mode = 0; mode < 3; mode++) {
        for (int i = 0; i < 257; i++)
            display[i] = mode == 0 || (mode == 1 && (i / 64) % 2) ? 255 : i * 37;
        for (int n = 1; n <= 257; n++) {
            uint8_t *saved = ink_save_screen(display, work, n);
            if (!saved) return 5;
            memset(work, 42, sizeof work);
            ink_restore_screen(saved, work, n);
            if (memcmp(display, work, n) || work[n] != 42) return 6;
        }
    }
    // Every grayscale foreground, background and alpha, with unaligned rows.
    enum { stride = 267, pitch = 259, rows = 256 };
    static uint8_t dst[rows * stride], mask[rows * pitch], expected[rows * stride];
    for (int y = 0; y < rows; y++)
        for (int x = 0; x < 256; x++) mask[y * pitch + x + 1] = x;
    for (int ink = 0; ink < 256; ink++) {
        for (int y = 0; y < rows; y++) {
            memset(dst + y * stride, y, stride);
            memset(expected + y * stride, y, stride);
            for (int a = 0; a < 256; a++)
                expected[y * stride + a + 3] = (ink*a + y*(255-a))/255;
        }
        ink_blit(dst+3, mask+1, stride, pitch, 256, rows, ink);
        if (memcmp(dst, expected, sizeof dst)) return 1;
    }
    for (int width = 1; width <= 47; width++) {
        memset(dst, 91, sizeof dst);
        memset(expected, 91, sizeof expected);
        ink_clear_region(dst+3, stride, width, 7, 12);
        for (int y = 0; y < 7; y++) memset(expected + y*stride + 3, 12, width);
        if (memcmp(dst, expected, sizeof dst)) return 2;
        ink_blit(dst+3, mask+1, stride, pitch, width, 7, 253);
        for (int y = 0; y < 7; y++)
            for (int x = 0; x < width; x++)
                expected[y*stride + x + 3] = (253*x + 12*(255-x))/255;
        if (memcmp(dst, expected, sizeof dst)) return 3;
    }
    ink_clear_region(dst, stride, stride, rows, 200);
    memset(expected, 200, sizeof expected);
    if (memcmp(dst, expected, sizeof dst)) return 4;
    puts("PASS: 16,777,216 grayscale combinations, clipped tails, clears and screen restoration");
}
