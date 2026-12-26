// A store limit alone does not bound temporary structured text or image allocations.
// Track the context's live bytes, limiting incremental growth during feature work.
typedef struct {
    size_t live, ceiling;
} allocation_budget;
typedef union {
    max_align_t alignment;
    size_t bytes;
} allocation_header;

static void *budget_realloc(void *user, void *ptr, size_t n)
{
    allocation_budget *b = user;
    allocation_header *h = ptr ? (allocation_header *)ptr - 1 : NULL;
    size_t base = b->live - (h ? h->bytes : 0);
    if (n > SIZE_MAX - sizeof(*h) || base > SIZE_MAX - n || (b->ceiling && base + n > b->ceiling))
        return NULL;
    h = realloc(h, sizeof(*h) + n);
    if (!h)
        return NULL;
    h->bytes = n;
    b->live = base + n;
    return h + 1;
}
static void *budget_malloc(void *user, size_t n) { return budget_realloc(user, NULL, n); }
static void budget_free(void *user, void *ptr)
{
    if (!ptr)
        return;
    allocation_header *h = (allocation_header *)ptr - 1;
    ((allocation_budget *)user)->live -= h->bytes;
    free(h);
}

#ifdef INK_MUPDF_TEST
#include <stdatomic.h>
#include <pthread.h>
#include <time.h>
static _Atomic int live, calls[7], waiting;
#define TRACK(delta) atomic_fetch_add(&live, delta)
static pthread_mutex_t gate = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t resume = PTHREAD_COND_INITIALIZER;
static int paused = -1;
void ink_pdf_test_pause(int32_t op)
{
    pthread_mutex_lock(&gate);
    paused = op;
    pthread_mutex_unlock(&gate);
}
void ink_pdf_test_resume(void)
{
    pthread_mutex_lock(&gate);
    paused = -1;
    pthread_cond_broadcast(&resume);
    pthread_mutex_unlock(&gate);
}
int32_t ink_pdf_test_waiting(void) { return waiting; }
int32_t ink_pdf_test_count(int32_t op)
{
    if (op == -1)
        return live;
    return op >= 0 && op <= 6 ? atomic_load(&calls[op]) : -1;
}
static void observe(int op)
{
    ++calls[op];
    pthread_mutex_lock(&gate);
    if (paused == op) {
        waiting = 1;
        struct timespec deadline;
        clock_gettime(CLOCK_REALTIME, &deadline);
        deadline.tv_sec += 8;
        while (paused == op && !pthread_cond_timedwait(&resume, &gate, &deadline)) {
        }
        paused = -1;
        waiting = 0;
    }
    pthread_mutex_unlock(&gate);
}
#else
#define TRACK(delta) ((void)0)
#define observe(op) ((void)0)
#endif
