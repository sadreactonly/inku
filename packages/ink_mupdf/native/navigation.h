// Read PDF destinations before conversion to URI strings. This preserves null
// XYZ axes and distinguishes a broken page reference from a valid page zero.
typedef struct {
    int page;
    float x, y;
} target;

static fz_rect visible(fz_context *ctx, pdf_obj *page, fz_matrix *matrix)
{
    fz_rect crop;
    pdf_page_obj_transform(ctx, page, &crop, matrix);
    fz_rect bounds = fz_transform_rect(crop, *matrix);
    if (!valid_bounds(bounds))
        invalid(ctx);
    return bounds;
}

static int destination(ink_pdf *pdf, pdf_obj *item, target *result)
{
    fz_context *ctx = pdf->ctx;
    pdf_document *doc = (pdf_document *)pdf->doc;
    pdf_obj *dest = pdf_dict_get(ctx, item, PDF_NAME(Dest));
    if (!dest) {
        pdf_obj *action = pdf_dict_get(ctx, item, PDF_NAME(A));
        if (!pdf_name_eq(ctx, pdf_dict_get(ctx, action, PDF_NAME(S)), PDF_NAME(GoTo)))
            return 0;
        dest = pdf_dict_get(ctx, action, PDF_NAME(D));
    }
    if (pdf_is_string(ctx, dest) || pdf_is_name(ctx, dest))
        dest = pdf_lookup_dest(ctx, doc, dest);
    if (pdf_is_dict(ctx, dest))
        dest = pdf_dict_get(ctx, dest, PDF_NAME(D));
    if (!pdf_is_array(ctx, dest) || pdf_array_len(ctx, dest) < 2)
        return 0;
    pdf_obj *page = pdf_array_get(ctx, dest, 0);
    if (!pdf_is_indirect(ctx, page) ||
        !pdf_name_eq(ctx, pdf_dict_get(ctx, page, PDF_NAME(Type)), PDF_NAME(Page)))
        return 0;
    int index = pdf_lookup_page_number(ctx, doc, page);
    if (index < 0 || index >= pdf->count ||
        pdf_to_num(ctx, pdf_lookup_page_obj(ctx, doc, index)) != pdf_to_num(ctx, page))
        return 0;
    fz_matrix m;
    fz_rect bounds = visible(ctx, page, &m);
    const char *kind = pdf_to_name(ctx, pdf_array_get(ctx, dest, 1));
    fz_point p = {bounds.x0, bounds.y0};
    fz_point raw = fz_transform_point(p, fz_invert_matrix(m));
    if (!strcmp(kind, "FitR")) {
        for (int i = 2; i < 6; i++)
            if (!pdf_is_number(ctx, pdf_array_get(ctx, dest, i)))
                return 0;
        fz_rect box =
            fz_make_rect(pdf_array_get_real(ctx, dest, 2), pdf_array_get_real(ctx, dest, 3),
                         pdf_array_get_real(ctx, dest, 4), pdf_array_get_real(ctx, dest, 5));
        if (!valid_bounds(box))
            return 0;
        box = fz_transform_rect(box, m);
        p = fz_make_point(box.x0, box.y0);
    } else {
        int xyz = !strcmp(kind, "XYZ");
        int x = xyz || !strcmp(kind, "FitV") || !strcmp(kind, "FitBV");
        int y = xyz || !strcmp(kind, "FitH") || !strcmp(kind, "FitBH");
        if (!x && !y && strcmp(kind, "Fit") && strcmp(kind, "FitB"))
            return 0;
        if (pdf_array_len(ctx, dest) < (xyz ? 5 : (x || y ? 3 : 2)))
            return 0;
        pdf_obj *left = x ? pdf_array_get(ctx, dest, 2) : NULL;
        pdf_obj *top = y ? pdf_array_get(ctx, dest, xyz ? 3 : 2) : NULL;
        if ((left && !pdf_is_number(ctx, left)) || (top && !pdf_is_number(ctx, top)))
            return 0;
        if (left)
            raw.x = pdf_to_real(ctx, left);
        if (top)
            raw.y = pdf_to_real(ctx, top);
        p = fz_transform_point(raw, m);
    }
    if (!isfinite(p.x) || !isfinite(p.y))
        return 0;
    result->page = index;
    result->x = fz_clamp((p.x - bounds.x0) / (bounds.x1 - bounds.x0), 0, 1);
    result->y = fz_clamp((p.y - bounds.y0) / (bounds.y1 - bounds.y0), 0, 1);
    return 1;
}

// Fitz's %g is a PDF number (e.g. .25). JSON needs a leading zero.
static void number(fz_context *ctx, fz_buffer *buf, float value)
{
    char digits[64];
    if (!isfinite(value) || value < 0)
        invalid(ctx);
    fz_snprintf(digits, sizeof(digits), "%g", value == 0 ? 0.0 : value);
    if (digits[0] == '.')
        fz_append_byte(ctx, buf, '0');
    fz_append_string(ctx, buf, digits);
}

static void write_target(fz_context *ctx, fz_buffer *buf, target t)
{
    fz_append_printf(ctx, buf, "[%d,", t.page);
    number(ctx, buf, t.x);
    fz_append_byte(ctx, buf, ',');
    number(ctx, buf, t.y);
    fz_append_byte(ctx, buf, ']');
}

static void reset_outline(ink_pdf *pdf)
{
    for (int i = 0; i < 33; i++) {
        pdf_drop_obj(pdf->ctx, pdf->outline[i]);
        pdf->outline[i] = NULL;
    }
    fz_drop_hash_table(pdf->ctx, pdf->visited);
    pdf->visited = NULL;
    pdf->depth = pdf->offset = 0;
}

static void outline(ink_pdf *pdf, fz_buffer *buf, int offset, int limit)
{
    fz_context *ctx = pdf->ctx;
    if (limit < 1 || limit > 64 || offset > 65536)
        invalid(ctx);
    if (!pdf->visited || offset < pdf->offset) {
        reset_outline(pdf);
        pdf->visited = fz_new_hash_table(ctx, 64, sizeof(int), -1, NULL);
        pdf_obj *root = catalog(ctx, (pdf_document *)pdf->doc);
        pdf->outline[0] = pdf_keep_obj(ctx, pdf_dict_getp(ctx, root, "Outlines/First"));
    }
    fz_append_string(ctx, buf, "[[");
    int rows = 0;
    while (pdf->outline[pdf->depth] && rows < limit) {
        int depth = pdf->depth;
        pdf_obj *item = pdf->outline[depth];
        int number = pdf_to_num(ctx, item);
        if (number <= 0 || pdf->offset >= 65536 || fz_hash_find(ctx, pdf->visited, &number))
            invalid(ctx);
        fz_hash_insert(ctx, pdf->visited, &number, pdf);
        if (pdf->offset >= offset) {
            const char *title = pdf_label(ctx, pdf_dict_get(ctx, item, PDF_NAME(Title)));
            if (!title)
                invalid(ctx);
            if (rows++)
                fz_append_byte(ctx, buf, ',');
            fz_append_printf(ctx, buf, "[%d,", depth);
            label(ctx, buf, title);
            fz_append_byte(ctx, buf, ',');
            target t;
            if (destination(pdf, item, &t))
                write_target(ctx, buf, t);
            else
                fz_append_string(ctx, buf, "null");
            fz_append_byte(ctx, buf, ']');
        }
        pdf_obj *child = pdf_dict_get(ctx, item, PDF_NAME(First));
        if (child && depth == 32)
            invalid(ctx);
        if (child)
            pdf->outline[++pdf->depth] = pdf_keep_obj(ctx, child);
        pdf->outline[depth] = pdf_keep_obj(ctx, pdf_dict_get(ctx, item, PDF_NAME(Next)));
        pdf_drop_obj(ctx, item);
        while (pdf->depth && !pdf->outline[pdf->depth])
            --pdf->depth;
        ++pdf->offset;
    }
    fz_append_string(ctx, buf, pdf->outline[pdf->depth] ? "],true]" : "],false]");
}

static void write_box(fz_context *ctx, fz_buffer *buf, fz_rect r, fz_rect bounds)
{
    float coords[] = {r.x0 - bounds.x0, r.y0 - bounds.y0, r.x1 - bounds.x0, r.y1 - bounds.y0};
    for (int i = 0; i < 4; i++) {
        fz_append_byte(ctx, buf, i ? ',' : '[');
        number(ctx, buf, coords[i]);
    }
    fz_append_byte(ctx, buf, ']');
}

static int numeric_array(fz_context *ctx, pdf_obj *array, int length)
{
    if (!pdf_is_array(ctx, array) || pdf_array_len(ctx, array) != length)
        return 0;
    for (int i = 0; i < length; i++)
        if (!pdf_is_number(ctx, pdf_array_get(ctx, array, i)) ||
            !isfinite(pdf_array_get_real(ctx, array, i)))
            return 0;
    return 1;
}

static void links(ink_pdf *pdf, fz_buffer *buf, int index)
{
    fz_context *ctx = pdf->ctx;
    pdf_obj *page = pdf_lookup_page_obj(ctx, (pdf_document *)pdf->doc, index);
    fz_matrix m;
    fz_rect bounds = visible(ctx, page, &m);
    pdf_obj *annots = pdf_dict_get(ctx, page, PDF_NAME(Annots));
    int count = pdf_array_len(ctx, annots), items = 0, boxes = 0;
    if (count > 65536)
        invalid(ctx);
    fz_append_byte(ctx, buf, '[');
    for (int i = 0; i < count; i++) {
        pdf_obj *a = pdf_array_get(ctx, annots, i);
        target t;
        if (!pdf_name_eq(ctx, pdf_dict_get(ctx, a, PDF_NAME(Subtype)), PDF_NAME(Link)) ||
            (pdf_dict_get_int(ctx, a, PDF_NAME(F)) & 35) || !destination(pdf, a, &t))
            continue;
        if (!numeric_array(ctx, pdf_dict_get(ctx, a, PDF_NAME(Rect)), 4))
            continue;
        fz_rect rect = pdf_dict_get_rect(ctx, a, PDF_NAME(Rect));
        if (!valid_bounds(rect))
            continue;
        pdf_obj *q = pdf_dict_get(ctx, a, PDF_NAME(QuadPoints));
        int n = pdf_array_len(ctx, q);
        if (n > 8192)
            invalid(ctx);
        if (q && (!n || n % 8 || !numeric_array(ctx, q, n)))
            continue;
        int emitted = 0;
        for (int j = 0; j < (n ? n : 8); j += 8) {
            fz_rect r = rect;
            if (n) {
                r = fz_empty_rect;
                for (int k = j; k < j + 8; k += 2) {
                    fz_point p = fz_make_point(pdf_array_get_real(ctx, q, k),
                                               pdf_array_get_real(ctx, q, k + 1));
                    r = fz_include_point_in_rect(r, p);
                }
                r = fz_intersect_rect(r, rect);
            }
            r = fz_intersect_rect(fz_transform_rect(r, m), bounds);
            if (!valid_bounds(r))
                continue;
            if (++boxes > 1024)
                invalid(ctx);
            if (!emitted++) {
                if (items >= 256)
                    invalid(ctx);
                if (items++)
                    fz_append_byte(ctx, buf, ',');
                fz_append_byte(ctx, buf, '[');
                write_target(ctx, buf, t);
                fz_append_string(ctx, buf, ",[");
            } else
                fz_append_byte(ctx, buf, ',');
            write_box(ctx, buf, r, bounds);
        }
        if (emitted)
            fz_append_string(ctx, buf, "]]");
    }
    fz_append_byte(ctx, buf, ']');
}
