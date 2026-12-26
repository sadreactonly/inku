// Bounded OPF fields that CRE does not expose separately through LVDocView.
#pragma once
#include <algorithm>
#include <string>
#include <vector>
#include <stdexcept>
#include <cstdlib>
#include <cstring>
#include <memory>
#include <set>
#include "lvimg.h"

namespace {
using std::string;
using std::vector;
constexpr size_t MiB = 1024 * 1024;
constexpr int maxUnits = 65536;
struct InvalidBook {};

string utf8(const lString32 &s) {
    auto u = UnicodeToUtf8(s);
    return string(u.c_str(), u.length());
}

string quoted(const string &s) {
    string result = "\"";
    const char *digits = "0123456789abcdef";
    for (unsigned char c : s) {
        if (c < 32) {
            result += "\\u00";
            result += digits[c >> 4];
            result += digits[c & 15];
        } else {
            if (c == '"' || c == '\\')
                result += '\\';
            result += c;
        }
    }
    return result + '"';
}

string array(const vector<string> &items) {
    string s = "[";
    for (auto &item : items) {
        if (s.size() > 1)
            s += ',';
        s += item;
    }
    return s + ']';
}

bool safeName(const string &name) {
    return !name.empty() && name.size() <= 4096 && name.front() != '/' &&
           name.find('\\') == string::npos && name.find(':') == string::npos &&
           ("/" + name + "/").find("/../") == string::npos;
}

bool imageSize(int w, int h) {
    return w > 0 && h > 0 && w <= 8192 && h <= 8192 && w <= 4194304 / h;
}

void checkImage(LVStreamRef stream) {
    if (stream.isNull())
        throw InvalidBook();
    auto source = LVCreateStreamImageSource(stream);
    if (source.isNull() || !imageSize(source->GetWidth(), source->GetHeight()))
        throw InvalidBook();
}

void checkLabel(const lString32 &label) {
    int units = 0;
    for (int i = 0; i < label.length(); ++i) {
        units += label[i] > 0xffff ? 2 : 1;
        if (units > 1024)
            throw InvalidBook();
    }
}

string inspectPackage(LVContainerRef zip) {
    if (zip->GetObjectCount() > 4096)
        throw InvalidBook();
    size_t total = 0;
    std::set<string> names;
    for (int i = 0; i < zip->GetObjectCount(); ++i) {
        const auto *entry = zip->GetObjectInfo(i);
        if (!entry || !entry->GetName() || entry->GetSize() > 16 * MiB)
            throw InvalidBook();
        string path = utf8(lString32(entry->GetName()));
        if (!safeName(path) || !names.insert(path).second)
            throw InvalidBook();
        total += entry->GetSize();
        if (total > 64 * MiB)
            throw InvalidBook();
        if (!entry->GetSize() || path.back() == '/')
            continue;
        auto file = zip->OpenStream(entry->GetName(), LVOM_READ);
        if (file.isNull())
            throw InvalidBook();
        unsigned char sig[8] = {};
        lvsize_t n = 0;
        if (file->Read(sig, std::min<lvsize_t>(8, file->GetSize()), &n) != LVERR_OK)
            throw InvalidBook();
        auto dot = path.find_last_of('.');
        auto suffix = dot == string::npos ? string() : path.substr(dot);
        for (auto &c : suffix)
            if (c >= 'A' && c <= 'Z')
                c += 'a' - 'A';
        if (suffix == ".png" || suffix == ".jpg" || suffix == ".jpeg" ||
            (n >= 2 && sig[0] == 255 && sig[1] == 216) || (n >= 4 && !memcmp(sig, "\x89PNG", 4))) {
            file->SetPos(0);
            checkImage(file);
        }
    }
    auto opf = EpubGetRootFilePath(zip);
    if (!safeName(utf8(opf)))
        throw InvalidBook();
    auto stream = zip->OpenStream(opf.c_str(), LVOM_READ);
    if (stream.isNull() || !stream->GetSize() || stream->GetSize() > MiB)
        throw InvalidBook();
    std::unique_ptr<ldomDocument> doc(LVParseXMLStream(stream));
    if (!doc || !doc->nodeFromXPath(lString32("package")))
        throw InvalidBook();
    string language = "null", publisher = "null";
    vector<string> ids, creators;
    if (auto metadata = doc->nodeFromXPath(lString32("package/metadata"))) {
        for (int i = 0; i < metadata->getChildCount(); ++i) {
            auto item = metadata->getChildNode(i);
            if (!item->isElement())
                continue;
            auto key = utf8(item->getNodeName());
            if (key != "language" && key != "publisher" && key != "identifier" &&
                key != "creator" && key != "contributor")
                continue;
            auto text = item->getText().trim();
            checkLabel(text);
            auto value = utf8(text);
            if (value.empty())
                continue;
            if (key == "language") {
                if (language == "null")
                    language = quoted(value);
            } else if (key == "publisher") {
                if (publisher == "null")
                    publisher = quoted(value);
            } else {
                auto &list = key == "identifier" ? ids : creators;
                if (list.size() >= 64)
                    throw InvalidBook();
                list.push_back(quoted(value));
            }
        }
    }
    return array({language, publisher, array(ids), array(creators)});
}
} // namespace
