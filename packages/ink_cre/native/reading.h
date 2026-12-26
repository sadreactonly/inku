// Included by bridge.cpp. These helpers run under the bridge's CRE mutex.
#pragma once
#include <hb.h>
#include <limits>
#include <cmath>

namespace {
struct InvalidLocation {};

ldomXPointer checkedPointer(CreBook &b, const string &path) {
    if (path.empty() || path.size() > 4096 || path.front() != '/' ||
        path.find('\0') != string::npos)
        throw InvalidLocation();
    int digits = 0, depth = 0;
    for (unsigned char c : path) {
        if (c == '/' && ++depth > 256)
            throw InvalidLocation();
        digits = c >= '0' && c <= '9' ? digits + 1 : 0;
        if (digits > 9 || c < 32)
            throw InvalidLocation();
    }
    auto encoded = Utf8ToUnicode(lString8(path.c_str()));
    if (utf8(encoded) != path)
        throw InvalidLocation();
    auto p = b.view.getDocument()->createXPointer(encoded);
    if (!p.isText() || p.getOffset() < 0 || p.getOffset() > p.getNode()->getText().length() ||
        p.toString() != encoded || p.toPoint().y < 0)
        throw InvalidLocation();
    return p;
}

// A logical character records its exact CRE source, never an estimated advance.
struct Character {
    ldomNode *node;
    int offset, unit;
    char32_t code;
    bool inserted;
    int end() const { return unit + (code > 0xffff ? 2 : 1); }
};

struct PageMap final : ldomNodeCallback {
    vector<Character> chars;
    int units = 0;
    ldomNode *block = nullptr;
    bool newline = false;
    string separator;
    bool onElement(ldomXPointerEx *p) override {
        auto node = p->getNode();
        if (node->getRendMethod() == erm_invisible)
            return false;
        if (node->getNodeName() == U"br")
            newline = true;
        return true;
    }
    void add(ldomNode *node, int offset, char32_t code, bool inserted = false) {
        if (code == 0xad)
            return; // Discretionary hyphens never enter the logical string.
        if (code > 0x10ffff || (code >= 0xd800 && code <= 0xdfff))
            throw InvalidBook();
        chars.push_back({node, offset, units, code, inserted});
        units = chars.back().end();
        if (units > maxUnits)
            throw InvalidBook();
    }
    void onText(ldomXRange *r) override {
        auto &start = r->getStart();
        auto node = start.getNode();
        auto text = node->getText();
        int from = start.getOffset(), to = r->getEnd().getOffset();
        if (from < 0 || to > text.length())
            throw InvalidBook();
        if (from >= to)
            return;
        auto nextBlock = start.getFinalNode();
        if (!chars.empty() && (newline || block != nextBlock))
            add(node, from, U'\n', true);
        block = nextBlock;
        newline = false;
        for (int i = from; i < to; ++i)
            add(node, i, text[i]);
    }
    PageMap(CreBook &b, int page) {
        if (!b.valid(page))
            throw InvalidBook();
        auto range = b.view.getPageDocumentRange(page);
        if (range.isNull())
            return;
        range->forEach(this);
        if (chars.empty() || page + 1 == b.count)
            return;
        auto last = chars.back();
        ldomXPointerEx next(last.node, last.offset);
        auto source = last.node->getText();
        for (int i = last.offset + 1; i < source.length(); ++i)
            if (source[i] != 0xad)
                return;
        // Traverse intervening tags as well as text. nextVisibleText alone
        // would drop a hard break that falls exactly on the page boundary.
        bool hardBreak = false;
        for (;;) {
            if (!next.firstChild()) {
                while (!next.nextSibling())
                    if (!next.parent())
                        return;
            }
            if (!next.isVisible())
                continue;
            if (next.isText()) {
                if (hardBreak || next.getFinalNode() != block)
                    separator = "\n";
                return;
            }
            if (next.getNode()->getNodeName() == U"br")
                hardBreak = true;
        }
    }
    string text() const {
        lString32 value;
        for (auto c : chars)
            value << c.code;
        return "[" + quoted(utf8(value)) + "," + quoted(separator) + "]";
    }
};

string boxJson(const lvRect &r) {
    return "[" + std::to_string(r.left) + "," + std::to_string(r.top) + "," +
           std::to_string(r.right) + "," + std::to_string(r.bottom) + "]";
}

bool inkBox(CreBook &b, int page, const Character &c, lvRect &r, int *flags = nullptr) {
    if (c.inserted || c.code <= 32 || c.code == 0xa0 || c.code == 0x200b)
        return false;
    if (!ldomXPointer(c.node, c.offset).getRectEx(r, true, flags))
        return false;
    const auto margins = b.view.getPageMargins();
    const int dy = margins.top - (*b.view.getPageList())[page]->start;
    r.left = std::max(0, r.left + margins.left);
    r.right = std::min(b.width, r.right + margins.left);
    r.top = std::max(0, r.top + dy);
    r.bottom = std::min(b.height, r.bottom + dy);
    return r.left < r.right && r.top < r.bottom;
}

bool mark(char32_t c) {
    const auto cat = hb_unicode_general_category(hb_unicode_funcs_get_default(), c);
    return cat == HB_UNICODE_GENERAL_CATEGORY_NON_SPACING_MARK ||
           cat == HB_UNICODE_GENERAL_CATEGORY_SPACING_MARK ||
           cat == HB_UNICODE_GENERAL_CATEGORY_ENCLOSING_MARK || c == 0x200d;
}

string clusters(CreBook &b, int page, const PageMap &map) {
    vector<string> result, boxes;
    int start = 0, end = 0;
    lvRect previous;
    bool hasPrevious = false;
    char32_t prior = 0;
    auto flush = [&] {
        if (start == end)
            return;
        if (result.size() >= 16384)
            throw InvalidBook();
        result.push_back("[" + std::to_string(start) + "," + std::to_string(end) + "," +
                         array(boxes) + "]");
        boxes.clear();
        start = end;
    };
    size_t count = 0;
    for (auto c : map.chars) {
        lvRect r;
        int flags = 0;
        bool visible = inkBox(b, page, c, r, &flags);
        bool same = visible && hasPrevious && r.left == previous.left && r.top == previous.top &&
                    r.bottom == previous.bottom && r.right == previous.right;
        if (!same && !(flags & 0x08) && !mark(c.code) && prior != 0x200d)
            flush();
        if (visible && !same && !(flags & 0x08)) {
            if (++count > 32768)
                throw InvalidBook();
            boxes.push_back(boxJson(r));
            previous = r;
        }
        hasPrevious = visible;
        end = c.end();
        prior = c.code;
    }
    flush();
    return array(result);
}

string destination(ldomNode *node) {
    if (!node)
        return "";
    auto text = node->isText() ? node : node->getFirstTextChild(true);
    if (!text)
        return "";
    ldomXPointerEx p(text, 0);
    while (!p.isVisible() || p.toPoint().y < 0) {
        if (!p.nextVisibleText())
            return "";
        auto ancestor = p.getNode();
        while (ancestor && ancestor != node)
            ancestor = ancestor->getParentNode();
        if (!ancestor)
            return "";
    }
    auto value = utf8(p.toString());
    if (value.size() > 4096)
        throw InvalidLocation();
    return value;
}

string links(CreBook &b, int page, const PageMap &map) {
    vector<string> result;
    ldomNode *last = nullptr, *link = nullptr;
    vector<string> boxes;
    string target;
    int count = 0;
    auto flush = [&] {
        if (!boxes.empty()) {
            if (result.size() >= 256)
                throw InvalidBook();
            result.push_back("[" + quoted(target) + "," + array(boxes) + "]");
            boxes.clear();
        }
    };
    for (auto c : map.chars) {
        if (c.node != last) {
            last = c.node;
            ldomXPointer a;
            auto href = ldomXPointer(c.node, c.offset).getHRef(a);
            if (a.getNode() != link) {
                flush();
                link = a.getNode();
                target.clear();
                if (href.length() > 1 && href[0] == '#' && href.length() <= 4096) {
                    target = destination(b.view.getDocument()->getElementById(href.c_str() + 1));
                }
            }
        }
        lvRect r;
        if (!target.empty() && inkBox(b, page, c, r)) {
            if (++count > 1024)
                throw InvalidBook();
            boxes.push_back(boxJson(r));
        }
    }
    flush();
    return array(result);
}

LVTocItem *successor(LVTocItem *item) {
    if (item->getChildCount())
        return item->getChild(0);
    while (auto parent = item->getParent()) {
        if (item->getIndex() + 1 < parent->getChildCount())
            return parent->getChild(item->getIndex() + 1);
        item = parent;
    }
    return nullptr;
}

// Sequential batches keep just one non-owning cursor, reset on pagination.
void visitOutline(CreBook &book, int offset, int limit, vector<string> &rows) {
    auto item = book.nextItem;
    if (offset != book.outlineOffset) {
        auto root = book.view.getToc();
        item = root && root->getChildCount() ? root->getChild(0) : nullptr;
        for (int i = 0; item && i < offset; i++)
            item = successor(item);
    }
    while (item && int(rows.size()) < limit) {
        int depth = item->getLevel() - 1;
        auto label = item->getName();
        checkLabel(label);
        if (depth < 0 || depth > 32 || label.empty())
            throw InvalidBook();
        auto anchor = destination(item->getXPointer().getNode());
        rows.push_back("[" + std::to_string(depth) + "," + quoted(utf8(label)) + "," +
                       (anchor.empty() ? "null" : quoted(anchor)) + "]");
        item = successor(item);
    }
    book.nextItem = item;
    book.outlineOffset = offset + int(rows.size());
}

// Both representations of a paragraph break use the preceding source
// character. Reflow can move an in-page LF into the inter-page separator.
string boundary(CreBook &b, int page, int offset, bool end) {
    if (!b.valid(page))
        throw InvalidLocation();
    bool previous = end && !offset && page > 0;
    PageMap map(b, previous ? page - 1 : page);
    auto encode = [&](const Character &c, bool newline) {
        auto path = utf8(ldomXPointer(c.node, c.offset).toString());
        string token = string("1") + (end ? "e" : "s") + (newline ? "n" : "t") + path;
        if (token.size() > 4096)
            throw InvalidLocation();
        return quoted(token);
    };
    if (!map.separator.empty() && (previous || (!end && offset == map.units)))
        return encode(map.chars.back(), true);
    // PageText.select can express a soft wrap on either adjoining page.
    // Normalize the start to the right and the exclusive end to the left.
    if (previous && !map.chars.empty())
        return encode(map.chars.back(), false);
    if (!end && offset == map.units && b.valid(page + 1)) {
        PageMap next(b, page + 1);
        if (!next.chars.empty())
            return encode(next.chars.front(), false);
    }
    for (size_t i = 0; i < map.chars.size(); ++i) {
        auto &c = map.chars[i];
        if ((end ? c.end() : c.unit) != offset)
            continue;
        return encode(map.chars[i - c.inserted], c.inserted);
    }
    throw InvalidLocation();
}

string position(CreBook &b, const string &token, bool end) {
    if (token.size() < 4 || token[0] != '1' || token[1] != (end ? 'e' : 's') ||
        (token[2] != 'n' && token[2] != 't'))
        throw InvalidLocation();
    auto p = checkedPointer(b, token.substr(3));
    int guess = b.view.getBookmarkPage(p);
    auto point = [](int page, int unit) {
        return "[" + std::to_string(page) + "," + std::to_string(unit) + "]";
    };
    for (int page : {guess, guess - 1, guess + 1}) {
        if (!b.valid(page))
            continue;
        PageMap map(b, page);
        for (size_t i = 0; i < map.chars.size(); ++i) {
            auto &c = map.chars[i];
            if (c.inserted || c.node != p.getNode() || c.offset != p.getOffset())
                continue;
            if (token[2] == 't')
                return point(page, end ? c.end() : c.unit);
            if (i + 1 < map.chars.size()) {
                auto &lf = map.chars[i + 1];
                if (lf.inserted)
                    return point(page, end ? lf.end() : lf.unit);
            } else if (!map.separator.empty())
                return end ? point(page + 1, 0) : point(page, map.units);
        }
    }
    throw InvalidLocation();
}
} // namespace
