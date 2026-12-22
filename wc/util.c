#include <stdarg.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "util.h"

// default name
const char *program_name = "wc";

bool streq(const char *a, const char *b) { return strcmp(a, b) == 0; }

void error_out(const char *format, ...) {
    char buffer[256];

    va_list args;
    va_start(args, format);

    vsnprintf(buffer, sizeof(buffer), format, args);

    va_end(args);

    fprintf(stderr, "%s: %s\n", program_name, buffer);
    fprintf(stderr, "Try '%s --help' for more information.\n", program_name);
    exit(1);
};
