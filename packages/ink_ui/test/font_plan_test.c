// Build with INK_SIMULATOR and INK_LINE_PLAN and point INK_FONT at a font.
#include <assert.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

int ink_font_open(void);
void ink_font_close(void);
unsigned char *ink_font_line(const uint32_t *, size_t, int, int, int, int32_t *);
void *ink_font_plan(const uint32_t *, size_t, int, int, int, int32_t *);
int ink_blit_plan(uint8_t *, const void *, int, int, int, int, int);
void ink_blit(uint8_t *, const uint8_t *, int, int, int, int, int);

int main(void) {
    assert(ink_font_open());
    uint32_t text[] = {'1', '2', ' ', 'j', 'f', 'o', 'x', ' ', 'a', 'b', 'c', 0xe9};
    int32_t dims[3], ref[2];
    void *label = ink_font_plan(text, 2, 96, 600, 120, dims);
    unsigned char *mask = ink_font_line(text, 2, 96, 600, 120, ref);
    assert(label && mask && !dims[2] && !memcmp(ref, dims, sizeof ref));
    assert(!memcmp(label, mask, ref[0] * ref[1]));
    free(mask);
    free(label);
    void *plans[2];
    int32_t sizes[2][3];
    for (int i = 0; i < 2; i++) {
        plans[i] = ink_font_plan(text, 12, 32 + 48*i, 600, 120, sizes[i]);
        assert(plans[i] && sizes[i][2] > 0);
    }
    static uint8_t actual[620 * 120], expected[620 * 120];
    for (int n = 0; n < 6; n++) {
        int i = n % 2, clip = n % 3, ink = (n % 3) * 127;
        mask = ink_font_line(text, 12, 32 + 48*i, 600, 120, ref);
        assert(mask && !memcmp(ref, sizes[i], sizeof ref));
        int source = clip * (ref[0] + 1), w = ref[0] - clip, h = ref[1] - clip;
        memset(actual, 173, sizeof actual);
        memset(expected, 173, sizeof expected);
        ink_blit(expected, mask + source, 620, ref[0], w, h, ink);
        assert(ink_blit_plan(actual, plans[i], 620, source, w, h, ink));
        assert(!memcmp(actual, expected, sizeof actual));
        free(mask);
    }
    free(plans[0]);
    free(plans[1]);
    ink_font_close();
}
