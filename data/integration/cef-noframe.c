/*
 * cef_noframe: remove Spotify's CEF Views title bar on Wayland.
 *
 * Based on AlpSha/spotify-no-titlebar src/cef_noframe.c.
 * Copyright (c) 2026 AlpSha.
 *
 * MIT License
 *
 * Permission is hereby granted, free of charge, to any person obtaining a copy
 * of this software and associated documentation files (the "Software"), to deal
 * in the Software without restriction, including without limitation the rights
 * to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 * copies of the Software, and to permit persons to whom the Software is
 * furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in all
 * copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 * OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
 * SOFTWARE.
 *
 * This LD_PRELOAD shim interposes cef_window_create_top_level and rewrites
 * two callbacks in the cef_window_delegate_t passed by Spotify:
 *
 *     is_frameless()                -> return 1
 *     with_standard_window_buttons() -> return 0
 *
 * The shim checks the delegate's self-reported size before patching, so a CEF
 * layout change fails safe by leaving the delegate untouched. The defaults
 * below match CEF branches 7559 and 7922 and are validated at runtime on
 * newer branches such as 8078 (x86-64).
 *
 * Runtime overrides:
 *   CEF_NOFRAME_OFFSET=<n>       override is_frameless byte offset
 *   CEF_NOFRAME_BTNS_OFFSET=<n>  override with_standard_window_buttons offset
 *   CEF_NOFRAME_DEBUG=1          log actions to stderr
 *   CEF_NOFRAME_DISABLE=1        passthrough without patching
 */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>

#define DEFAULT_OFF_IS_FRAMELESS   208
#define DEFAULT_OFF_WITH_STD_BTNS  216

typedef int (*cb_fn)(void *self, void *window);

static int force_frameless(void *self, void *window)  { (void)self; (void)window; return 1; }
static int force_no_buttons(void *self, void *window) { (void)self; (void)window; return 0; }

static long env_long(const char *name, long fallback) {
    const char *v = getenv(name);
    if (!v || !*v) return fallback;
    char *end = NULL;
    long n = strtol(v, &end, 0);
    return (end && *end == '\0') ? n : fallback;
}

void *cef_window_create_top_level(void *delegate) {
    static void *(*real)(void *) = NULL;
    if (!real) real = dlsym(RTLD_NEXT, "cef_window_create_top_level");

    int debug = getenv("CEF_NOFRAME_DEBUG") != NULL;

    if (delegate && getenv("CEF_NOFRAME_DISABLE") == NULL) {
        size_t sz = *(size_t *)delegate;
        long off_fl  = env_long("CEF_NOFRAME_OFFSET",      DEFAULT_OFF_IS_FRAMELESS);
        long off_btn = env_long("CEF_NOFRAME_BTNS_OFFSET", DEFAULT_OFF_WITH_STD_BTNS);
        long need = (off_fl > off_btn ? off_fl : off_btn) + (long)sizeof(void *);

        if ((long)sz >= need && off_fl > 0) {
            *(cb_fn *)((char *)delegate + off_fl) = force_frameless;
            if (off_btn > 0)
                *(cb_fn *)((char *)delegate + off_btn) = force_no_buttons;
            if (debug)
                fprintf(stderr,
                    "[cef-noframe] frameless forced (delegate size=%zu, "
                    "is_frameless@%ld, buttons@%ld)\n", sz, off_fl, off_btn);
        } else if (debug) {
            fprintf(stderr,
                "[cef-noframe] SKIP: delegate size=%zu < required %ld "
                "(wrong offsets for this CEF version?)\n", sz, need);
        }
    } else if (debug) {
        fprintf(stderr, "[cef-noframe] passthrough (disabled or null delegate)\n");
    }
    return real(delegate);
}
