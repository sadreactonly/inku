#include <stdint.h>
#include <string.h>

#ifdef __ARM_NEON
#include <arm_neon.h>

// Exact floor(sum / 255) for all possible weighted sums (0..65025).
static inline uint8x8_t blend8(uint8x8_t dst, uint8x8_t alpha, uint8x8_t ink) {
    uint16x8_t sum = vmull_u8(dst, vmvn_u8(alpha));
    sum = vmlal_u8(sum, ink, alpha);
    uint16x8_t biased = vaddq_u16(sum, vdupq_n_u16(1));
    return vshrn_n_u16(vsraq_n_u16(biased, sum, 8), 8);
}
#endif

// The caller clips both planes before passing their first pixel.
void ink_blit(uint8_t *dst, const uint8_t *alpha, int stride, int pitch,
              int width, int height, int ink) {
    for (int y = 0; y < height; y++) {
        uint8_t *row = dst + y * stride;
        const uint8_t *mask = alpha + y * pitch;
        int x = 0;
#ifdef __ARM_NEON
        const uint8x8_t color = vdup_n_u8((uint8_t)ink);
        for (; x + 16 <= width; x += 16) {
            uint8x16_t a = vld1q_u8(mask + x);
            uint8x16_t d = vld1q_u8(row + x);
            uint8x8_t lo = blend8(vget_low_u8(d), vget_low_u8(a), color);
            uint8x8_t hi = blend8(vget_high_u8(d), vget_high_u8(a), color);
            vst1q_u8(row + x, vcombine_u8(lo, hi));
        }
#endif
        for (; x < width; x++) {
            int a = mask[x];
            if (a == 0) continue;
            row[x] = a == 255 ? ink : (ink*a + row[x]*(255-a))/255;
        }
    }
}

void ink_copy_region(uint8_t *dst, const uint8_t *src, int stride,
                     int width, int height) {
    if (width == stride) {
        memcpy(dst, src, (size_t)width * height);
        return;
    }
    for (int y = 0; y < height; y++)
        memcpy(dst + y * stride, src + y * stride, width);
}

void ink_clear_region(uint8_t *dst, int stride, int width, int height, int gray) {
    if (width == stride) {
        memset(dst, gray, (size_t)width * height);
        return;
    }
    for (int y = 0; y < height; y++)
        memset(dst + y * stride, gray, width);
}

// Keep a lossless copy of the screen for exit. Each 64-byte block is either
// one repeated gray or literal pixels. Never reread slow framebuffer memory.
#include <stdlib.h>
enum { BLOCK = 64 };

uint8_t *ink_save_screen(const uint8_t *display, uint8_t *work, int size) {
    if (size <= 0) return NULL;
    memcpy(work, display, size);
    uint8_t *saved = malloc((size_t)size + ((size_t)size + BLOCK - 1) / BLOCK);
    if (!saved) return NULL;
    uint8_t *out = saved;
    while (size > 0) {
        int n = size < BLOCK ? size : BLOCK;
        if (n > 1 && work[0] == work[n-1] && !memcmp(work, work+1, n-1)) {
            *out++ = 1;
            *out++ = work[0];
        } else {
            *out++ = 0;
            memcpy(out, work, n);
            out += n;
        }
        size -= n;
        work += n;
    }
    return saved;
}

void ink_restore_screen(uint8_t *saved, uint8_t *work, int size) {
    const uint8_t *in = saved;
    while (size > 0) {
        int n = size < BLOCK ? size : BLOCK;
        if (*in++) {
            memset(work, *in++, n);
        } else {
            memcpy(work, in, n);
            in += n;
        }
        size -= n;
        work += n;
    }
    free(saved);
}

// Match Dart's floor-based nearest-neighbor sampler. Precompute columns once
// and copy repeated rows on enlargement. Both planes are packed grayscale.
void ink_scale_gray(const uint8_t *src, uint8_t *dst, int sw, int sh,
                    int dw, int dh) {
    if (sw <= 0 || sh <= 0 || dw <= 0 || dh <= 0) return;
    // Tile wide images to keep scratch space bounded on the ARM stack.
    unsigned columns[512];
    for (int left = 0; left < dw; left += 512) {
        int count = dw - left < 512 ? dw - left : 512;
        for (int x = 0; x < count; ++x)
            columns[x] = (uint64_t)(left + x) * sw / dw;
        int prev = -1;
        for (int y = 0; y < dh; ++y) {
            int sy = (uint64_t)y * sh / dh;
            uint8_t *out = dst + (size_t)y * dw + left;
            const uint8_t *in = src + (size_t)sy * sw;
            if (sy == prev) memcpy(out, out - dw, count);
            else if (sw == dw) memcpy(out, in + left, count);
            else for (int x = 0; x < count; ++x) out[x] = in[columns[x]];
            prev = sy;
        }
    }
}

// Copy a clipped rectangle from a packed thumbnail into the back buffer.
void ink_copy_gray(uint8_t *dst, const uint8_t *src, int stride, int pitch,
                   int width, int height) {
    for (int y = 0; y < height; ++y)
        memcpy(dst + (size_t)y * stride, src + (size_t)y * pitch, width);
}
