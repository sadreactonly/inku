#include "bridge.h"
#include "crsetup.h"
#include "lvdocview.h"
#include "epubfmt.h"
#include "lvfntman.h"
#include <algorithm>
#include <cmath>
#include <cstring>
#include <memory>
#include <mutex>
#ifdef INK_CRE_TEST
#include <atomic>
static std::atomic<int> outstanding{0};
#endif
#include "package.h"

// Engine globals are accessed only while holding lock. Destroy the view before
// shutting down FreeType, including on partial open and failed initialization.
struct FontScope {
    ~FontScope() { ShutdownFontManager(); }
};

struct CreBook {
    std::unique_ptr<FontScope> fonts;
    string metadata;
    LVTocItem *nextItem = nullptr;
    int outlineOffset = -1;
    LVDocView view{8, true};
    int count = 0, width = 0, height = 0;
    bool valid(int page) {
        return page >= 0 && page < count && view.IsRendered() &&
               page < view.getPageList()->length();
    }
#ifdef INK_CRE_TEST
    bool failNextLayout = false;
    int calls[9] = {};
#endif

    int paginate(int w, int h, int size) {
        outlineOffset = -1;
        nextItem = nullptr;
        view.Resize(w, h);
        view.setFontSize(size);
        view.Render();
        return view.IsRendered() ? view.getPageCount() : 0;
    }
};

namespace {
std::mutex lock;
std::unique_ptr<CreBook> current;
constexpr int maxPixels = 4096 * 4096;

template <class F> int32_t guarded(CreBook *book, F action) noexcept {
    try {
        std::lock_guard<std::mutex> guard(lock);
        if (!book || book != current.get())
            return CRE_INVALID;
        return action();
    } catch (...) {
        return CRE_INTERNAL;
    }
}
} // namespace

#include "reading.h"
uint32_t cre_version() { return 2; }

int32_t cre_open(const char *path, const char *font, CreBook **out) {
    return cre_open_config(path, font, "Roboto", "", "", 100, out);
}

int32_t cre_open_config(const char *path, const char *font, const char *face, const char *fallback,
                        const char *fallbackFace, int32_t spacing, CreBook **out) try {
    std::lock_guard<std::mutex> guard(lock);
    if (!path || !font || !out)
        return CRE_INVALID;
    *out = nullptr;
    if (current)
        return CRE_BUSY;
    if (!face || !*face || !fallback || !fallbackFace || !!*fallback != !!*fallbackFace ||
        spacing < 50 || spacing > 300)
        return CRE_INVALID;
    auto stream = LVOpenFileStream(path, LVOM_READ);
    if (stream.isNull())
        return CRE_IO;
    if (!DetectEpubFormat(stream))
        return CRE_FORMAT;
    auto zip = LVOpenArchieve(stream);
    if (zip.isNull())
        return CRE_FORMAT;
    if (!zip->OpenStream(U"META-INF/encryption.xml", LVOM_READ).isNull())
        return CRE_LOCKED;
    auto fonts = std::make_unique<FontScope>();
    if (!InitFontManager(lString8()))
        return CRE_FONT;
    if (!fontMan->RegisterFont(lString8(font)))
        return CRE_FONT;
    if (*fallback && strcmp(font, fallback) && !fontMan->RegisterFont(lString8(fallback)))
        return CRE_FONT;
    lString32Collection faces;
    fontMan->getFaceList(faces);
    auto hasFace = [&](const char *name) {
        for (int i = 0; i < faces.length(); i++)
            if (utf8(faces[i]) == name)
                return true;
        return false;
    };
    if (!hasFace(face) || (*fallback && !hasFace(fallbackFace)))
        return CRE_FONT;
    if (*fallback)
        fontMan->SetFallbackFontFaces(lString8(fallbackFace));
    fontMan->SetKerningMode(KERNING_MODE_HARFBUZZ);
    auto metadata = inspectPackage(zip);
    auto next = std::make_unique<CreBook>();
    next->metadata = std::move(metadata);
    next->fonts = std::move(fonts);
    auto &v = next->view;
    v.setDefaultFontFace(lString8(face));
    v.setStatusFontFace(lString8(face));
    v.setDefaultInterlineSpace(spacing);
    v.setViewMode(DVM_PAGES, 1);
    v.setShowCover(false);
    v.setPageHeaderInfo(0);
    v.setPageMargins(lvRect(8, 8, 8, 8));
    v.setBackgroundColor(0xffffff);
    v.setTextColor(0);
    v.setMinFontSize(6);
    v.setMaxFontSize(128);
    v.setStyleSheet(lString8(
        "DocFragment { page-break-before:always; } body,section,div,p,h1,h2,h3 { display:block; } "
        "head,style,script { display:none; } p { margin-bottom:0.4em; } "
        "h1,h2,h3 { font-size:1.3em; margin-bottom:0.6em; }"));
    stream->SetPos(0);
    if (!v.LoadDocument(stream) || v.getDocFormat() != doc_format_epub)
        return CRE_FORMAT;
    current = std::move(next);
    *out = current.get();
    return CRE_OK;
} catch (InvalidBook &) {
    return CRE_FORMAT;
} catch (...) {
    return CRE_INTERNAL;
}

int32_t cre_close(CreBook *book) {
    return guarded(book, [] {
        current.reset();
        return CRE_OK;
    });
}

int32_t cre_layout(CreBook *b, int32_t w, int32_t h, int32_t font, int32_t *count) {
    return guarded(b, [&] {
        if (!count || w < 80 || h < 80 || w > 4096 || h > 4096 || font < 6 || font > 128 ||
            font > h - 16)
            return CRE_LAYOUT;
        const int previous = b->count;
        const int oldFont = b->view.getRequestedFontSize();
        // Never allow an old index to refer to a partially rebuilt page list.
        b->count = 0;
        int pages = 0;
        try {
            pages = b->paginate(w, h, font);
#ifdef INK_CRE_TEST
            if (b->failNextLayout) {
                b->failNextLayout = false;
                pages = 0;
            }
#endif
        } catch (...) {
            // Attempt the same rollback as an empty render.
        }
        if (pages <= 0) {
            if (previous && b->paginate(b->width, b->height, oldFont) == previous)
                b->count = previous;
            return CRE_LAYOUT;
        }
        *count = b->count = pages;
        b->width = w;
        b->height = h;
        return CRE_OK;
    });
}

int32_t cre_render(CreBook *b, int32_t page, double x, double y, double r, double bottom, int32_t w,
                   int32_t h, uint8_t *out, uint32_t size) {
    return guarded(b, [&] {
        if (!b->valid(page) || !out || w <= 0 || h <= 0 || w > maxPixels / h ||
            size < uint32_t(w * h) ||
            !(0 <= x && x < r && r <= b->width && 0 <= y && y < bottom && bottom <= b->height))
            return CRE_INVALID;
#ifdef INK_CRE_TEST
        ++b->calls[0];
#endif
        int left = int(x), top = int(y);
        int sw = int(ceil(r)) - left, sh = int(ceil(bottom)) - top;
        bool direct = x == left && y == top && r == left + w && bottom == top + h;
        LVGrayDrawBuf buffer(sw, sh, 8, direct ? out : nullptr);
        buffer.SetBackgroundColor(0xffffff);
        buffer.SetTextColor(0);
        buffer.Clear(0xffffff);
        // Translate the page origin so CRE clips drawing to the source rectangle.
        lvRect rect(-left, -top, b->width - left, b->height - top);
        auto &v = b->view;
        v.drawPageTo(&buffer, *(*v.getPageList())[page], &rect, b->count, 1, false, false,
                     page == b->count - 1);
        if (!direct) {
            for (int j = 0; j < h; ++j) {
                auto row = buffer.GetScanLine(
                    std::min(sh - 1, int(y - top + (j + .5) * (bottom - y) / h)));
                for (int i = 0; i < w; ++i)
                    out[j * w + i] = row[std::min(sw - 1, int(x - left + (i + .5) * (r - x) / w))];
            }
        }
        return CRE_OK;
    });
}

int32_t cre_text(CreBook *b, int32_t field, int32_t page, char *out, uint32_t size) {
    return guarded(b, [&] {
        if (!out || !size)
            return CRE_INVALID;
        auto &v = b->view;
        lString32 s;
        if (field == CRE_TITLE)
            s = v.getTitle();
        else if (field == CRE_AUTHORS)
            s = v.getAuthors();
        else if (!b->valid(page))
            return CRE_INVALID;
        else if (field == CRE_ANCHOR) {
            auto ptr = v.getPageBookmark(page);
            if (!ptr.isText() || ptr.getOffset() < 0 || ptr.toPoint().y < 0 ||
                v.getBookmarkPage(ptr) != page)
                return CRE_LOCATION;
            s = ptr.toString();
        }
#ifdef INK_CRE_TEST
        else if (field == CRE_TEST_TEXT)
            s = v.getPageText(false, page);
#endif
        else
            return CRE_INVALID;
        auto text = UnicodeToUtf8(s);
        if (uint32_t(text.length()) >= size)
            return CRE_INVALID;
        memcpy(out, text.c_str(), text.length() + 1);
        return CRE_OK;
    });
}

int32_t cre_locate(CreBook *b, const char *anchor, int32_t *page) {
    return guarded(b, [&] {
        if (!b->count || !page || !anchor || *anchor != '/' || strlen(anchor) > 4096)
            return CRE_LOCATION;
        auto &v = b->view;
        ldomXPointer ptr;
        try {
            ptr = checkedPointer(*b, anchor);
        } catch (InvalidLocation &) {
            return CRE_LOCATION;
        }
        int index = v.getBookmarkPage(ptr);
        if (!b->valid(index))
            return CRE_LOCATION;
        *page = index;
        return CRE_OK;
    });
}

#ifdef INK_CRE_TEST
extern "C" int32_t cre_test_fail_layout(CreBook *book) {
    return guarded(book, [&] {
        book->failNextLayout = true;
        return CRE_OK;
    });
}

extern "C" int32_t cre_test_count(int32_t op) try {
    std::lock_guard<std::mutex> guard(lock);
    if (op == -1)
        return outstanding.load() + (current ? 1 : 0);
    return current && op >= 0 && op <= 8 ? current->calls[op] : -1;
} catch (...) {
    return -1;
}

// Observe the laid-out page independently of the saved XPointer.
extern "C" int32_t cre_test_contains(int32_t page, const char *marker) try {
    std::lock_guard<std::mutex> guard(lock);
    if (!current || !current->valid(page) || !marker)
        return -1;
    auto text = UnicodeToUtf8(current->view.getPageText(false, page));
    return strstr(text.c_str(), marker) ? 1 : 0;
} catch (...) {
    return -1;
}
#endif

#ifdef INK_CRE_TEST
#include <condition_variable>
#include <chrono>
namespace {
std::mutex gateMutex;
std::condition_variable gate;
bool pauseNext = false, waiting = false;
void pauseText() {
    std::unique_lock<std::mutex> guard(gateMutex);
    if (!pauseNext)
        return;
    waiting = true;
    gate.wait_for(guard, std::chrono::seconds(5), [] { return !pauseNext; });
    waiting = pauseNext = false;
}
} // namespace
extern "C" void cre_test_pause_text() {
    std::lock_guard<std::mutex> guard(gateMutex);
    pauseNext = true;
}
extern "C" int32_t cre_test_text_waiting() {
    std::lock_guard<std::mutex> guard(gateMutex);
    return waiting;
}
extern "C" void cre_test_resume_text() {
    std::lock_guard<std::mutex> guard(gateMutex);
    pauseNext = false;
    gate.notify_all();
}
#endif

namespace {
// Decode into the returned Gray8 allocation. CRE stores inverse alpha.
struct Preview final : LVImageDecoderCallback {
    uint8_t *pixels;
    int width, height, row = 0;
    bool complete = false;
    void OnStartDecode(LVImageSource *) override {}
    bool OnLineDecoded(LVImageSource *src, int y, lUInt32 *data) override {
        while (row < height && (2LL * row + 1) * src->GetHeight() / (2LL * height) == y) {
            for (int x = 0; x < width; ++x) {
                auto color = data[(2LL * x + 1) * src->GetWidth() / (2LL * width)];
                int gray = (77 * ((color >> 16) & 255) + 150 * ((color >> 8) & 255) +
                            29 * (color & 255) + 128) >>
                           8;
                int transparent = color >> 24;
                pixels[row * width + x] =
                    (gray * (255 - transparent) + 255 * transparent + 127) / 255;
            }
            ++row;
        }
        return true;
    }
    void OnEndDecode(LVImageSource *, bool errors) override { complete = !errors && row == height; }
};

void cover(CreBook &b, int w, int h, uint8_t **out, uint32_t *len) {
    if (w <= 0 || h <= 0 || w > maxPixels / h)
        throw InvalidBook();
    auto stream = b.view.getCoverPageImageStream();
    if (stream.isNull())
        return;
    auto image = LVCreateStreamImageSource(stream);
    if (image.isNull() || !imageSize(image->GetWidth(), image->GetHeight()))
        throw InvalidBook();
    double ratio = std::min(double(w) / image->GetWidth(), double(h) / image->GetHeight());
    w = std::max(1, int(ratio * image->GetWidth()));
    h = std::max(1, int(ratio * image->GetHeight()));
    std::unique_ptr<uint8_t, decltype(&free)> buffer(static_cast<uint8_t *>(malloc(8 + w * h)),
                                                     free);
    if (!buffer)
        throw std::bad_alloc();
    auto bytes = buffer.get();
    for (int i = 0; i < 4; i++) {
        bytes[i] = char(w >> (8 * i));
        bytes[i + 4] = char(h >> (8 * i));
    }
    Preview preview;
    preview.pixels = bytes + 8;
    preview.width = w;
    preview.height = h;
    if (!image->Decode(&preview) || !preview.complete)
        throw InvalidBook();
    *len = 8 + w * h;
#ifdef INK_CRE_TEST
    ++outstanding;
#endif
    *out = buffer.release();
}
} // namespace

void cre_free(void *buffer) {
#ifdef INK_CRE_TEST
    if (buffer)
        --outstanding;
#endif
    free(buffer);
}

int32_t cre_query(CreBook *book, int32_t op, int32_t page, int32_t arg, int32_t flag,
                  const char *token, uint32_t tokenLen, uint8_t **out, uint32_t *len) {
    if (!out || !len)
        return CRE_INVALID;
    *out = nullptr;
    *len = 0;
    return guarded(book, [&]() -> int32_t {
        try {
            auto &b = *book;
            if (op >= CRE_OUTLINE && !b.count)
                return CRE_LAYOUT;
#ifdef INK_CRE_TEST
            if (op > 0 && op <= 8)
                ++b.calls[op];
#endif
            string data;
            switch (op) {
            case CRE_DETAILS:
                data = b.metadata;
                break;
            case CRE_COVER:
                cover(b, page, arg, out, len);
                return CRE_OK;
            case CRE_OUTLINE: {
                if (page < 0 || arg < 1 || arg > 64)
                    return CRE_INVALID;
                vector<string> rows;
                visitOutline(b, page, arg, rows);
                data = array(rows);
                break;
            }
            case CRE_LINKS:
                data = links(b, page, PageMap(b, page));
                break;
            case CRE_PAGE_TEXT:
#ifdef INK_CRE_TEST
                pauseText();
#endif
                data = PageMap(b, page).text();
                break;
            case CRE_CLUSTERS:
                data = clusters(b, page, PageMap(b, page));
                break;
            case CRE_BOUNDARY:
                data = boundary(b, page, arg, flag);
                break;
            case CRE_POSITION:
                if (!token || !tokenLen || tokenLen > 4096)
                    return CRE_LOCATION;
                data = position(b, string(token, tokenLen), flag);
                break;
            default:
                return CRE_INVALID;
            }
            if (data.empty())
                return CRE_OK;
            if (data.size() > 8 * MiB)
                return CRE_FORMAT;
            auto result = static_cast<uint8_t *>(malloc(data.size()));
            if (!result)
                return CRE_INTERNAL;
            memcpy(result, data.data(), data.size());
#ifdef INK_CRE_TEST
            ++outstanding;
#endif
            *out = result;
            *len = uint32_t(data.size());
            return CRE_OK;
        } catch (InvalidLocation &) {
            return CRE_LOCATION;
        } catch (InvalidBook &) {
            return CRE_FORMAT;
        }
    });
}
