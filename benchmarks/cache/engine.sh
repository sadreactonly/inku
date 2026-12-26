engine_bytes() {
    # BusyBox wc may stream the whole library. Use metadata even on
    # firmware where the standalone stat applet is unavailable.
    stat -c %s "$1" 2>/dev/null || ls -ln "$1" | awk '{print $5}'
}

# Called from a fresh launch directory. The parent cache is private to this
# benchmark session and shares the same tmpfs, so no engine copy is needed.
prepare_engine() {
    if [ "$1" = gzip ]; then
        gzip -dc "$src/libflutter_engine.so.gz" > libflutter_engine.so
        chmod 500 libflutter_engine.so
        return
    fi

    cached="$work/cache/$engine_key"
    state=warm
    if [ ! -f "$cached" ] || [ "$(engine_bytes "$cached")" -ne "$engine_size" ]; then
        state=cold
        # An interrupted decode must never become a cache hit.
        part=$(mktemp "$work/cache/pending.XXXXXX")
        gzip -dc "$src/libflutter_engine.so.gz" > "$part"
        [ "$(engine_bytes "$part")" -eq "$engine_size" ] || return 1
        chmod 500 "$part"
        mv -f "$part" "$cached"
    fi
    if [ "$state" != "$1" ]; then
        echo "Expected $1 launch, observed $state" >&2
        return 1
    fi
    ln "$cached" libflutter_engine.so
}
