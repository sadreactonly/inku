cmake_minimum_required(VERSION 3.18)
project(ink_cre LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
find_package(PkgConfig REQUIRED)
pkg_check_modules(CRE_LIBS REQUIRED IMPORTED_TARGET freetype2 zlib libpng libjpeg fribidi)
pkg_check_modules(HARFBUZZ REQUIRED IMPORTED_TARGET harfbuzz>=6)
set(cre "${SOURCE}/crengine")
foreach(option ZSTD CHMLIB ANTIWORD MD4C GIF LIBJPEG LIBPNG LIBWEBP LUNASVG NANOSVG STB_IMAGE MATHML SRELL FONTCONFIG FRIBIDI HARFBUZZ LIBUNIBREAK UTF8PROC)
  set(USE_${option} 0)
endforeach()
set(USE_FREETYPE 1)
set(USE_ZLIB 1)
set(USE_LIBPNG 1)
set(USE_LIBJPEG 1)
set(USE_FRIBIDI 1)
set(USE_HARFBUZZ 1)
set(USE_OWN_MEM_MAN 1)
configure_file("${cre}/include/crsetup.h.cmake" crsetup.h)
file(GLOB sources "${cre}/src/*.cpp")
list(FILTER sources EXCLUDE REGEX "/(crconcurrent|chmfmt|wordfmt|w32utils|xutils|s32utils|crtest|crgui|crskin)\\.cpp$")
# Keep the downloaded revision pristine. Expose CRE's pre-rounding glyph
# advance, and preserve missing TOCs and non-navigable EPUB 3 headings.
macro(ink_replace before after)
  string(FIND "${code}" "${before}" found)
  if(found EQUAL -1)
    message(FATAL_ERROR "Unexpected pinned source in ${name}: ${before}")
  endif()
  string(REPLACE "${before}" "${after}" code "${code}")
endmacro()
function(ink_source name)
  file(READ "${cre}/src/${name}.cpp" code)
  if(name STREQUAL "epubfmt")
    ink_replace("                        // Report xpointer to upper parent(s) that didn't have
                        // one (no <a>) - but stop before the root node
                        LVTocItem * tmp = baseToc;
                        while ( tmp && tmp->getLevel() > 0 && tmp->getXPointer().isNull() ) {
                            tmp->setXPointer(ptr);
                            tmp = tmp->getParent();
                        }" "")
    string(FIND "${code}" "// If still no TOC" start)
    string(FIND "${code}" "// If no pagemap, parse Adobe" stop)
    if(start LESS 0 OR stop LESS_EQUAL start)
      message(FATAL_ERROR "Unexpected spine fallback")
    endif()
    string(SUBSTRING "${code}" 0 ${start} prefix)
    string(SUBSTRING "${code}" ${stop} -1 suffix)
    set(code "${prefix}${suffix}")
  elseif(name STREQUAL "lvimg")
    # Reject placeholder art and check every stream, including data URIs.
    ink_replace("return LVImageSourceRef( new LVDummyImageSource( node, 50, 50 ) );" "return ref;")
    ink_replace("!assume_valid && !img->Decode( NULL )"
                "!img->Decode( NULL ) || img->GetWidth() <= 0 || img->GetHeight() <= 0 ||
                 img->GetWidth() > 8192 || img->GetHeight() > 8192 ||
                 img->GetWidth() > 4194304 / img->GetHeight()")
    # libpng longjmps past the normal row-buffer release on damaged input.
    ink_replace("if (setjmp(png_jmpbuf(png_ptr))) {"
                "unsigned char * volatile pixels = NULL;
    if (setjmp(png_jmpbuf(png_ptr))) {
        free(pixels);")
    ink_replace("storage = (unsigned char *) malloc(image_offset + image_size);"
                "storage = pixels = (unsigned char *) malloc(image_offset + image_size);
        if (!storage) longjmp(png_jmpbuf(png_ptr), 1);")
    ink_replace("free(storage);" "free(storage); pixels = NULL;")
  else()
    set(advance "int chw = word->t.len == 1 ? word->width : w[ offset - word->t.start ] - chx;")
    ink_replace("${advance}" "${advance}
 if (ctxFlags && !chw && offset > word->t.start) *ctxFlags |= 0x08;")
  endif()
  file(CONFIGURE OUTPUT "${CMAKE_CURRENT_BINARY_DIR}/${name}.cpp" CONTENT "${code}" @ONLY)
endfunction()
foreach(name epubfmt lvtinydom lvimg)
  ink_source(${name})
  list(REMOVE_ITEM sources "${cre}/src/${name}.cpp")
  list(APPEND sources "${CMAKE_CURRENT_BINARY_DIR}/${name}.cpp")
endforeach()
add_library(engine STATIC ${sources} "${cre}/qimagescale/qimagescale.cpp")
target_include_directories(engine PUBLIC "${cre}/include" "${CMAKE_CURRENT_BINARY_DIR}")
target_link_libraries(engine PUBLIC PkgConfig::CRE_LIBS PkgConfig::HARFBUZZ)
target_compile_definitions(engine PUBLIC CR_EMULATE_GETTEXT=1)
target_include_directories(engine PRIVATE "${SOURCE}/.." "${cre}/src")
target_compile_definitions(engine PRIVATE XXH_INLINE_ALL)
# HarfBuzz 6 in Debian Bookworm exposes this drawing API under its old name.
if(HARFBUZZ_VERSION VERSION_LESS "7.0")
  target_compile_definitions(engine PRIVATE hb_font_draw_glyph=hb_font_get_glyph_shape)
endif()
target_compile_options(engine PRIVATE -include cstdint)
add_library(ink_cre SHARED bridge.cpp)
target_link_libraries(ink_cre PRIVATE engine)
if(INK_CRE_TEST)
  target_compile_definitions(ink_cre PRIVATE INK_CRE_TEST)
endif()
if(CMAKE_SYSTEM_NAME STREQUAL "Linux")
  target_link_options(ink_cre PRIVATE -Wl,-z,defs)
endif()
if(INK_CRE_TEST)
  add_executable(probe probe.cpp)
  target_link_libraries(probe PRIVATE ink_cre)
endif()
