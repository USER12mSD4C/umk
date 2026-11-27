sc.true
#import <io>
#import <mem>
#import <string>
#import <syscall>
#import <args>
#import <fileio>
#import <vector>
#import <unistd>
#import <process>
#import <signal>

const MAX_LINE = 4096;
const MAX_NAME = 256;
const UMK_HASH_HEX = 33;
const UMK_EXPAND_MAX_DEPTH = 32;
const COLOR_RED = 1;
const COLOR_GREEN = 2;
const COLOR_YELLOW = 3;
const JOB_RULE = 0;
const JOB_FILE = 1;

struct Flag version 1 {
    u8 name[MAX_NAME] version 1;
    i64 type version 1;
    StrVec commands version 1;
    Flag* next version 1;
}

struct Rule version 1 {
    u8* target version 1;
    StrVec deps version 1;
    StrVec commands version 1;
    Rule* next version 1;
}

struct Command version 1 {
    u8 name[MAX_NAME] version 1;
    StrVec commands version 1;
    Flag* flags version 1;
    Command* next version 1;
}

struct Variable version 1 {
    u8 name[MAX_NAME] version 1;
    u8* value version 1;
    Variable* next version 1;
}

struct Job version 1 {
    u8* target version 1;
    Rule* rule version 1;
    i64 kind version 1;
    StrVec deps version 1;
    StrVec pre_commands version 1;
    StrVec final_cmds version 1;
    i64 deps_remaining version 1;
    i64 forced version 1;
    i64 state version 1;
    i64 queued version 1;
    i64 pid version 1;
    Job* next version 1;
    Job* ready_next version 1;
}

struct CacheEntry version 1 {
    u8* path version 1;
    u8 hash[UMK_HASH_HEX] version 1;
    CacheEntry* next version 1;
}

struct RuntimeHash version 1 {
    u8* path version 1;
    u8 hash[UMK_HASH_HEX] version 1;
    RuntimeHash* next version 1;
}

struct UmkHash version 1 {
    u64 h0 version 1;
    u64 h1 version 1;
    u64 len version 1;
    u8 buf[16] version 1;
    u64 buflen version 1;
}

struct UmkCtx version 1 {
    Rule* rules version 1;
    Command* commands version 1;
    Variable* variables version 1;
    CacheEntry* cache version 1;
    RuntimeHash* rt_hashes version 1;
    u64* global_flags version 1;
    u64 global_flag_count version 1;
    i64 use_color version 1;
    i64 dry_run version 1;
    i64 parallel_jobs version 1;
    i64 parallel_auto version 1;
    i64 j_from_cmdline version 1;
    Job* all_jobs version 1;
    Job* ready_head version 1;
    Job* ready_tail version 1;
    u64 ready_queue_size version 1;
    i64 jobs_running version 1;
    i64 build_failed version 1;
    volatile i64 interrupted version 1;
    StrVec done_commands version 1;
}

sect.umk_global
UmkCtx* active_ctx = 0;
EOS

fn ptr_to_u64(u8* p) -> u64 {
    return((u64)p);
}

fn alloc_bytes(u64 size) -> u8* {
    void* p = malloc(size);
    if (p == null) {
        process_exit(1);
        return(null);
    }
    return((u8*)p);
}

fn alloc_u64_array(u64 count) -> u64* {
    void* p = malloc(count * sizeof(u64));
    if (p == null) {
        process_exit(1);
        return(null);
    }
    u64* r = (u64*)p;
    memset((u8*)r, 0, count * sizeof(u64));
    return(r);
}

fn alloc_cache_entry() -> CacheEntry* {
    void* p = malloc(sizeof(CacheEntry));
    if (p == null) {
        process_exit(1);
        return(null);
    }
    CacheEntry* r = p;
    memset((u8*)r, 0, sizeof(CacheEntry));
    return(r);
}

fn alloc_runtime_hash() -> RuntimeHash* {
    void* p = malloc(sizeof(RuntimeHash));
    if (p == null) {
        process_exit(1);
        return(null);
    }
    RuntimeHash* r = p;
    memset((u8*)r, 0, sizeof(RuntimeHash));
    return(r);
}

fn alloc_variable() -> Variable* {
    void* p = malloc(sizeof(Variable));
    if (p == null) {
        process_exit(1);
        return(null);
    }
    Variable* r = p;
    memset((u8*)r, 0, sizeof(Variable));
    return(r);
}

fn alloc_flag() -> Flag* {
    void* p = malloc(sizeof(Flag));
    if (p == null) {
        process_exit(1);
        return(null);
    }
    Flag* r = p;
    memset((u8*)r, 0, sizeof(Flag));
    return(r);
}

fn alloc_command() -> Command* {
    void* p = malloc(sizeof(Command));
    if (p == null) {
        process_exit(1);
        return(null);
    }
    Command* r = p;
    memset((u8*)r, 0, sizeof(Command));
    return(r);
}

fn alloc_rule() -> Rule* {
    void* p = malloc(sizeof(Rule));
    if (p == null) {
        process_exit(1);
        return(null);
    }
    Rule* r = p;
    memset((u8*)r, 0, sizeof(Rule));
    return(r);
}

fn alloc_job() -> Job* {
    void* p = malloc(sizeof(Job));
    if (p == null) {
        process_exit(1);
        return(null);
    }
    Job* r = p;
    memset((u8*)r, 0, sizeof(Job));
    return(r);
}

fn dup_cstr(u8* s) -> u8* {
    u64 len = strlen(s);
    u8* p = alloc_bytes(len + 1);
    memcpy(p, s, len + 1);
    return(p);
}

fn strvec_get(StrVec* v, u64 idx) -> u8* {
    u64* arr = (u64*)v->items;
    return((u8*)arr[idx]);
}

fn write_fd_string(i64 fd, u8* s) {
    sys_write((u64)fd, s, strlen(s));
}

fn write_fd_char(i64 fd, u8 c) {
    u8 tmp[1];
    tmp[0] = c;
    sys_write((u64)fd, tmp*adr, 1);
}

fn eprintf(u8* fmt, u64 a1, u64 a2, u64 a3) {
    u8 buf[MAX_LINE + 256];
    snprintf(buf*adr, MAX_LINE + 256, fmt, a1, a2, a3);
    write_fd_string(2, buf*adr);
}

fn is_space_char(u8 c) -> i64 {
    if (c == 32 || c == 9 || c == 10 || c == 11 || c == 12 || c == 13) {
        return(1);
    }
    return(0);
}

fn is_blank(u8* s) -> i64 {
    u64 i = 0;
    while (s[i] != 0) {
        if (is_space_char(s[i]) == 0) {
            return(0);
        }
        i = i + 1;
    }
    return(1);
}

fn trim(u8* str) {
    u64 start = 0;
    while (str[start] != 0 && is_space_char(str[start]) == 1) {
        start = start + 1;
    }
    if (str[start] == 0) {
        str[0] = 0;
        return;
    }
    u64 end = start;
    while (str[end] != 0) {
        end = end + 1;
    }
    end = end - 1;
    while (end > start && is_space_char(str[end]) == 1) {
        end = end - 1;
    }
    u64 len = end - start + 1;
    u64 i = 0;
    while (i < len) {
        str[i] = str[start + i];
        i = i + 1;
    }
    str[len] = 0;
}

fn starts_with(u8* s, u8* prefix, u64 n) -> i64 {
    if (strncmp(s, prefix, n) == 0) {
        return(1);
    }
    return(0);
}

fn ends_with(u8* s, u8* suffix) -> i64 {
    u64 slen = strlen(s);
    u64 xlen = strlen(suffix);
    if (xlen > slen) {
        return(0);
    }
    if (strcmp(s + slen - xlen, suffix) == 0) {
        return(1);
    }
    return(0);
}

fn has_space_or_tab(u8* s) -> i64 {
    u64 i = 0;
    while (s[i] != 0) {
        if (s[i] == 32 || s[i] == 9) {
            return(1);
        }
        i = i + 1;
    }
    return(0);
}

fn is_digit_char(u8 c) -> i64 {
    if (c >= 48 && c <= 57) {
        return(1);
    }
    return(0);
}

fn is_alpha_char(u8 c) -> i64 {
    if ((c >= 65 && c <= 90) || (c >= 97 && c <= 122) || c == 95) {
        return(1);
    }
    return(0);
}

fn is_alnum_char(u8 c) -> i64 {
    if (is_digit_char(c) == 1 || is_alpha_char(c) == 1) {
        return(1);
    }
    return(0);
}

fn has_word(u8* s, u8* word) -> i64 {
    u64 wlen = strlen(word);
    u64 i = 0;
    while (s[i] != 0) {
        while (s[i] != 0 && is_space_char(s[i]) == 1) {
            i = i + 1;
        }
        u64 start = i;
        while (s[i] != 0 && is_space_char(s[i]) == 0) {
            i = i + 1;
        }
        if ((i - start) == wlen && memcmp(s + start, word, wlen) == 0) {
            return(1);
        }
    }
    return(0);
}

fn contains_percent(u8* s) -> i64 {
    u64 i = 0;
    while (s[i] != 0) {
        if (s[i] == 37) {
            return(1);
        }
        i = i + 1;
    }
    return(0);
}

fn isatty_stderr() -> i64 {
    u8 buf[256];
    u64 arg = ptr_to_u64(buf*adr);
    u64 ret = sys_ioctl(2, 0x5401, arg);
    if (syscall_error(ret) == 1) {
        return(0);
    }
    return(1);
}

fn write_ansi_color(i64 fd, i64 color) {
    u8 seq[6];
    seq[0] = 27;
    seq[1] = 91;
    if (color == COLOR_RED) {
        seq[2] = 51;
        seq[3] = 49;
    } else if (color == COLOR_GREEN) {
        seq[2] = 51;
        seq[3] = 50;
    } else {
        seq[2] = 51;
        seq[3] = 51;
    }
    seq[4] = 109;
    seq[5] = 0;
    sys_write((u64)fd, seq*adr, 5);
}

fn write_ansi_reset(i64 fd) {
    u8 seq[5];
    seq[0] = 27;
    seq[1] = 91;
    seq[2] = 51;
    seq[3] = 48;
    seq[4] = 109;
    sys_write((u64)fd, seq*adr, 4);
}

fn print_color(UmkCtx* ctx, i64 color, u8* msg) {
    if (ctx->use_color == 1 && isatty_stderr() == 1) {
        write_ansi_color(2, color);
        write_fd_string(2, msg);
        write_ansi_reset(2);
        write_fd_char(2, 10);
    } else {
        write_fd_string(2, msg);
        write_fd_char(2, 10);
    }
}

fn print_usage_fd(i64 fd) {
    u8* s = "Usage: umk [options] <target> [flags...]\nOptions:\n  -j N, -jN, --jobs N, --jobs=N   Run N jobs in parallel\n  --jobs auto                      Set job count to CPU count\n  -n, --dry-run                    Show commands without executing\n  --no-color                       Disable colored output\n  -h, --help                       Show this help\n  -v, --version                    Show version\n\nFlags after the target are passed to UMK command flags.\n";
    sys_write((u64)fd, s, strlen(s));
}

fn print_usage_stdout() {
    print_usage_fd(1);
}

fn print_usage_stderr() {
    print_usage_fd(2);
}

fn print_version_stdout() {
    write_fd_string(1, "umk 2.0.0\n");
}

fn hex_digit(u8 v) -> u8 {
    if (v < 10) {
        return((u8)(v + 48));
    }
    return((u8)(v + 87));
}

fn rotl64(u64 x, u64 r) -> u64 {
    return((x << r) | (x >> (64 - r)));
}

fn fmix64(u64 k) -> u64 {
    k = k ^ (k >> 33);
    k = k * 0xff51afd7ed558ccd;
    k = k ^ (k >> 33);
    k = k * 0xc4ceb9fe1a85ec53;
    k = k ^ (k >> 33);
    return(k);
}

fn read_le64(u8* p) -> u64 {
    u64 v = 0;
    u64 i = 0;
    while (i < 8) {
        v = v | (((u64)p[i]) << (i * 8));
        i = i + 1;
    }
    return(v);
}

fn umk_hash_block(UmkHash* h, u8* p) {
    u64 x0 = read_le64(p);
    u64 x1 = read_le64(p + 8);
    h->h0 = h->h0 ^ x0;
    h->h0 = rotl64(h->h0, 31);
    h->h0 = h->h0 * 0x9E3779B185EBCA87;
    h->h1 = h->h1 ^ x1;
    h->h1 = rotl64(h->h1, 29);
    h->h1 = h->h1 * 0xC2B2AE3D27D4EB4F;
    u64 t = h->h0 + h->h1;
    h->h0 = h->h0 ^ rotl64(t, 17);
    h->h1 = h->h1 ^ rotl64(t, 37);
    h->h0 = h->h0 + h->h1 * 0x165667B19E3779F9;
    h->h1 = h->h1 + h->h0 * 0x85EBCA77C2B2AE63;
}

fn umk_hash_init(UmkHash* h) {
    h->h0 = 0x9E3779B185EBCA87;
    h->h1 = 0xC2B2AE3D27D4EB4F;
    h->len = 0;
    h->buflen = 0;
}

fn umk_hash_update(UmkHash* h, u8* data, u64 n) {
    u8* p = data;
    h->len = h->len + n;
    if (h->buflen > 0) {
        while (n > 0 && h->buflen < 16) {
            h->buf[h->buflen] = p[0];
            h->buflen = h->buflen + 1;
            p = p + 1;
            n = n - 1;
        }
        if (h->buflen == 16) {
            umk_hash_block(h, h->buf*adr);
            h->buflen = 0;
        }
    }
    while (n >= 16) {
        umk_hash_block(h, p);
        p = p + 16;
        n = n - 16;
    }
    if (n > 0) {
        memcpy(h->buf*adr, p, n);
        h->buflen = n;
    }
}

fn umk_hash_final(UmkHash* h, u8* out) {
    u8 pad[16];
    memset(pad*adr, 0, 16);
    if (h->buflen > 0) {
        memcpy(pad*adr, h->buf*adr, h->buflen);
    }
    pad[h->buflen] = 0x80;
    umk_hash_block(h, pad*adr);
    u8 lenblk[16];
    memset(lenblk*adr, 0, 16);
    u64 i = 0;
    while (i < 8) {
        lenblk[i] = (u8)((h->len >> (i * 8)) & 0xFF);
        i = i + 1;
    }
    lenblk[8] = 0xA5;
    umk_hash_block(h, lenblk*adr);
    h->h0 = h->h0 ^ h->len;
    h->h1 = h->h1 ^ (h->len * 0x27D4EB2F165667C5);
    h->h0 = fmix64(h->h0);
    h->h1 = fmix64(h->h1);
    h->h0 = h->h0 ^ h->h1;
    h->h1 = h->h1 ^ h->h0;
    u8 raw[16];
    i = 0;
    while (i < 8) {
        raw[i] = (u8)((h->h0 >> (i * 8)) & 0xFF);
        raw[8 + i] = (u8)((h->h1 >> (i * 8)) & 0xFF);
        i = i + 1;
    }
    i = 0;
    while (i < 16) {
        u8 b = raw[i];
        u8 hi = (u8)(b / 16);
        u8 lo = (u8)(b % 16);
        out[i * 2] = hex_digit(hi);
        out[i * 2 + 1] = hex_digit(lo);
        i = i + 1;
    }
    out[32] = 0;
}

fn umk_hash_file(u8* path, u8* out) -> i64 {
    stat st;
    u64 sr = sys_stat(path, st*adr);
    if (syscall_error(sr) == 1) {
        return(-1);
    }
    if ((st.st_mode & 0xF000) != 0x8000) {
        return(-1);
    }
    i64 fd = file_open(path, O_RDONLY, 0);
    if (syscall_error((u64)fd) == 1) {
        return(-1);
    }
    UmkHash h;
    umk_hash_init(h*adr);
    u8* buf = alloc_bytes(65536);
    i64 ok = 1;
    while (1) {
        i64 bytes = file_read((u64)fd, buf, 65536);
        if (bytes < 0) {
            ok = 0;
            break;
        }
        if (bytes == 0) {
            break;
        }
        umk_hash_update(h*adr, buf, (u64)bytes);
    }
    file_close((u64)fd);
    mfree(buf);
    if (ok == 0) {
        return(-1);
    }
    umk_hash_final(h*adr, out);
    return(0);
}

fn load_cache(UmkCtx* ctx) {
    ctx->cache = null;
    i64 fd = file_open(".umk_cache", O_RDONLY, 0);
    if (syscall_error((u64)fd) == 1) {
        return;
    }
    FileReader reader;
    file_reader_init(reader*adr, fd);
    u8 line[MAX_LINE];
    while (file_reader_next_line(reader*adr, line*adr, MAX_LINE) >= 0) {
        trim(line*adr);
        if (is_blank(line*adr) == 1) {
            continue;
        }
        if (strlen(line*adr) < 34 || line[32] != 32) {
            continue;
        }
        u8 hash[UMK_HASH_HEX];
        memcpy(hash*adr, line*adr, 32);
        hash[32] = 0;
        u8* fpath = line*adr + 33;
        if (is_blank(fpath) == 1) {
            continue;
        }
        CacheEntry* entry = alloc_cache_entry();
        entry->path = dup_cstr(fpath);
        memcpy(entry->hash*adr, hash*adr, UMK_HASH_HEX);
        entry->next = ctx->cache;
        ctx->cache = entry;
    }
    file_close((u64)fd);
}

fn save_cache(UmkCtx* ctx) {
    i64 fd = file_open(".umk_cache", O_WRONLY | O_CREAT | O_TRUNC, 420);
    if (syscall_error((u64)fd) == 1) {
        return;
    }
    CacheEntry* ce = ctx->cache;
    u8 buf[MAX_LINE];
    while (ce != null) {
        i64 len = snprintf(buf*adr, MAX_LINE, "%s %s\n", ptr_to_u64(ce->hash*adr), ptr_to_u64(ce->path), 0);
        if (len > 0) {
            file_write((u64)fd, buf*adr, (u64)len);
        }
        ce = ce->next;
    }
    file_close((u64)fd);
}

fn get_cached_hash(UmkCtx* ctx, u8* path) -> u8* {
    CacheEntry* ce = ctx->cache;
    while (ce != null) {
        if (strcmp(ce->path, path) == 0) {
            return(ce->hash*adr);
        }
        ce = ce->next;
    }
    return(null);
}

fn set_runtime_hash(UmkCtx* ctx, u8* path, u8* hash) {
    RuntimeHash* rh = ctx->rt_hashes;
    while (rh != null) {
        if (strcmp(rh->path, path) == 0) {
            memcpy(rh->hash*adr, hash, UMK_HASH_HEX);
            return;
        }
        rh = rh->next;
    }
    RuntimeHash* nr = alloc_runtime_hash();
    nr->path = dup_cstr(path);
    memcpy(nr->hash*adr, hash, UMK_HASH_HEX);
    nr->next = ctx->rt_hashes;
    ctx->rt_hashes = nr;
}

fn set_cached_hash(UmkCtx* ctx, u8* path, u8* hash) {
    CacheEntry* ce = ctx->cache;
    while (ce != null) {
        if (strcmp(ce->path, path) == 0) {
            memcpy(ce->hash*adr, hash, UMK_HASH_HEX);
            set_runtime_hash(ctx, path, hash);
            return;
        }
        ce = ce->next;
    }
    CacheEntry* entry = alloc_cache_entry();
    entry->path = dup_cstr(path);
    memcpy(entry->hash*adr, hash, UMK_HASH_HEX);
    entry->next = ctx->cache;
    ctx->cache = entry;
    set_runtime_hash(ctx, path, hash);
}

fn get_current_hash(UmkCtx* ctx, u8* path, u8* out) -> i64 {
    RuntimeHash* rh = ctx->rt_hashes;
    while (rh != null) {
        if (strcmp(rh->path, path) == 0) {
            memcpy(out, rh->hash*adr, UMK_HASH_HEX);
            return(0);
        }
        rh = rh->next;
    }
    if (umk_hash_file(path, out) != 0) {
        return(-1);
    }
    RuntimeHash* nr = alloc_runtime_hash();
    nr->path = dup_cstr(path);
    memcpy(nr->hash*adr, out, UMK_HASH_HEX);
    nr->next = ctx->rt_hashes;
    ctx->rt_hashes = nr;
    return(0);
}

fn hash_strvec(StrVec* v, u8* out) {
    UmkHash h;
    umk_hash_init(h*adr);
    if (v != null) {
        u64 i = 0;
        while (i < v->count) {
            u8 sep = 0;
            umk_hash_update(h*adr, sep*adr, 1);
            u8* item = strvec_get(v, i);
            umk_hash_update(h*adr, item, strlen(item));
            i = i + 1;
        }
    }
    umk_hash_final(h*adr, out);
}

fn dep_list_cache_key(u8* target, u8* out, u64 out_size) -> i64 {
    u64 tlen = strlen(target);
    u8* suffix = " deps";
    u64 slen = strlen(suffix);
    if (tlen + slen + 1 > out_size) {
        return(0);
    }
    memcpy(out, target, tlen);
    memcpy(out + tlen, suffix, slen + 1);
    return(1);
}

fn needs_rebuild(UmkCtx* ctx, u8* target, StrVec* deps) -> i64 {
    u8 cur[UMK_HASH_HEX];
    stat st;
    u64 ret = sys_stat(target, st*adr);
    if (syscall_error(ret) == 1) {
        return(1);
    }
    if (get_current_hash(ctx, target, cur*adr) != 0) {
        return(1);
    }
    u8* cached = get_cached_hash(ctx, target);
    if (cached == null || strcmp(cur*adr, cached) != 0) {
        return(1);
    }
    u8 depkey[MAX_LINE];
    if (dep_list_cache_key(target, depkey*adr, MAX_LINE) == 0) {
        return(1);
    }
    u8 list_hash[UMK_HASH_HEX];
    hash_strvec(deps, list_hash*adr);
    cached = get_cached_hash(ctx, depkey*adr);
    if (cached == null || strcmp(list_hash*adr, cached) != 0) {
        return(1);
    }
    u64 i = 0;
    while (i < deps->count) {
        u8* dep = strvec_get(deps, i);
        ret = sys_stat(dep, st*adr);
        if (syscall_error(ret) == 1) {
            return(1);
        }
        if (get_current_hash(ctx, dep, cur*adr) != 0) {
            return(1);
        }
        cached = get_cached_hash(ctx, dep);
        if (cached == null || strcmp(cur*adr, cached) != 0) {
            return(1);
        }
        i = i + 1;
    }
    return(0);
}

fn mark_rebuilt(UmkCtx* ctx, u8* target, StrVec* deps) {
    u8 h[UMK_HASH_HEX];
    if (umk_hash_file(target, h*adr) == 0) {
        set_cached_hash(ctx, target, h*adr);
    }
    u8 depkey[MAX_LINE];
    if (dep_list_cache_key(target, depkey*adr, MAX_LINE) == 1) {
        u8 list_hash[UMK_HASH_HEX];
        hash_strvec(deps, list_hash*adr);
        set_cached_hash(ctx, depkey*adr, list_hash*adr);
    }
    u64 i = 0;
    while (i < deps->count) {
        u8* dep = strvec_get(deps, i);
        if (umk_hash_file(dep, h*adr) == 0) {
            set_cached_hash(ctx, dep, h*adr);
        }
        i = i + 1;
    }
}

fn match_pattern_helper(u8* name, u8* pattern) -> i64 {
    u64 pi = 0;
    u64 ni = 0;
    while (pattern[pi] != 0) {
        u8 pc = pattern[pi];
        if (pc == 37) {
            pc = 42;
        }
        if (pc == 42) {
            pi = pi + 1;
            if (pattern[pi] == 0) {
                return(1);
            }
            while (name[ni] != 0) {
                if (match_pattern_helper(name + ni, pattern + pi) == 1) {
                    return(1);
                }
                ni = ni + 1;
            }
            return(0);
        }
        if (pc != name[ni]) {
            return(0);
        }
        pi = pi + 1;
        ni = ni + 1;
    }
    if (name[ni] == 0) {
        return(1);
    }
    return(0);
}

fn match_pattern(u8* name, u8* pattern) -> i64 {
    return(match_pattern_helper(name, pattern));
}

fn apply_pattern(u8* target, u8* pattern, u8* out, u64 out_size) -> i64 {
    out[0] = 0;
    u8 p[MAX_LINE];
    if (strlen(pattern) >= MAX_LINE) {
        return(0);
    }
    strcpy(p*adr, pattern);
    u64 i = 0;
    while (p[i] != 0) {
        if (p[i] == 37) {
            p[i] = 42;
        }
        i = i + 1;
    }
    u64 star = 0;
    i = 0;
    while (p[i] != 0) {
        if (p[i] == 42) {
            star = i;
            break;
        }
        i = i + 1;
    }
    if (p[i] == 0) {
        if (strlen(pattern) < out_size) {
            strcpy(out, pattern);
            return(1);
        }
        return(0);
    }
    u64 pre = star;
    u64 suf = strlen(p*adr) - pre - 1;
    u64 tlen = strlen(target);
    if (tlen < pre + suf) {
        return(0);
    }
    if (memcmp(target, p*adr, pre) != 0) {
        return(0);
    }
    if (suf > 0 && memcmp(target + tlen - suf, p + pre + 1, suf) != 0) {
        return(0);
    }
    u64 stem_len = tlen - pre - suf;
    if (stem_len >= out_size) {
        stem_len = out_size - 1;
    }
    memcpy(out, target + pre, stem_len);
    out[stem_len] = 0;
    return(1);
}

fn substitute_stem(u8* pattern, u8* stem, u8* out, u64 out_size) {
    if (out_size == 0) {
        return;
    }
    u64 pos = 0;
    u64 pi = 0;
    u64 plen = strlen(pattern);
    u64 slen = strlen(stem);
    while (pi < plen && pos < out_size - 1) {
        if (pattern[pi] == 37) {
            u64 copy_len = slen;
            if (pos + copy_len >= out_size) {
                copy_len = out_size - pos - 1;
            }
            memcpy(out + pos, stem, copy_len);
            pos = pos + copy_len;
        } else {
            out[pos] = pattern[pi];
            pos = pos + 1;
        }
        pi = pi + 1;
    }
    out[pos] = 0;
}

fn has_wildcard_chars(u8* s) -> i64 {
    u64 i = 0;
    while (s[i] != 0) {
        if (s[i] == 42 || s[i] == 63) {
            return(1);
        }
        i = i + 1;
    }
    return(0);
}

fn match_name_pattern(u8* name, u8* pattern) -> i64 {
    u64 pi = 0;
    u64 ni = 0;
    while (pattern[pi] != 0) {
        if (pattern[pi] == 42) {
            pi = pi + 1;
            if (pattern[pi] == 0) {
                return(1);
            }
            while (name[ni] != 0) {
                if (match_name_pattern(name + ni, pattern + pi) == 1) {
                    return(1);
                }
                ni = ni + 1;
            }
            return(0);
        }
        if (pattern[pi] == 63) {
            if (name[ni] == 0) {
                return(0);
            }
            pi = pi + 1;
            ni = ni + 1;
        } else {
            if (pattern[pi] != name[ni]) {
                return(0);
            }
            pi = pi + 1;
            ni = ni + 1;
        }
    }
    if (name[ni] == 0) {
        return(1);
    }
    return(0);
}

fn path_join(u8* out, u64 out_size, u8* dir, u8* name) -> i64 {
    if (out == null || out_size == 0 || name == null) {
        return(0);
    }
    u64 pos = 0;
    if (dir != null && dir[0] != 0 && strcmp(dir, ".") != 0) {
        u64 dlen = strlen(dir);
        if (dlen >= out_size) {
            return(0);
        }
        memcpy(out, dir, dlen);
        pos = dlen;
        if (out[pos - 1] != 47) {
            if (pos + 1 >= out_size) {
                return(0);
            }
            out[pos] = 47;
            pos = pos + 1;
        }
    }
    u64 nlen = strlen(name);
    if (pos + nlen + 1 > out_size) {
        return(0);
    }
    memcpy(out + pos, name, nlen + 1);
    return(1);
}

fn wildcard_scan_dir(u8* dir, u8* pattern, u8* out, u64 out_size, u64* len) {
    if (out_size == 0 || pattern == null || pattern[0] == 0 || len == null) {
        return;
    }
    u8 seg[MAX_LINE];
    u8* rest = null;
    u64 pi = 0;
    u64 slash = 0;
    i64 has_slash = 0;
    while (pattern[pi] != 0) {
        if (pattern[pi] == 47) {
            has_slash = 1;
            slash = pi;
            break;
        }
        pi = pi + 1;
    }
    if (has_slash == 1) {
        if (slash == 0) {
            seg[0] = 0;
            rest = pattern + 1;
            while (rest[0] == 47) {
                rest = rest + 1;
            }
            if (rest[0] == 0) {
                return;
            }
        } else {
            u64 seg_len = slash;
            if (seg_len >= MAX_LINE) {
                seg_len = MAX_LINE - 1;
            }
            memcpy(seg*adr, pattern, seg_len);
            seg[seg_len] = 0;
            rest = pattern + slash + 1;
            while (rest[0] == 47) {
                rest = rest + 1;
            }
            if (rest[0] == 0) {
                rest = null;
            }
        }
    } else {
        strcpy(seg*adr, pattern);
    }
    if (seg[0] == 0 && rest == null) {
        return;
    }
    u8* scan_dir = dir;
    if (scan_dir == null || scan_dir[0] == 0) {
        scan_dir = ".";
    }
    if (rest != null) {
        if (has_wildcard_chars(seg*adr) == 1) {
            DIR* d = opendir(scan_dir);
            if (d == null) {
                return;
            }
            u8* name = readdir(d);
            while (name != null) {
                if (seg[0] != 46 && name[0] == 46) {
                    name = readdir(d);
                    continue;
                }
                if (match_name_pattern(name, seg*adr) == 0) {
                    name = readdir(d);
                    continue;
                }
                u8 path[MAX_LINE];
                if (path_join(path*adr, MAX_LINE, dir, name) == 1) {
                    stat st;
                    u64 ret = sys_stat(path*adr, st*adr);
                    if (syscall_error(ret) == 0 && (st.st_mode & 0xF000) == 0x4000) {
                        wildcard_scan_dir(path*adr, rest, out, out_size, len);
                    }
                }
                name = readdir(d);
            }
            closedir(d);
        } else {
            u8 path[MAX_LINE];
            if (path_join(path*adr, MAX_LINE, dir, seg*adr) == 0) {
                return;
            }
            stat st;
            u64 ret = sys_stat(path*adr, st*adr);
            if (syscall_error(ret) == 0 && (st.st_mode & 0xF000) == 0x4000) {
                wildcard_scan_dir(path*adr, rest, out, out_size, len);
            }
        }
        return;
    }
    DIR* d = opendir(scan_dir);
    if (d == null) {
        return;
    }
    u8* name = readdir(d);
    while (name != null) {
        if (seg[0] != 46 && name[0] == 46) {
            name = readdir(d);
            continue;
        }
        if (match_name_pattern(name, seg*adr) == 0) {
            name = readdir(d);
            continue;
        }
        u8 path[MAX_LINE];
        if (path_join(path*adr, MAX_LINE, dir, name) == 1) {
            stat st;
            u64 ret = sys_stat(path*adr, st*adr);
            if (syscall_error(ret) == 0 && (st.st_mode & 0xF000) == 0x8000) {
                u64 plen = strlen(path*adr);
                if (len[0] + plen + 2 < out_size) {
                    if (len[0] > 0) {
                        out[len[0]] = 32;
                        len[0] = len[0] + 1;
                    }
                    memcpy(out + len[0], path*adr, plen);
                    len[0] = len[0] + plen;
                    out[len[0]] = 0;
                }
            }
        }
        name = readdir(d);
    }
    closedir(d);
}

fn wildcard_one(u8* pattern, u8* out, u64 out_size, u64* len) {
    if (pattern == null || pattern[0] == 0 || out_size == 0) {
        return;
    }
    while (strncmp(pattern, "./", 2) == 0) {
        pattern = pattern + 2;
    }
    if (pattern[0] == 47) {
        u8* p = pattern;
        while (p[0] == 47) {
            p = p + 1;
        }
        if (p[0] == 0) {
            return;
        }
        wildcard_scan_dir("/", p, out, out_size, len);
    } else {
        wildcard_scan_dir(".", pattern, out, out_size, len);
    }
}

fn wildcard(u8* patterns, u8* out, u64 out_size) {
    if (out_size == 0) {
        return;
    }
    out[0] = 0;
    if (patterns == null || patterns[0] == 0) {
        return;
    }
    u64 len = 0;
    u8 token[MAX_LINE];
    u64 tlen = 0;
    u64 i = 0;
    u64 plen = strlen(patterns);
    while (i <= plen) {
        u8 c = patterns[i];
        if (c == 32 || c == 9 || c == 0) {
            if (tlen > 0) {
                token[tlen] = 0;
                wildcard_one(token*adr, out, out_size, len*adr);
                tlen = 0;
            }
        } else {
            if (tlen < MAX_LINE - 1) {
                token[tlen] = c;
                tlen = tlen + 1;
            }
        }
        i = i + 1;
    }
}

fn shell_cmd(u8* cmd, u8* out, u64 out_size) {
    if (out_size == 0) {
        return;
    }
    out[0] = 0;
    if (cmd == null || cmd[0] == 0) {
        return;
    }
    i64 fd = popen(cmd);
    if (fd < 0) {
        return;
    }
    u64 len = 0;
    u8 cbuf[1];
    u64 rd = sys_read((u64)fd, cbuf*adr, 1);
    while (syscall_error(rd) == 0 && rd > 0 && len < out_size - 1) {
        u8 c = cbuf[0];
        if (c == 10 || c == 13) {
            c = 32;
        }
        out[len] = c;
        len = len + 1;
        out[len] = 0;
        rd = sys_read((u64)fd, cbuf*adr, 1);
    }
    pclose(fd);
    trim(out);
}

fn add_variable(UmkCtx* ctx, u8* name, u8* value) {
    Variable* v = ctx->variables;
    while (v != null) {
        if (strcmp(v->name*adr, name) == 0) {
            mfree(v->value);
            v->value = dup_cstr(value);
            return;
        }
        v = v->next;
    }
    Variable* nv = alloc_variable();
    u64 nlen = strlen(name);
    if (nlen >= MAX_NAME) {
        nlen = MAX_NAME - 1;
    }
    memcpy(nv->name*adr, name, nlen);
    nv->name[nlen] = 0;
    nv->value = dup_cstr(value);
    nv->next = ctx->variables;
    ctx->variables = nv;
}

fn get_variable(UmkCtx* ctx, u8* name) -> u8* {
    Variable* v = ctx->variables;
    while (v != null) {
        if (strcmp(v->name*adr, name) == 0) {
            return(v->value);
        }
        v = v->next;
    }
    return(null);
}

fn assign_variable(UmkCtx* ctx, u8* name, u8* value, i64 is_append) {
    if (is_append == 1) {
        u8* old = get_variable(ctx, name);
        u8 new_val[MAX_LINE * 2];
        if (old != null) {
            snprintf(new_val*adr, MAX_LINE * 2, "%s %s", ptr_to_u64(old), ptr_to_u64(value), 0);
        } else {
            snprintf(new_val*adr, MAX_LINE * 2, "%s", ptr_to_u64(value), 0, 0);
        }
        add_variable(ctx, name, new_val*adr);
    } else {
        add_variable(ctx, name, value);
    }
}

fn find_matching_paren(u8* open) -> i64 {
    i64 depth = 0;
    u64 i = 0;
    while (open[i] != 0) {
        if (open[i] == 40) {
            depth = depth + 1;
        } else if (open[i] == 41) {
            depth = depth - 1;
            if (depth == 0) {
                return(i);
            }
        }
        i = i + 1;
    }
    return(-1);
}

fn append_mem(u8* out, u64 len, u64 out_size, u8* s, u64 n) -> u64 {
    if (out_size == 0) {
        return(0);
    }
    if (len >= out_size) {
        return(len);
    }
    if (n >= out_size - len) {
        n = out_size - len - 1;
    }
    memcpy(out + len, s, n);
    len = len + n;
    out[len] = 0;
    return(len);
}

fn append_char(u8* out, u64 len, u64 out_size, u8 c) -> u64 {
    if (out_size == 0) {
        return(0);
    }
    if (len >= out_size - 1) {
        return(len);
    }
    out[len] = c;
    len = len + 1;
    out[len] = 0;
    return(len);
}

fn expand(UmkCtx* ctx, u8* str, u8* out, u64 out_size) {
    expand_depth(ctx, str, out, out_size, 0);
}

fn expand_depth(UmkCtx* ctx, u8* str, u8* out, u64 out_size, i64 depth) {
    u64 len = 0;
    if (out_size == 0) {
        return;
    }
    out[0] = 0;
    if (str == null || depth > UMK_EXPAND_MAX_DEPTH) {
        return;
    }
    u64 i = 0;
    u64 slen = strlen(str);
    while (i < slen && len < out_size - 1) {
        if (str[i] == 36 && i + 1 < slen && str[i + 1] == 36) {
            len = append_char(out, len, out_size, 36);
            i = i + 2;
            continue;
        }
        if (str[i] == 36 && i + 1 < slen && str[i + 1] == 40) {
            i64 close_off = find_matching_paren(str + i + 1);
            if (close_off == -1) {
                break;
            }
            u8 raw[MAX_LINE];
            u64 raw_len = (u64)close_off - 1;
            if (raw_len >= MAX_LINE) {
                raw_len = MAX_LINE - 1;
            }
            memcpy(raw*adr, str + i + 2, raw_len);
            raw[raw_len] = 0;
            u8 inner[MAX_LINE];
            expand_depth(ctx, raw*adr, inner*adr, MAX_LINE, depth + 1);
            trim(inner*adr);
            u8 result[MAX_LINE];
            result[0] = 0;
            u8 func[MAX_NAME];
            u64 fn_len = 0;
            while (inner[fn_len] != 0 && is_space_char(inner[fn_len]) == 0) {
                fn_len = fn_len + 1;
            }
            u64 copy_len = fn_len;
            if (copy_len >= MAX_NAME) {
                copy_len = MAX_NAME - 1;
            }
            memcpy(func*adr, inner*adr, copy_len);
            func[copy_len] = 0;
            u8* args = inner*adr + fn_len;
            while (args[0] != 0 && is_space_char(args[0]) == 1) {
                args = args + 1;
            }
            if (strcmp(func*adr, "wildcard") == 0) {
                wildcard(args, result*adr, MAX_LINE);
            } else if (strcmp(func*adr, "shell") == 0) {
                shell_cmd(args, result*adr, MAX_LINE);
            } else {
                i64 has_colon = 0;
                u64 colon_pos = 0;
                u64 j = 0;
                u64 ilen = strlen(inner*adr);
                while (j < ilen) {
                    if (inner[j] == 58) {
                        has_colon = 1;
                        colon_pos = j;
                        break;
                    }
                    j = j + 1;
                }
                if (has_colon == 1) {
                    inner[colon_pos] = 0;
                    u8* var_name = inner*adr;
                    u8* rule_part = inner*adr + colon_pos + 1;
                    i64 has_eq = 0;
                    u64 eq_pos = 0;
                    j = 0;
                    u64 rlen = strlen(rule_part);
                    while (j < rlen) {
                        if (rule_part[j] == 61) {
                            has_eq = 1;
                            eq_pos = j;
                            break;
                        }
                        j = j + 1;
                    }
                    if (has_eq == 1) {
                        rule_part[eq_pos] = 0;
                        u8* from = rule_part;
                        u8* to = rule_part + eq_pos + 1;
                        u8* val = get_variable(ctx, var_name);
                        if (val != null) {
                            u8 token[MAX_LINE];
                            u64 tlen = 0;
                            u64 vi = 0;
                            u64 vlen = strlen(val);
                            u64 res_len = 0;
                            while (vi <= vlen) {
                                u8 c = val[vi];
                                if (c == 32 || c == 9 || c == 0) {
                                    if (tlen > 0) {
                                        token[tlen] = 0;
                                        u64 from_len = strlen(from);
                                        i64 matches = 0;
                                        if (from_len == 0) {
                                            matches = 1;
                                        } else if (tlen >= from_len && memcmp(token + tlen - from_len, from, from_len) == 0) {
                                            matches = 1;
                                        }
                                        if (matches == 1) {
                                            u64 prefix_len = tlen - from_len;
                                            res_len = append_mem(result*adr, res_len, MAX_LINE, token*adr, prefix_len);
                                            res_len = append_mem(result*adr, res_len, MAX_LINE, to, strlen(to));
                                        } else {
                                            res_len = append_mem(result*adr, res_len, MAX_LINE, token*adr, tlen);
                                        }
                                        res_len = append_char(result*adr, res_len, MAX_LINE, 32);
                                        tlen = 0;
                                    }
                                } else {
                                    if (tlen < MAX_LINE - 1) {
                                        token[tlen] = c;
                                        tlen = tlen + 1;
                                    }
                                }
                                vi = vi + 1;
                            }
                            if (res_len > 0 && result[res_len - 1] == 32) {
                                result[res_len - 1] = 0;
                            }
                        }
                    }
                } else {
                    u8* val = get_variable(ctx, inner*adr);
                    if (val != null) {
                        u64 vlen = strlen(val);
                        if (vlen >= MAX_LINE) {
                            vlen = MAX_LINE - 1;
                        }
                        memcpy(result*adr, val, vlen);
                        result[vlen] = 0;
                    }
                }
            }
            len = append_mem(out, len, out_size, result*adr, strlen(result*adr));
            i = i + (u64)close_off + 2;
        } else {
            len = append_char(out, len, out_size, str[i]);
            i = i + 1;
        }
    }
}

fn expand_autovars(u8* cmd, u8* target, StrVec* deps, u8* out, u64 out_size) {
    u64 len = 0;
    out[0] = 0;
    u64 ci = 0;
    u64 clen = strlen(cmd);
    while (ci < clen && len < out_size - 1) {
        if (cmd[ci] == 36 && ci + 1 < clen) {
            if (cmd[ci + 1] == 64) {
                u64 tlen = strlen(target);
                if (len + tlen >= out_size) {
                    tlen = out_size - len - 1;
                }
                memcpy(out + len, target, tlen);
                len = len + tlen;
                out[len] = 0;
                ci = ci + 2;
                continue;
            }
            if (cmd[ci + 1] == 60) {
                if (deps != null && deps->count > 0) {
                    u8* first = strvec_get(deps, 0);
                    u64 dlen = strlen(first);
                    if (len + dlen >= out_size) {
                        dlen = out_size - len - 1;
                    }
                    memcpy(out + len, first, dlen);
                    len = len + dlen;
                    out[len] = 0;
                }
                ci = ci + 2;
                continue;
            }
            if (cmd[ci + 1] == 94) {
                if (deps != null) {
                    u64 di = 0;
                    while (di < deps->count) {
                        if (di > 0 && len < out_size - 1) {
                            out[len] = 32;
                            len = len + 1;
                            out[len] = 0;
                        }
                        u8* dep = strvec_get(deps, di);
                        u64 dlen = strlen(dep);
                        if (len + dlen >= out_size) {
                            dlen = out_size - len - 1;
                        }
                        memcpy(out + len, dep, dlen);
                        len = len + dlen;
                        out[len] = 0;
                        di = di + 1;
                    }
                }
                ci = ci + 2;
                continue;
            }
        }
        out[len] = cmd[ci];
        len = len + 1;
        out[len] = 0;
        ci = ci + 1;
    }
}

fn parse_flag_line(u8* line) -> Flag* {
    u8 copy[MAX_LINE];
    if (strlen(line) >= MAX_LINE) {
        return(null);
    }
    strcpy(copy*adr, line);
    trim(copy*adr);
    if (starts_with(copy*adr, "-fg(", 4) == 0 && starts_with(copy*adr, "+fg(", 4) == 0) {
        return(null);
    }
    Flag* f = alloc_flag();
    strvec_init(f->commands*adr);
    f->next = null;
    f->type = 0;
    if (copy[0] == 43) {
        f->type = 1;
    }
    u64 i = 0;
    while (copy[i] != 0 && copy[i] != 40) {
        i = i + 1;
    }
    if (copy[i] == 0) {
        strvec_free(f->commands*adr);
        mfree((u8*)f);
        return(null);
    }
    u8* start = copy*adr + i + 1;
    u64 name_len = 0;
    u8* end = start;
    while (end[0] != 0 && end[0] != 41) {
        name_len = name_len + 1;
        end = end + 1;
    }
    if (end[0] == 0) {
        strvec_free(f->commands*adr);
        mfree((u8*)f);
        return(null);
    }
    if (name_len >= MAX_NAME) {
        name_len = MAX_NAME - 1;
    }
    memcpy(f->name*adr, start, name_len);
    f->name[name_len] = 0;
    return(f);
}

fn split_raw_tokens(u8* s, StrVec* out) {
    u8 token[MAX_LINE];
    u64 len = 0;
    i64 depth = 0;
    i64 escaped = 0;
    u64 i = 0;
    u64 slen = strlen(s);
    while (i < slen) {
        u8 c = s[i];
        if (escaped == 1) {
            if (len < MAX_LINE - 1) {
                token[len] = c;
                len = len + 1;
            }
            escaped = 0;
            i = i + 1;
            continue;
        }
        if (c == 92) {
            escaped = 1;
            if (len < MAX_LINE - 1) {
                token[len] = c;
                len = len + 1;
            }
            i = i + 1;
            continue;
        }
        if (c == 40 && len > 0 && token[len - 1] == 36) {
            depth = depth + 1;
        } else if (c == 41 && depth > 0) {
            depth = depth - 1;
        }
        if (depth == 0 && is_space_char(c) == 1) {
            if (len > 0) {
                token[len] = 0;
                strvec_add(out, ptr_to_u64(token*adr));
                len = 0;
            }
        } else {
            if (len < MAX_LINE - 1) {
                token[len] = c;
                len = len + 1;
            }
        }
        i = i + 1;
    }
    if (len > 0) {
        token[len] = 0;
        strvec_add(out, ptr_to_u64(token*adr));
    }
}

fn try_run_assignment(UmkCtx* ctx, u8* line) -> i64 {
    u64 p = 0;
    if (is_alpha_char(line[p]) == 0 && line[p] != 95) {
        return(0);
    }
    u8 name[MAX_NAME];
    u64 n = 0;
    while (line[p] != 0 && (is_alnum_char(line[p]) == 1 || line[p] == 95)) {
        if (n < MAX_NAME - 1) {
            name[n] = line[p];
        }
        n = n + 1;
        p = p + 1;
    }
    if (n >= MAX_NAME) {
        n = MAX_NAME - 1;
    }
    name[n] = 0;
    while (line[p] != 0 && is_space_char(line[p]) == 1) {
        p = p + 1;
    }
    i64 is_append = 0;
    if (line[p] == 43) {
        is_append = 1;
        p = p + 1;
        while (line[p] != 0 && is_space_char(line[p]) == 1) {
            p = p + 1;
        }
    }
    if (line[p] != 61) {
        return(0);
    }
    p = p + 1;
    while (line[p] != 0 && is_space_char(line[p]) == 1) {
        p = p + 1;
    }
    u8 exp_val[MAX_LINE];
    expand(ctx, line + p, exp_val*adr, MAX_LINE);
    trim(exp_val*adr);
    assign_variable(ctx, name*adr, exp_val*adr, is_append);
    return(1);
}

fn read_entire_file(u8* path, u64* out_size) -> u8* {
    stat st;
    u64 sr = sys_stat(path, st*adr);
    if (syscall_error(sr) == 1 || st.st_size < 0) {
        return(null);
    }
    u64 size = (u64)st.st_size;
    i64 fd = file_open(path, O_RDONLY, 0);
    if (syscall_error((u64)fd) == 1) {
        return(null);
    }
    u8* data = alloc_bytes(size + 1);
    u64 total = 0;
    while (total < size) {
        i64 rd = file_read((u64)fd, data + total, size - total);
        if (rd <= 0) {
            break;
        }
        total = total + (u64)rd;
    }
    data[total] = 0;
    file_close((u64)fd);
    if (out_size != null) {
        out_size[0] = total;
    }
    return(data);
}

fn read_line_from_buf(u8* data, u64 total, u64* pos, u8* out, u64 out_size) -> i64 {
    if (out_size == 0 || pos[0] >= total) {
        return(0);
    }
    u64 len = 0;
    while (pos[0] < total && data[pos[0]] != 10) {
        if (len < out_size - 1) {
            out[len] = data[pos[0]];
            len = len + 1;
        }
        pos[0] = pos[0] + 1;
    }
    if (pos[0] < total && data[pos[0]] == 10) {
        pos[0] = pos[0] + 1;
    }
    out[len] = 0;
    return(1);
}

fn parse_umkfile(UmkCtx* ctx, u8* filename) {
    u64 total = 0;
    u8* data = read_entire_file(filename, total*adr);
    if (data == null) {
        print_color(ctx, COLOR_RED, "No UMK file");
        process_exit(1);
        return;
    }
    u8 line[MAX_LINE];
    u8 orig[MAX_LINE];
    u8 trimmed[MAX_LINE];
    u64 pos = 0;
    u64 line_num = 0;
    Command* cur_cmd = null;
    Flag* cur_flag = null;
    i64 in_flags = 0;
    i64 skip_depth = 0;
    i64 condition_stack[16];
    u64 cond_ptr = 0;
    while (read_line_from_buf(data, total, pos*adr, line*adr, MAX_LINE) == 1) {
        line_num = line_num + 1;
        strcpy(orig*adr, line*adr);
        trim(line*adr);
        if (is_blank(line*adr) == 1 || line[0] == 35) {
            continue;
        }
        if (starts_with(line*adr, "if ", 3) == 1) {
            if (cond_ptr + 1 >= 16) {
                eprintf("%s:%v: error: too many nested conditionals\n", ptr_to_u64(filename), line_num, 0);
                process_exit(1);
                return;
            }
            cond_ptr = cond_ptr + 1;
            if (skip_depth > 0) {
                continue;
            }
            u8 exp_line[MAX_LINE];
            expand(ctx, line*adr + 3, exp_line*adr, MAX_LINE);
            i64 has_eq2 = 0;
            u64 eq2_pos = 0;
            u64 xi = 0;
            u64 xlen = strlen(exp_line*adr);
            while (xi + 1 < xlen) {
                if (exp_line[xi] == 61 && exp_line[xi + 1] == 61) {
                    has_eq2 = 1;
                    eq2_pos = xi;
                    break;
                }
                xi = xi + 1;
            }
            i64 result = 0;
            if (has_eq2 == 1) {
                exp_line[eq2_pos] = 0;
                u8* left = exp_line*adr;
                u8* right = exp_line*adr + eq2_pos + 2;
                trim(left);
                trim(right);
                if (strcmp(left, right) == 0) {
                    result = 1;
                }
            } else {
                if (xlen > 0) {
                    result = 1;
                }
            }
            condition_stack[cond_ptr] = result;
            if (result == 0) {
                skip_depth = (i64)cond_ptr;
            }
            continue;
        }
        if (strcmp(line*adr, "else") == 0) {
            if (cond_ptr > 0) {
                if (skip_depth == (i64)cond_ptr) {
                    skip_depth = 0;
                    condition_stack[cond_ptr] = 1;
                } else if (skip_depth == 0 && condition_stack[cond_ptr] == 1) {
                    skip_depth = (i64)cond_ptr;
                    condition_stack[cond_ptr] = 0;
                }
            }
            continue;
        }
        if (strcmp(line*adr, "endif") == 0) {
            if (cond_ptr > 0) {
                if (skip_depth == (i64)cond_ptr) {
                    skip_depth = 0;
                }
                cond_ptr = cond_ptr - 1;
            }
            continue;
        }
        if (skip_depth > 0) {
            continue;
        }
        if (starts_with(line*adr, "threadreap", 10) == 1) {
            u8* p = line*adr + 10;
            while (p[0] != 0 && is_space_char(p[0]) == 1) {
                p = p + 1;
            }
            if (strcmp(p, "-auto") == 0) {
                ctx->parallel_auto = 1;
            } else if (p[0] == 45) {
                u64 n = atoi(p + 1);
                if (n > 0) {
                    ctx->parallel_jobs = (i64)n;
                }
            }
            continue;
        }
        i64 has_eq = 0;
        i64 has_colon = 0;
        u64 eq_pos = 0;
        u64 colon_pos = 0;
        u64 si = 0;
        while (line[si] != 0) {
            if (has_eq == 0 && line[si] == 61) {
                has_eq = 1;
                eq_pos = si;
            }
            if (has_colon == 0 && line[si] == 58) {
                has_colon = 1;
                colon_pos = si;
            }
            si = si + 1;
        }
        if (has_eq == 1 && in_flags == 0 && cur_cmd == null && (has_colon == 0 || eq_pos < colon_pos)) {
            i64 is_append = 0;
            if (eq_pos > 0 && line[eq_pos - 1] == 43) {
                is_append = 1;
                line[eq_pos - 1] = 0;
            }
            line[eq_pos] = 0;
            u8* name = line*adr;
            u8* val = line*adr + eq_pos + 1;
            trim(name);
            trim(val);
            u8 exp_val[MAX_LINE];
            expand(ctx, val, exp_val*adr, MAX_LINE);
            assign_variable(ctx, name, exp_val*adr, is_append);
            continue;
        }
        if (has_colon == 1 && in_flags == 0 && cur_cmd == null) {
            line[colon_pos] = 0;
            u8* target = line*adr;
            u8* deps = line*adr + colon_pos + 1;
            trim(target);
            trim(deps);
            u8 exp_target[MAX_LINE];
            expand(ctx, target, exp_target*adr, MAX_LINE);
            trim(exp_target*adr);
            if (strlen(exp_target*adr) == 0 || has_space_or_tab(exp_target*adr) == 1) {
                eprintf("%s:%v: error: invalid target name\n", ptr_to_u64(filename), line_num, 0);
                process_exit(1);
                return;
            }
            if (strlen(deps) == 0) {
                if (strlen(exp_target*adr) >= MAX_NAME) {
                    eprintf("%s:%v: error: command name too long\n", ptr_to_u64(filename), line_num, 0);
                    process_exit(1);
                    return;
                }
                Command* cmd = alloc_command();
                u64 tlen = strlen(exp_target*adr);
                if (tlen >= MAX_NAME) {
                    tlen = MAX_NAME - 1;
                }
                memcpy(cmd->name*adr, exp_target*adr, tlen);
                cmd->name[tlen] = 0;
                strvec_init(cmd->commands*adr);
                cmd->flags = null;
                cmd->next = ctx->commands;
                ctx->commands = cmd;
                cur_cmd = cmd;
            } else {
                Rule* r = alloc_rule();
                r->target = dup_cstr(exp_target*adr);
                strvec_init(r->deps*adr);
                strvec_init(r->commands*adr);
                split_raw_tokens(deps, r->deps*adr);
                i64 found_eoc = 0;
                while (found_eoc == 0 && read_line_from_buf(data, total, pos*adr, line*adr, MAX_LINE) == 1) {
                    line_num = line_num + 1;
                    strcpy(trimmed*adr, line*adr);
                    trim(trimmed*adr);
                    if (is_blank(trimmed*adr) == 1) {
                        continue;
                    }
                    if (trimmed[0] == 35) {
                        continue;
                    }
                    if (strcmp(trimmed*adr, "eoc") == 0) {
                        found_eoc = 1;
                        break;
                    }
                    if (is_space_char(line[0]) == 1) {
                        strvec_add(r->commands*adr, ptr_to_u64(trimmed*adr));
                    } else {
                        eprintf("%s:%v: error: rule command must be indented\n", ptr_to_u64(filename), line_num, 0);
                        process_exit(1);
                        return;
                    }
                }
                if (found_eoc == 0) {
                    eprintf("%s:%v: error: missing eoc for rule '%s'\n", ptr_to_u64(filename), line_num, ptr_to_u64(r->target));
                    process_exit(1);
                    return;
                }
                r->next = ctx->rules;
                ctx->rules = r;
            }
            continue;
        }
        if (strcmp(line*adr, "eoc") == 0) {
            cur_cmd = null;
            in_flags = 0;
            cur_flag = null;
            continue;
        }
        if (cur_cmd == null) {
            eprintf("%s:%v: error: statement outside of any command/rule block: '%s'\n", ptr_to_u64(filename), line_num, ptr_to_u64(line*adr));
            process_exit(1);
            return;
        }
        if (strcmp(line*adr, "+flags:") == 0) {
            in_flags = 1;
            continue;
        }
        if (in_flags == 1) {
            if (strcmp(line*adr, ";") == 0) {
                in_flags = 0;
                cur_flag = null;
                continue;
            }
            Flag* new_flag = parse_flag_line(orig*adr);
            if (new_flag != null) {
                new_flag->next = cur_cmd->flags;
                cur_cmd->flags = new_flag;
                cur_flag = new_flag;
                continue;
            }
            if (strcmp(line*adr, "eofg") == 0) {
                cur_flag = null;
                continue;
            }
            if (cur_flag != null) {
                strvec_add(cur_flag->commands*adr, ptr_to_u64(line*adr));
            } else {
                eprintf("%s:%v: error: flag commands defined without active flag group\n", ptr_to_u64(filename), line_num, 0);
                process_exit(1);
                return;
            }
            continue;
        }
        strvec_add(cur_cmd->commands*adr, ptr_to_u64(line*adr));
    }
    mfree(data);
    Rule* rprev = null;
    Rule* rcur = ctx->rules;
    while (rcur != null) {
        Rule* rnext = rcur->next;
        rcur->next = rprev;
        rprev = rcur;
        rcur = rnext;
    }
    ctx->rules = rprev;
    Command* cprev = null;
    Command* ccur = ctx->commands;
    while (ccur != null) {
        Command* cnext = ccur->next;
        ccur->next = cprev;
        cprev = ccur;
        ccur = cnext;
    }
    ctx->commands = cprev;
    ccur = ctx->commands;
    while (ccur != null) {
        Flag* fprev = null;
        Flag* fcur = ccur->flags;
        while (fcur != null) {
            Flag* fnext = fcur->next;
            fcur->next = fprev;
            fprev = fcur;
            fcur = fnext;
        }
        ccur->flags = fprev;
        ccur = ccur->next;
    }
    if (cond_ptr != 0) {
        eprintf("%s:%v: error: unexpected end of file (unclosed conditional block)\n", ptr_to_u64(filename), line_num, 0);
        process_exit(1);
        return;
    }
    if (in_flags == 1 || cur_cmd != null) {
        eprintf("%s:%v: error: unexpected end of file (unclosed command or flag block)\n", ptr_to_u64(filename), line_num, 0);
        process_exit(1);
        return;
    }
}

fn parse_depfile(u8* path, StrVec* out) {
    u64 size = 0;
    u8* data = read_entire_file(path, size*adr);
    if (data == null) {
        return;
    }
    i64 after_colon = 0;
    i64 escaped = 0;
    u8 token[MAX_LINE];
    u64 tlen = 0;
    u64 i = 0;
    while (i < size) {
        u8 c = data[i];
        if (escaped == 1) {
            if (c == 10) {
                escaped = 0;
                i = i + 1;
                continue;
            }
            if (tlen < MAX_LINE - 1) {
                if (c == 32 || c == 35 || c == 92) {
                    token[tlen] = c;
                    tlen = tlen + 1;
                } else {
                    if (tlen + 2 < MAX_LINE - 1) {
                        token[tlen] = 92;
                        tlen = tlen + 1;
                        token[tlen] = c;
                        tlen = tlen + 1;
                    }
                }
            }
            escaped = 0;
            i = i + 1;
            continue;
        }
        if (c == 92) {
            escaped = 1;
            i = i + 1;
            continue;
        }
        if (after_colon == 0) {
            if (c == 58) {
                after_colon = 1;
            }
            i = i + 1;
            continue;
        }
        if (c == 10) {
            if (tlen > 0) {
                token[tlen] = 0;
                if (strvec_contains(out, ptr_to_u64(token*adr)) == 0) {
                    strvec_add(out, ptr_to_u64(token*adr));
                }
                tlen = 0;
            }
            after_colon = 0;
        } else if (is_space_char(c) == 1) {
            if (tlen > 0) {
                token[tlen] = 0;
                if (strvec_contains(out, ptr_to_u64(token*adr)) == 0) {
                    strvec_add(out, ptr_to_u64(token*adr));
                }
                tlen = 0;
            }
        } else {
            if (tlen < MAX_LINE - 1) {
                token[tlen] = c;
                tlen = tlen + 1;
            }
        }
        i = i + 1;
    }
    if (after_colon == 1 && tlen > 0) {
        token[tlen] = 0;
        if (strvec_contains(out, ptr_to_u64(token*adr)) == 0) {
            strvec_add(out, ptr_to_u64(token*adr));
        }
    }
    mfree(data);
}

fn depfile_for_target(u8* target, u8* out, u64 out_size) -> i64 {
    u64 tlen = strlen(target);

    if (tlen > 2 && strcmp(target + tlen - 2, ".o") == 0) {
        if (tlen + 1 > out_size) {
            return(0);
        }
        memcpy(out, target, tlen - 2);
        out[tlen - 2] = 46;
        out[tlen - 1] = 100;
        out[tlen] = 0;
        return(1);
    }

    if (tlen + 3 > out_size) {
        return(0);
    }

    memcpy(out, target, tlen);
    out[tlen] = 46;
    out[tlen + 1] = 100;
    out[tlen + 2] = 0;
    return(1);
}

fn add_depfile_deps(u8* target, StrVec* deps) {
    u8 depfile[MAX_LINE];
    if (depfile_for_target(target, depfile*adr, MAX_LINE) == 0) {
        return;
    }
    stat st;
    u64 ret = sys_stat(depfile*adr, st*adr);
    if (syscall_error(ret) == 1) {
        return;
    }
    StrVec extra;
    strvec_init(extra*adr);
    parse_depfile(depfile*adr, extra*adr);
    u64 i = 0;
    while (i < extra.count) {
        u8* item = strvec_get(extra*adr, i);
        if (strvec_contains(deps, ptr_to_u64(item)) == 0) {
            strvec_add(deps, ptr_to_u64(item));
        }
        i = i + 1;
    }
    strvec_free(extra*adr);
}

fn missing_depfile_for_object(u8* target, StrVec* deps) -> i64 {
    if (ends_with(target, ".o") == 0) {
        return(0);
    }
    u8 depfile[MAX_LINE];
    if (depfile_for_target(target, depfile*adr, MAX_LINE) == 0) {
        return(0);
    }
    stat st;
    u64 ret = sys_stat(depfile*adr, st*adr);
    if (syscall_error(ret) == 0) {
        return(0);
    }
    u64 i = 0;
    while (i < deps->count) {
        u8* dep = strvec_get(deps, i);
        if (ends_with(dep, ".c") == 1 || ends_with(dep, ".cpp") == 1 || ends_with(dep, ".cc") == 1 || ends_with(dep, ".cxx") == 1) {
            return(1);
        }
        i = i + 1;
    }
    return(0);
}

fn add_dependency_flags(u8* target, u8* cmd, u64 cmd_size) {
    if (ends_with(target, ".o") == 0) {
        return;
    }
    if (has_word(cmd, "-c") == 0) {
        return;
    }
    if (has_word(cmd, "-MMD") == 1 || has_word(cmd, "-MD") == 1 || has_word(cmd, "-MM") == 1 || has_word(cmd, "-M") == 1) {
        return;
    }
    u64 len = strlen(cmd);
    u8* add = " -MMD -MP";
    u64 alen = strlen(add);
    if (len + alen + 1 > cmd_size) {
        return;
    }
    memcpy(cmd + len, add, alen + 1);
}

fn find_command(UmkCtx* ctx, u8* name) -> Command* {
    Command* c = ctx->commands;
    while (c != null) {
        if (strcmp(c->name*adr, name) == 0) {
            return(c);
        }
        c = c->next;
    }
    return(null);
}

fn resolve_rule_deps(UmkCtx* ctx, Rule* r, u8* target, StrVec* out) {
    u8 stem[MAX_LINE];
    stem[0] = 0;
    i64 has_stem = 0;
    if (contains_percent(r->target) == 1) {
        has_stem = apply_pattern(target, r->target, stem*adr, MAX_LINE);
    }
    u64 di = 0;
    while (di < r->deps.count) {
        u8 expanded[MAX_LINE];
        expand(ctx, strvec_get(r->deps*adr, di), expanded*adr, MAX_LINE);
        u8 token[MAX_LINE];
        u64 tlen = 0;
        u64 j = 0;
        u64 elen = strlen(expanded*adr);
        while (j <= elen) {
            u8 c = expanded[j];
            if (c == 32 || c == 9 || c == 0) {
                if (tlen > 0) {
                    token[tlen] = 0;
                    u8 buf[MAX_LINE];
                    if (has_stem == 1) {
                        substitute_stem(token*adr, stem*adr, buf*adr, MAX_LINE);
                    } else {
                        u64 blen = tlen;
                        if (blen >= MAX_LINE) {
                            blen = MAX_LINE - 1;
                        }
                        memcpy(buf*adr, token*adr, blen);
                        buf[blen] = 0;
                    }
                    if (strvec_contains(out, ptr_to_u64(buf*adr)) == 0) {
                        strvec_add(out, ptr_to_u64(buf*adr));
                    }
                    tlen = 0;
                }
            } else {
                if (tlen < MAX_LINE - 1) {
                    token[tlen] = c;
                    tlen = tlen + 1;
                }
            }
            j = j + 1;
        }
        di = di + 1;
    }
}

fn find_rule(UmkCtx* ctx, u8* name) -> Rule* {
    Rule* r = ctx->rules;
    while (r != null) {
        if (strcmp(r->target, name) == 0) {
            return(r);
        }
        r = r->next;
    }
    Rule* fallback = null;
    r = ctx->rules;
    while (r != null) {
        if (strcmp(r->target, name) != 0 && match_pattern(name, r->target) == 1) {
            if (fallback == null) {
                fallback = r;
            }
            StrVec deps;
            strvec_init(deps*adr);
            resolve_rule_deps(ctx, r, name, deps*adr);
            i64 all_exist = 1;
            u64 i = 0;
            while (i < deps.count) {
                stat st;
                u64 ret = sys_stat(strvec_get(deps*adr, i), st*adr);
                if (syscall_error(ret) == 1) {
                    all_exist = 0;
                    break;
                }
                i = i + 1;
            }
            strvec_free(deps*adr);
            if (all_exist == 1) {
                return(r);
            }
        }
        r = r->next;
    }
    return(fallback);
}

fn execute_shell_safe(UmkCtx* ctx, u8* cmd_line) -> i64 {
    if (ctx->dry_run == 1) {
        printf("%s\n", ptr_to_u64(cmd_line), 0, 0);
        return(0);
    }
    if (is_blank(cmd_line) == 1) {
        return(0);
    }
    i64 rc = process_exec_shell_wait(cmd_line);
    if (rc < 0) {
        return(1);
    }
    return(rc);
}

fn exec_command_list(UmkCtx* ctx, StrVec* cmds, i64 parallel_allowed) -> i64 {
    u64 i = 0;
    while (i < cmds->count) {
        u8* item = strvec_get(cmds, i);
        if (try_run_assignment(ctx, item) == 1) {
            i = i + 1;
            continue;
        }
        u8 exp[MAX_LINE];
        expand(ctx, item, exp*adr, MAX_LINE);
        u8 line[MAX_LINE];
        strcpy(line*adr, exp*adr);
        trim(line*adr);
        if (is_blank(line*adr) == 1) {
            i = i + 1;
            continue;
        }
        if (starts_with(line*adr, "call ", 5) == 1) {
            u8* targets = line*adr + 5;
            trim(targets);
            u8 token[MAX_LINE];
            u64 tlen = 0;
            u64 j = 0;
            u64 tlen_total = strlen(targets);
            while (j <= tlen_total) {
                u8 c = targets[j];
                if (c == 32 || c == 9 || c == 0) {
                    if (tlen > 0) {
                        token[tlen] = 0;
                        i64 ret = execute_target(ctx, token*adr, parallel_allowed);
                        if (ret != 0) {
                            return(ret);
                        }
                        tlen = 0;
                    }
                } else {
                    if (tlen < MAX_LINE - 1) {
                        token[tlen] = c;
                        tlen = tlen + 1;
                    }
                }
                j = j + 1;
            }
        } else {
            i64 ret = execute_shell_safe(ctx, line*adr);
            if (ret != 0) {
                return(ret);
            }
        }
        i = i + 1;
    }
    return(0);
}

fn exec_flags_of_type(UmkCtx* ctx, Command* c, i64 type, i64 parallel_allowed) -> i64 {
    Flag* f = c->flags;
    while (f != null) {
        if (f->type == type) {
            u64 gi = 0;
            while (gi < ctx->global_flag_count) {
                u8* flag_name = (u8*)ctx->global_flags[gi];
                while (flag_name[0] == 45 || flag_name[0] == 43) {
                    flag_name = flag_name + 1;
                }
                if (strcmp(f->name*adr, flag_name) == 0) {
                    i64 ret = exec_command_list(ctx, f->commands*adr, parallel_allowed);
                    if (ret != 0) {
                        return(ret);
                    }
                    break;
                }
                gi = gi + 1;
            }
        }
        f = f->next;
    }
    return(0);
}

fn execute_command_by_name(UmkCtx* ctx, u8* name, i64 parallel_allowed) -> i64 {
    Command* c = find_command(ctx, name);
    if (c == null) {
        u8 msg[MAX_LINE + 128];
        snprintf(msg*adr, MAX_LINE + 128, "Unknown command: %s", ptr_to_u64(name), 0, 0);
        print_color(ctx, COLOR_RED, msg*adr);
        return(1);
    }
    i64 ret = exec_flags_of_type(ctx, c, 0, parallel_allowed);
    if (ret != 0) {
        return(ret);
    }
    ret = exec_command_list(ctx, c->commands*adr, parallel_allowed);
    if (ret != 0) {
        return(ret);
    }
    return(exec_flags_of_type(ctx, c, 1, parallel_allowed));
}

fn execute_serial_rule(UmkCtx* ctx, u8* target) -> i64 {
    Rule* r = find_rule(ctx, target);
    if (r == null) {
        u8 msg[MAX_LINE + 128];
        snprintf(msg*adr, MAX_LINE + 128, "Unknown rule target: %s", ptr_to_u64(target), 0, 0);
        print_color(ctx, COLOR_RED, msg*adr);
        return(1);
    }
    StrVec actual_deps;
    strvec_init(actual_deps*adr);
    resolve_rule_deps(ctx, r, target, actual_deps*adr);
    add_depfile_deps(target, actual_deps*adr);
    u64 di = 0;
    while (di < actual_deps.count) {
        i64 ret = execute_target(ctx, strvec_get(actual_deps*adr, di), 0);
        if (ret != 0) {
            strvec_free(actual_deps*adr);
            return(ret);
        }
        di = di + 1;
    }
    i64 dirty = ctx->dry_run;
    if (dirty == 0) {
        dirty = needs_rebuild(ctx, target, actual_deps*adr);
    }
    if (dirty == 0 && missing_depfile_for_object(target, actual_deps*adr) == 1) {
        dirty = 1;
    }
    if (dirty == 0) {
        strvec_free(actual_deps*adr);
        return(0);
    }
    u64 ci = 0;
    while (ci < r->commands.count) {
        u8 expanded[MAX_LINE];
        expand_autovars(strvec_get(r->commands*adr, ci), target, actual_deps*adr, expanded*adr, MAX_LINE);
        u8 final_cmd[MAX_LINE];
        expand(ctx, expanded*adr, final_cmd*adr, MAX_LINE);
        add_dependency_flags(target, final_cmd*adr, MAX_LINE);
        i64 ret = execute_shell_safe(ctx, final_cmd*adr);
        if (ret != 0) {
            strvec_free(actual_deps*adr);
            return(ret);
        }
        ci = ci + 1;
    }
    if (ctx->dry_run == 0) {
        add_depfile_deps(target, actual_deps*adr);
        mark_rebuilt(ctx, target, actual_deps*adr);
    }
    strvec_free(actual_deps*adr);
    return(0);
}

fn add_ready_job(UmkCtx* ctx, Job* job) {
    if (job->state != 0 || job->queued == 1) {
        return;
    }
    job->ready_next = null;
    if (ctx->ready_tail != null) {
        ctx->ready_tail->ready_next = job;
    } else {
        ctx->ready_head = job;
    }
    ctx->ready_tail = job;
    ctx->ready_queue_size = ctx->ready_queue_size + 1;
    job->queued = 1;
}

fn pop_ready_job(UmkCtx* ctx) -> Job* {
    if (ctx->ready_head == null) {
        return(null);
    }
    Job* job = ctx->ready_head;
    ctx->ready_head = job->ready_next;
    if (ctx->ready_head == null) {
        ctx->ready_tail = null;
    }
    job->ready_next = null;
    job->queued = 0;
    ctx->ready_queue_size = ctx->ready_queue_size - 1;
    return(job);
}

fn find_job_by_pid(UmkCtx* ctx, i64 pid) -> Job* {
    Job* j = ctx->all_jobs;
    while (j != null) {
        if (j->state == 1 && j->pid == pid) {
            return(j);
        }
        j = j->next;
    }
    return(null);
}

fn find_job_by_target(UmkCtx* ctx, u8* target) -> Job* {
    Job* j = ctx->all_jobs;
    while (j != null) {
        if (strcmp(j->target, target) == 0) {
            return(j);
        }
        j = j->next;
    }
    return(null);
}

fn mark_dependency_done(UmkCtx* ctx, Job* completed) {
    Job* j = ctx->all_jobs;
    while (j != null) {
        if (j->state == 0 && j->deps_remaining > 0) {
            u64 di = 0;
            while (di < j->deps.count) {
                if (strcmp(strvec_get(j->deps*adr, di), completed->target) == 0) {
                    j->deps_remaining = j->deps_remaining - 1;
                    if (j->deps_remaining == 0) {
                        add_ready_job(ctx, j);
                    }
                    break;
                }
                di = di + 1;
            }
        }
        j = j->next;
    }
}

fn free_job_graph(UmkCtx* ctx) {
    Job* j = ctx->all_jobs;
    while (j != null) {
        Job* next = j->next;
        mfree(j->target);
        strvec_free(j->deps*adr);
        strvec_free(j->pre_commands*adr);
        strvec_free(j->final_cmds*adr);
        mfree((u8*)j);
        j = next;
    }
    ctx->all_jobs = null;
    ctx->ready_head = null;
    ctx->ready_tail = null;
    ctx->ready_queue_size = 0;
    ctx->jobs_running = 0;
    ctx->build_failed = 0;
}

fn build_rule_graph(UmkCtx* ctx, u8* target, StrVec* path, i64* err) -> Job* {
    u64 i = 0;
    while (i < path->count) {
        if (strcmp(strvec_get(path, i), target) == 0) {
            write_fd_string(2, "Circular dependency: ");
            u64 j = 0;
            while (j < path->count) {
                write_fd_string(2, strvec_get(path, j));
                write_fd_string(2, " -> ");
                j = j + 1;
            }
            write_fd_string(2, target);
            write_fd_char(2, 10);
            err[0] = 1;
            return(null);
        }
        i = i + 1;
    }
    Job* existing = find_job_by_target(ctx, target);
    if (existing != null) {
        return(existing);
    }
    if (find_command(ctx, target) != null) {
        eprintf("Internal graph error: command '%s' passed as rule dependency\n", ptr_to_u64(target), 0, 0);
        err[0] = 1;
        return(null);
    }
    Rule* r = find_rule(ctx, target);
    Job* job = alloc_job();
    job->target = dup_cstr(target);
    strvec_init(job->deps*adr);
    strvec_init(job->pre_commands*adr);
    strvec_init(job->final_cmds*adr);
    job->state = 0;
    job->queued = 0;
    job->pid = 0;
    job->next = ctx->all_jobs;
    ctx->all_jobs = job;
    if (r == null) {
        stat st;
        u64 ret = sys_stat(target, st*adr);
        if (syscall_error(ret) == 0 || ends_with(target, ".h") == 1 || ends_with(target, ".hpp") == 1) {
            job->kind = JOB_FILE;
            job->deps_remaining = 0;
            return(job);
        }
        u8 msg[MAX_LINE + 128];
        snprintf(msg*adr, MAX_LINE + 128, "Unknown target: %s", ptr_to_u64(target), 0, 0);
        print_color(ctx, COLOR_RED, msg*adr);
        err[0] = 1;
        return(null);
    }
    job->kind = JOB_RULE;
    job->rule = r;
    strvec_add(path, ptr_to_u64(target));
    StrVec deps;
    strvec_init(deps*adr);
    resolve_rule_deps(ctx, r, target, deps*adr);
    add_depfile_deps(target, deps*adr);
    u64 di = 0;
    while (di < deps.count) {
        u8* dep = strvec_get(deps*adr, di);
        if (find_command(ctx, dep) != null) {
            if (strvec_contains(job->pre_commands*adr, ptr_to_u64(dep)) == 0) {
                strvec_add(job->pre_commands*adr, ptr_to_u64(dep));
            }
            job->forced = 1;
        } else {
            Job* dj = build_rule_graph(ctx, dep, path, err);
            if (dj == null) {
                strvec_pop(path);
                strvec_free(deps*adr);
                return(null);
            }
            if (strvec_contains(job->deps*adr, ptr_to_u64(dep)) == 0) {
                strvec_add(job->deps*adr, ptr_to_u64(dep));
                job->deps_remaining = job->deps_remaining + 1;
            }
        }
        di = di + 1;
    }
    strvec_pop(path);
    strvec_free(deps*adr);
    return(job);
}

fn job_prepare_commands(UmkCtx* ctx, Job* job) -> i64 {
    strvec_clear(job->final_cmds*adr);
    if (job->rule == null) {
        return(0);
    }
    Rule* r = job->rule;
    u64 ci = 0;
    while (ci < r->commands.count) {
        u8 expanded[MAX_LINE];
        expand_autovars(strvec_get(r->commands*adr, ci), job->target, job->deps*adr, expanded*adr, MAX_LINE);
        u8 final_cmd[MAX_LINE];
        expand(ctx, expanded*adr, final_cmd*adr, MAX_LINE);
        add_dependency_flags(job->target, final_cmd*adr, MAX_LINE);
        strvec_add(job->final_cmds*adr, ptr_to_u64(final_cmd*adr));
        ci = ci + 1;
    }
    return(0);
}

fn handle_sigint_handler(u64 signum) {
    UmkCtx* ctx = umk_global:active_ctx;
    if (ctx == null) {
        return;
    }
    ctx->interrupted = 1;
    Job* j = ctx->all_jobs;
    while (j != null) {
        if (j->state == 1 && j->pid > 0) {
            process_kill(j->pid, SIGTERM);
        }
        j = j->next;
    }
}

fn wait_if_exited(i64 status) -> i64 {
    if ((status & 127) == 0) {
        return(1);
    }
    return(0);
}

fn execute_parallel_rule(UmkCtx* ctx, u8* target_name) -> i64 {
    u8 clean[MAX_LINE];
    if (strlen(target_name) >= MAX_LINE) {
        return(1);
    }
    strcpy(clean*adr, target_name);
    trim(clean*adr);
    if (strlen(clean*adr) == 0) {
        return(0);
    }
    UmkCtx* old_active = umk_global:active_ctx;
    umk_global:active_ctx = ctx;
    SignalHandler handler;
    signal_init_handler(handler*adr);
    signal_set_handler(handler*adr, handle_sigint_handler);
    signal_install(handler*adr, SIGINT);
    ctx->all_jobs = null;
    ctx->ready_head = null;
    ctx->ready_tail = null;
    ctx->ready_queue_size = 0;
    ctx->jobs_running = 0;
    ctx->build_failed = 0;
    ctx->interrupted = 0;
    strvec_init(ctx->done_commands*adr);
    i64 err = 0;
    StrVec path;
    strvec_init(path*adr);
    Job* root = build_rule_graph(ctx, clean*adr, path*adr, err*adr);
    strvec_free(path*adr);
    if (root == null) {
        free_job_graph(ctx);
        strvec_free(ctx->done_commands*adr);
        umk_global:active_ctx = old_active;
        return(1);
    }
    Job* j = ctx->all_jobs;
    while (j != null) {
        if (j->deps_remaining == 0) {
            add_ready_job(ctx, j);
        }
        j = j->next;
    }
    while ((ctx->ready_queue_size > 0 || ctx->jobs_running > 0) && ctx->build_failed == 0 && ctx->interrupted == 0) {
        while (ctx->ready_queue_size > 0 && ctx->jobs_running < ctx->parallel_jobs && ctx->build_failed == 0 && ctx->interrupted == 0) {
            Job* job = pop_ready_job(ctx);
            if (job == null) {
                break;
            }
            if (job->state != 0) {
                continue;
            }
            if (job->pre_commands.count > 0) {
                u64 pci = 0;
                while (pci < job->pre_commands.count) {
                    u8* cname = strvec_get(job->pre_commands*adr, pci);
                    if (strvec_contains(ctx->done_commands*adr, ptr_to_u64(cname)) == 0) {
                        i64 rc = execute_command_by_name(ctx, cname, 0);
                        if (rc != 0) {
                            ctx->build_failed = 1;
                            break;
                        }
                        strvec_add(ctx->done_commands*adr, ptr_to_u64(cname));
                    }
                    pci = pci + 1;
                }
                if (ctx->build_failed == 1) {
                    break;
                }
            }
            if (job->kind == JOB_FILE) {
                job->state = 2;
                mark_dependency_done(ctx, job);
                continue;
            }
            i64 dirty = job->forced;
            if (dirty == 0 && ctx->dry_run == 0) {
                dirty = needs_rebuild(ctx, job->target, job->deps*adr);
            }
            if (dirty == 0 && ctx->dry_run == 0 && missing_depfile_for_object(job->target, job->deps*adr) == 1) {
                dirty = 1;
            }
            if (dirty == 0 && ctx->dry_run == 0) {
                job->state = 2;
                mark_dependency_done(ctx, job);
                continue;
            }
            if (job_prepare_commands(ctx, job) != 0) {
                ctx->build_failed = 1;
                break;
            }
            if (ctx->dry_run == 1) {
                u64 ci = 0;
                while (ci < job->final_cmds.count) {
                    printf("%s\n", ptr_to_u64(strvec_get(job->final_cmds*adr, ci)), 0, 0);
                    ci = ci + 1;
                }
                job->state = 2;
                mark_dependency_done(ctx, job);
                continue;
            }
            job->state = 1;
            ctx->jobs_running = ctx->jobs_running + 1;
            i64 pid = process_fork();
            if (pid < 0) {
                ctx->jobs_running = ctx->jobs_running - 1;
                job->state = 0;
                ctx->build_failed = 1;
                break;
            }
            if (pid == 0) {
                signal_default(SIGINT);
                umk_global:active_ctx = null;
                i64 rc = 0;
                u64 ci = 0;
                while (ci < job->final_cmds.count) {
                    rc = execute_shell_safe(ctx, strvec_get(job->final_cmds*adr, ci));
                    if (rc != 0) {
                        break;
                    }
                    ci = ci + 1;
                }
                process_exit(rc & 255);
            }
            job->pid = pid;
        }
        if (ctx->build_failed == 1 || ctx->interrupted == 1) {
            break;
        }
        if (ctx->jobs_running > 0) {
            ProcessInfo info;
            i64 done = process_wait_all(info*adr);
            if (done > 0) {
                Job* job = find_job_by_pid(ctx, done);
                ctx->jobs_running = ctx->jobs_running - 1;
                if (job != null) {
                    job->pid = 0;
                    i64 exited = wait_if_exited(info.status);
                    if (info.exit_code == 0 && (info.status == 0 || exited == 1)) {
                        job->state = 2;
                        add_depfile_deps(job->target, job->deps*adr);
                        mark_rebuilt(ctx, job->target, job->deps*adr);
                        mark_dependency_done(ctx, job);
                    } else {
                        job->state = 2;
                        ctx->build_failed = 1;
                        u8 msg[MAX_LINE + 128];
                        if (exited == 1) {
                            snprintf(msg*adr, MAX_LINE + 128, "Job %s failed with exit code %v", ptr_to_u64(job->target), (u64)info.exit_code, 0);
                        } else {
                            snprintf(msg*adr, MAX_LINE + 128, "Job %s terminated abnormally", ptr_to_u64(job->target), 0, 0);
                        }
                        print_color(ctx, COLOR_RED, msg*adr);
                    }
                }
            } else if (done < 0) {
                if (ctx->interrupted == 0) {
                    ctx->build_failed = 1;
                }
                break;
            } else {
                break;
            }
        }
    }
    if (ctx->jobs_running > 0) {
        Job* k = ctx->all_jobs;
        while (k != null) {
            if (k->state == 1 && k->pid > 0) {
                process_kill(k->pid, SIGTERM);
            }
            k = k->next;
        }
        while (ctx->jobs_running > 0) {
            ProcessInfo info;
            i64 done = process_wait_all(info*adr);
            if (done > 0) {
                ctx->jobs_running = ctx->jobs_running - 1;
                Job* job = find_job_by_pid(ctx, done);
                if (job != null) {
                    job->pid = 0;
                    job->state = 2;
                }
            } else {
                break;
            }
        }
    }
    i64 ret = 0;
    if (ctx->build_failed == 1 || ctx->interrupted == 1) {
        ret = 1;
    }
    free_job_graph(ctx);
    strvec_free(ctx->done_commands*adr);
    umk_global:active_ctx = old_active;
    return(ret);
}

fn execute_target(UmkCtx* ctx, u8* target, i64 parallel_allowed) -> i64 {
    u8 clean[MAX_LINE];
    if (strlen(target) >= MAX_LINE) {
        return(1);
    }
    strcpy(clean*adr, target);
    trim(clean*adr);
    if (strlen(clean*adr) == 0) {
        return(0);
    }
    Command* c = find_command(ctx, clean*adr);
    if (c != null) {
        return(execute_command_by_name(ctx, clean*adr, parallel_allowed));
    }
    Rule* r = find_rule(ctx, clean*adr);
    if (r != null) {
        if (parallel_allowed == 1 && ctx->parallel_jobs > 1) {
            return(execute_parallel_rule(ctx, clean*adr));
        }
        return(execute_serial_rule(ctx, clean*adr));
    }
    stat st;
    u64 ret = sys_stat(clean*adr, st*adr);
    if (syscall_error(ret) == 0) {
        return(0);
    }
    if (ends_with(clean*adr, ".h") == 1 || ends_with(clean*adr, ".hpp") == 1) {
        return(0);
    }
    u8 msg[MAX_LINE + 128];
    snprintf(msg*adr, MAX_LINE + 128, "Unknown target: %s", ptr_to_u64(clean*adr), 0, 0);
    print_color(ctx, COLOR_RED, msg*adr);
    return(1);
}

fn get_cpu_count_local() -> i64 {
    i64 count = 0;
    i64 fd = file_open("/proc/cpuinfo", O_RDONLY, 0);
    if (syscall_error((u64)fd) == 1) {
        return(1);
    }
    FileReader reader;
    file_reader_init(reader*adr, fd);
    u8 line[256];
    while (file_reader_next_line(reader*adr, line*adr, 256) >= 0) {
        if (starts_with(line*adr, "processor", 9) == 1) {
            count = count + 1;
        }
    }
    file_close((u64)fd);
    if (count == 0) {
        return(1);
    }
    return(count);
}

fn parse_int_value(u8* s, i64* out) -> i64 {
    u64 i = 0;
    while (s[i] != 0 && is_space_char(s[i]) == 1) {
        i = i + 1;
    }
    i64 sign = 1;
    if (s[i] == 45) {
        sign = -1;
        i = i + 1;
    } else if (s[i] == 43) {
        i = i + 1;
    }
    i64 val = 0;
    i64 has = 0;
    while (is_digit_char(s[i]) == 1) {
        val = val * 10 + (s[i] - 48);
        has = 1;
        i = i + 1;
    }
    if (has == 0) {
        return(0);
    }
    out[0] = sign * val;
    return(1);
}

fn parse_job_count(UmkCtx* ctx, u8* value) -> i64 {
    if (strcmp(value, "auto") == 0) {
        ctx->parallel_auto = 1;
        ctx->j_from_cmdline = 0;
        return(0);
    }
    i64 n = 0;
    if (parse_int_value(value, n*adr) == 0 || n <= 0) {
        eprintf("error: invalid job count '%s'\n", ptr_to_u64(value), 0, 0);
        return(-1);
    }
    ctx->parallel_jobs = n;
    ctx->j_from_cmdline = 1;
    return(0);
}

fn free_all(UmkCtx* ctx) {
    Rule* r = ctx->rules;
    while (r != null) {
        Rule* next = r->next;
        mfree(r->target);
        strvec_free(r->deps*adr);
        strvec_free(r->commands*adr);
        mfree((u8*)r);
        r = next;
    }
    Command* c = ctx->commands;
    while (c != null) {
        Command* next = c->next;
        strvec_free(c->commands*adr);
        Flag* f = c->flags;
        while (f != null) {
            Flag* nextf = f->next;
            strvec_free(f->commands*adr);
            mfree((u8*)f);
            f = nextf;
        }
        mfree((u8*)c);
        c = next;
    }
    Variable* v = ctx->variables;
    while (v != null) {
        Variable* next = v->next;
        mfree(v->value);
        mfree((u8*)v);
        v = next;
    }
    CacheEntry* ce = ctx->cache;
    while (ce != null) {
        CacheEntry* next = ce->next;
        mfree(ce->path);
        mfree((u8*)ce);
        ce = next;
    }
    RuntimeHash* rh = ctx->rt_hashes;
    while (rh != null) {
        RuntimeHash* next = rh->next;
        mfree(rh->path);
        mfree((u8*)rh);
        rh = next;
    }
}

fn main(u64 argc, u64 argv, u64 envp) -> u64 {
    mem_init(67108864);
    process_set_envp(envp);
    UmkCtx ctx;
    memset(ctx*adr, 0, sizeof(UmkCtx));
    ctx.parallel_jobs = 1;
    ctx.use_color = 1;
    u64 i = 1;
    while (i < argc) {
        u8* arg = get_arg(argv, i);
        if (strcmp(arg, "-h") == 0 || strcmp(arg, "--help") == 0) {
            print_usage_stdout();
            return(0);
        }
        if (strcmp(arg, "-v") == 0 || strcmp(arg, "--version") == 0) {
            print_version_stdout();
            return(0);
        }
        i = i + 1;
    }
    u64 target_index = 0;
    u8* target = null;
    i = 1;
    while (i < argc) {
        u8* arg = get_arg(argv, i);
        if (arg[0] == 45) {
            if (strcmp(arg, "-j") == 0 || strcmp(arg, "--jobs") == 0) {
                i = i + 1;
            }
            i = i + 1;
            continue;
        }
        target = arg;
        target_index = i;
        break;
    }
    if (target == null) {
        print_usage_stderr();
        return(1);
    }
    u64 gsize = argc;
    if (gsize == 0) {
        gsize = 1;
    }
    ctx.global_flags = alloc_u64_array(gsize);
    ctx.global_flag_count = 0;
    i = 1;
    while (i < argc) {
        if (i == target_index) {
            i = i + 1;
            continue;
        }
        u8* arg = get_arg(argv, i);
        if (strcmp(arg, "-h") == 0 || strcmp(arg, "--help") == 0 || strcmp(arg, "-v") == 0 || strcmp(arg, "--version") == 0) {
            i = i + 1;
            continue;
        }
        if (strcmp(arg, "-j") == 0 || strcmp(arg, "--jobs") == 0) {
            if (i + 1 < argc) {
                i = i + 1;
                if (parse_job_count(ctx*adr, get_arg(argv, i)) != 0) {
                    mfree((u8*)ctx.global_flags);
                    return(1);
                }
            } else {
                eprintf("error: %s requires an argument\n", ptr_to_u64(arg), 0, 0);
                mfree((u8*)ctx.global_flags);
                return(1);
            }
        } else if (starts_with(arg, "-j", 2) == 1 && is_digit_char(arg[2]) == 1) {
            if (parse_job_count(ctx*adr, arg + 2) != 0) {
                mfree((u8*)ctx.global_flags);
                return(1);
            }
        } else if (starts_with(arg, "--jobs=", 7) == 1) {
            if (parse_job_count(ctx*adr, arg + 7) != 0) {
                mfree((u8*)ctx.global_flags);
                return(1);
            }
        } else if (strcmp(arg, "-n") == 0 || strcmp(arg, "--dry-run") == 0) {
            ctx.dry_run = 1;
        } else if (strcmp(arg, "--no-color") == 0) {
            ctx.use_color = 0;
        } else {
            ctx.global_flags[ctx.global_flag_count] = (u64)arg;
            ctx.global_flag_count = ctx.global_flag_count + 1;
        }
        i = i + 1;
    }
    load_cache(ctx*adr);
    parse_umkfile(ctx*adr, "UMK");
    if (ctx.j_from_cmdline == 0 && ctx.parallel_auto == 1) {
        ctx.parallel_jobs = get_cpu_count_local();
    }
    if (ctx.parallel_jobs < 1) {
        ctx.parallel_jobs = 1;
    }
    i64 parallel_allowed = 0;
    if (ctx.parallel_jobs > 1) {
        parallel_allowed = 1;
    }
    i64 ret = execute_target(ctx*adr, target, parallel_allowed);
    save_cache(ctx*adr);
    mfree((u8*)ctx.global_flags);
    free_all(ctx*adr);
    return((u64)ret);
}
