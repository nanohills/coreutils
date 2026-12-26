#include "util.h"
#include <errno.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

const char *program_name = "wc";

/* Check the equality of two strings */
bool streq(const char *a, const char *b) { return strcmp(a, b) == 0; }

/* Print error message to stderr and exit the program. */
void error_out(const char *format, ...) {
    va_list args;
    va_start(args, format);

    fprintf(stderr, "%s: ", program_name);
    vfprintf(stderr, format, args);
    fprintf(stderr, "\nTry '%s --help' for more information.\n", program_name);

    va_end(args);
    exit(1);
}

/* Print error messages for files */
void warn_file(const char *filename) {
    fprintf(stderr, "%s: %s: %s\n", program_name, filename, strerror(errno));
}

int digits(size_t n) {
    int d = 1;
    while (n >= 10) {
        n /= 10;
        d++;
    }
    return d;
}
