// Fitz's XML reader strips namespace prefixes and does not fetch external entities.
typedef struct {
    const char *title, *author, *lang, *publisher;
    const char *ids[64], *people[64];
    int id_count, people_count;
} details;

static int blank(const char *value)
{
    while (value && *value) {
        int c;
        value += fz_chartorune(&c, value);
        if (!fz_is_unicode_whitespace(c) && c != 0xfeff)
            return 0;
    }
    return 1;
}

static void field(fz_context *ctx, details *d, const char *key, const char *value)
{
    if (blank(value))
        return;
    if (!strcmp(key, "title")) {
        if (!d->title)
            d->title = value;
    } else if (!strcmp(key, "language")) {
        if (!d->lang)
            d->lang = value;
    } else if (!strcmp(key, "publisher")) {
        if (!d->publisher)
            d->publisher = value;
    } else if (!strcmp(key, "identifier") || !strcmp(key, "Identifier")) {
        if (d->id_count == 64)
            invalid(ctx);
        d->ids[d->id_count++] = value;
    } else if (!strcmp(key, "creator") || !strcmp(key, "contributor")) {
        if (d->people_count == 64)
            invalid(ctx);
        d->people[d->people_count++] = value;
        if (!d->author && !strcmp(key, "creator"))
            d->author = value;
    }
}

static fz_xml *read_xmp(fz_context *ctx, pdf_obj *ref)
{
    if (!pdf_is_stream(ctx, ref))
        return NULL;
    fz_buffer *data = NULL;
    fz_stream *stream = NULL;
    fz_xml *xml = NULL;
    fz_var(stream);
    fz_var(data);
    fz_var(xml);
    fz_try(ctx)
    {
        if (pdf_dict_get_int64(ctx, ref, PDF_NAME(Length)) > MIB)
            invalid(ctx);
        stream = pdf_open_stream(ctx, ref);
        data = fz_new_buffer(ctx, 4096);
        unsigned char chunk[4096];
        size_t n;
        while ((n = fz_read(ctx, stream, chunk, sizeof(chunk))) != 0) {
            if (fz_buffer_storage(ctx, data, NULL) + n > MIB)
                invalid(ctx);
            fz_append_data(ctx, data, chunk, n);
        }
        xml = fz_parse_xml(ctx, data, 0);
    }
    fz_always(ctx)
    {
        fz_drop_stream(ctx, stream);
        fz_drop_buffer(ctx, data);
    }
    fz_catch(ctx) { fz_report_error(ctx); } // An invalid optional packet leaves Info usable.
    return xml;
}

static void values(fz_context *ctx, fz_buffer *buf, const char **list, int count)
{
    fz_append_byte(ctx, buf, '[');
    for (int i = 0; i < count; i++) {
        if (i)
            fz_append_byte(ctx, buf, ',');
        label(ctx, buf, list[i]);
    }
    fz_append_byte(ctx, buf, ']');
}

static const char *pdf_label(fz_context *ctx, pdf_obj *obj)
{
    if (!pdf_is_string(ctx, obj) || !pdf_to_str_len(ctx, obj))
        return NULL;
    if (pdf_to_str_len(ctx, obj) > 4096)
        invalid(ctx);
    const char *v = pdf_to_text_string(ctx, obj);
    return blank(v) ? NULL : v;
}

static void information(ink_pdf *pdf, fz_buffer *buf)
{
    fz_context *ctx = pdf->ctx;
    pdf_document *doc = (pdf_document *)pdf->doc;
    pdf_obj *info = pdf_dict_get(ctx, pdf_trailer(ctx, doc), PDF_NAME(Info));
    pdf_obj *root = catalog(ctx, doc);
    details d = {0};
    d.title = pdf_label(ctx, pdf_dict_get(ctx, info, PDF_NAME(Title)));
    d.author = pdf_label(ctx, pdf_dict_get(ctx, info, PDF_NAME(Author)));
    d.lang = pdf_label(ctx, pdf_dict_gets(ctx, root, "Lang"));
    fz_xml *xml = read_xmp(ctx, pdf_dict_get(ctx, root, PDF_NAME(Metadata)));
    fz_try(ctx)
    {
        for (fz_xml *desc = fz_xml_find_dfs(xml, "Description", NULL, NULL); desc;
             desc = fz_xml_find_next_dfs(desc, "Description", NULL, NULL)) {
            for (fz_xml *node = fz_xml_down(desc); node; node = fz_xml_next(node)) {
                const char *key = fz_xml_tag(node);
                if (!key)
                    continue;
                for (fz_xml *v = fz_xml_down(node); v; v = fz_xml_next(v)) {
                    field(ctx, &d, key, fz_xml_text(v));
                    for (fz_xml *li = fz_xml_find_down(v, "li"); li;
                         li = fz_xml_find_next(li, "li"))
                        field(ctx, &d, key, fz_xml_text(fz_xml_down(li)));
                }
            }
        }
        if (!d.people_count && d.author)
            d.people[d.people_count++] = d.author;
        fz_append_byte(ctx, buf, '[');
        const char *basic[] = {d.title, d.author, d.lang, d.publisher};
        for (int i = 0; i < 4; i++) {
            label(ctx, buf, basic[i]);
            fz_append_byte(ctx, buf, ',');
        }
        values(ctx, buf, d.ids, d.id_count);
        fz_append_byte(ctx, buf, ',');
        values(ctx, buf, d.people, d.people_count);
        fz_append_string(
            ctx, buf, fz_has_permission(ctx, pdf->doc, FZ_PERMISSION_COPY) ? ",true]" : ",false]");
    }
    fz_always(ctx) { fz_drop_xml(ctx, xml); }
    fz_catch(ctx) { fz_rethrow(ctx); }
}

static void check_image(fz_context *ctx, pdf_obj *obj, int mask)
{
    int w = pdf_dict_get_int(ctx, obj, PDF_NAME(Width)),
        h = pdf_dict_get_int(ctx, obj, PDF_NAME(Height));
    int64_t length = pdf_dict_get_int64(ctx, obj, PDF_NAME(Length));
    if (!pdf_is_stream(ctx, obj) || w < 1 || h < 1 || w > 4096 || h > 4096 || w > 2097152 / h ||
        length < 1 || length > 8 * MIB)
        invalid(ctx);
    pdf_obj *alpha = pdf_dict_get(ctx, obj, PDF_NAME(SMask));
    if (!pdf_is_dict(ctx, alpha))
        alpha = pdf_dict_get(ctx, obj, PDF_NAME(Mask));
    if (pdf_is_dict(ctx, alpha)) {
        if (mask)
            invalid(ctx);
        check_image(ctx, alpha, 1);
    }
}

static void thumbnail(ink_pdf *pdf, fz_buffer *buf, int width, int height)
{
    fz_context *ctx = pdf->ctx;
    pdf_document *doc = (pdf_document *)pdf->doc;
    if (width < 1 || height < 1 || (unsigned)width > PIXEL_LIMIT / height)
        invalid(ctx);
    pdf_obj *page = pdf_lookup_page_obj(ctx, doc, 0);
    pdf_obj *thumb = pdf_dict_gets(ctx, page, "Thumb");
    if (!thumb)
        return;
    // Fitz may cache a padded tile even when the codec warns on first use.
    if (pdf->bad_thumb)
        invalid(ctx);
    fz_flush_warnings(ctx);
    pdf->decode_warning = 0;
    check_image(ctx, thumb, 0);
    fz_image *image = NULL;
    fz_pixmap *pix = NULL;
    fz_device *dev = NULL;
    fz_var(image);
    fz_var(pix);
    fz_var(dev);
    fz_try(ctx)
    {
        image = pdf_load_image(ctx, doc, thumb);
        if (!image || image->w <= 0 || image->h <= 0 || image->w > 2097152 / image->h)
            invalid(ctx);
        double scale = fmin((double)width / image->w, (double)height / image->h);
        int w = fz_maxi(1, (int)(scale * image->w)), h = fz_maxi(1, (int)(scale * image->h));
        fz_resize_buffer(ctx, buf, 8 + w * h);
        fz_append_int32_le(ctx, buf, w);
        fz_append_int32_le(ctx, buf, h);
        buf->len += w * h;
        pix = fz_new_pixmap_with_data(ctx, fz_device_gray(ctx), w, h, NULL, 0, w, buf->data + 8);
        fz_clear_pixmap_with_value(ctx, pix, 255);
        dev = fz_new_draw_device(ctx, fz_identity, pix);
        // /Thumb is an independent preview, already in display orientation.
        fz_matrix transform = fz_scale(w, h);
        if (image->mask)
            fz_clip_image_mask(ctx, dev, image->mask, transform, fz_infinite_rect);
        fz_fill_image(ctx, dev, image, transform, 1, fz_default_color_params);
        if (image->mask)
            fz_pop_clip(ctx, dev);
        fz_close_device(ctx, dev);
        fz_flush_warnings(ctx);
        // Some image codecs report truncation and pad the remaining samples.
        if (pdf->decode_warning)
            invalid(ctx);
    }
    fz_always(ctx)
    {
        fz_drop_device(ctx, dev);
        fz_drop_pixmap(ctx, pix);
        fz_drop_image(ctx, image);
    }
    fz_catch(ctx) { fz_rethrow(ctx); }
}
