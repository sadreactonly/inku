#include "bridge.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>

extern "C" int32_t cre_test_fail_layout(CreBook *);

#define CHECK(expr)                                                                                \
    do {                                                                                           \
        if (!(expr)) {                                                                             \
            fprintf(stderr, "line %d: %s\n", __LINE__, #expr);                                     \
            return 1;                                                                              \
        }                                                                                          \
    } while (0)
int main(int argc, char **argv) {
    CHECK(argc == 4 && cre_version() == 2);
    CreBook *b = nullptr, *other = nullptr;
    CHECK(cre_open("absent.epub", argv[2], &b) == CRE_IO);
    CHECK(cre_open(argv[2], argv[2], &b) == CRE_FORMAT);
    CHECK(!cre_open(argv[1], argv[2], &b));
    CHECK(cre_open(argv[1], argv[2], &other) == CRE_BUSY);
    int count = 0, moved = 0;
    CHECK(!cre_layout(b, 480, 610, 22, &count) && count > 10);
    int page = count * 3 / 4;
    char anchor[4097], text[8192];
    CHECK(!cre_text(b, CRE_ANCHOR, page, anchor, sizeof anchor));
    CHECK(!cre_text(b, CRE_TEST_TEXT, page, text, sizeof text));
    printf("pages=%d page=%d\n", count, page);
    std::vector<uint8_t> pixels(480 * 610), crop(179 * 171);
    CHECK(!cre_render(b, page, 0, 0, 480, 610, 480, 610, pixels.data(), pixels.size()));
    auto file = fopen(argv[3], "wb");
    CHECK(file);
    fprintf(file, "P5\n480 610\n255\n");
    CHECK(fwrite(pixels.data(), 1, pixels.size(), file) == pixels.size());
    CHECK(!fclose(file));
    CHECK(!cre_render(b, page, 51, 101, 230, 272, 179, 171, crop.data(), crop.size()));
    for (int j = 0; j < 171; ++j)
        CHECK(!memcmp(&pixels[(101 + j) * 480 + 51], &crop[j * 179], 179));
    CHECK(!cre_test_fail_layout(b));
    CHECK(cre_layout(b, 800, 800, 14, &count) == CRE_LAYOUT);
    std::vector<uint8_t> restored(pixels.size());
    CHECK(!cre_render(b, page, 0, 0, 480, 610, 480, 610, restored.data(), restored.size()));
    CHECK(restored == pixels);
    CHECK(!cre_layout(b, 360, 610, 30, &count));
    CHECK(!cre_locate(b, anchor, &moved) && moved != page);
    CHECK(!cre_text(b, CRE_TEST_TEXT, moved, text, sizeof text));
    printf("pages=%d page=%d\n", count, moved);
    CHECK(cre_locate(b, "/missing", &moved) == CRE_LOCATION);
    CHECK(!cre_close(b));
    CHECK(!cre_open(argv[1], argv[2], &b));
    CHECK(!cre_layout(b, 480, 610, 22, &count));
    CHECK(!cre_locate(b, anchor, &moved) && moved == page);
    CHECK(!cre_close(b));
    puts("native probe passed");
}
