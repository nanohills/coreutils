#include <stdarg.h>
#include <stdbool.h>
#include <stdio.h>
#include <string.h>

#include "util.h"

#define AUTHOR "Yasho"
#define COPYRIGHT "nano"
#define VERSION "1.0"
#define REPO_URL "https://github.com/nanohills/coreutils"


typedef struct opt_type {
    char short_option;
    const char *long_option;
    const char *description;
    bool flag;
} opt_type;


static opt_type opts[] = {
    {'l', "lines",           "print the newline counts",              false},
    {'w', "words",           "print the word counts",                 false},
    {'m', "chars",           "print the character counts",            false},
    {'c', "bytes",           "print the byte counts",                 false},
    {'L', "max-line-length", "print the maximum display width",       false},
    {'\0', "help",           "display this help and exit",            false},
    {'\0', "version",        "output version information and exit",   false},
};

#define NDEFS (sizeof(opts)/sizeof(opt_type))

void print_version();
void print_help();
void error_out(const char *format, ...);
void check_long_opt(const char *opt);
void check_short_opts(const char *opt);

bool streq(const char *a, const char *b);

int main(int argc, char *argv[]) {
    // remove everything before and including the '/'
    char *slash = strrchr(argv[0], '/');
    program_name = slash ? slash + 1 : argv[0];

    char *files[argc];
    int total_files = 0;

    bool end_options = false;

    for (int i = 1; i < argc; i++) {

        if (argv[i][0] == '-' && !end_options) {

            if (streq(argv[i], "--")) {
                end_options = true;
                continue;
            }

            // stdin
            if (streq(argv[i], "-")) {
                files[total_files] = NULL;
                total_files++;
                continue;
            }

            // long options
            if (argv[i][1] == '-') {
                check_long_opt(argv[i]);
                continue;
            }

            // short options
            check_short_opts(argv[i]);

        } else {
            files[total_files] = argv[i];
            total_files++;
            continue;
        }
    }

    for (int i = 0; i < total_files; i++) {
        if (files[i]) {
            printf("file %d: %s\n", i + 1, files[i]);
        } else {
            printf("file %d: [stdin]\n", i + 1);
        }
    }
}

void print_version() {
    printf("%s (coreutils) " VERSION "\n", program_name);
    printf(
        "License GPLv3+: GNU GPL version 3 or later "
        "<https://gnu.org/licenses/gpl.html>\n"
        "Copyright (C) 2026 " COPYRIGHT "\n"
        "This is free software: you are free to change and redistribute it.\n\n"

        "Written by " AUTHOR ".\n");
}

void print_help() {
    printf("Usage: %s [OPTION]... [FILE]...\n", program_name);
    printf("Print newline, word, and byte counts for each FILE, and a total "
           "line if\n"
           "more than one FILE is specified.  A word is a nonempty sequence of "
           "non white\n"
           "space delimited by white space characters or by start or end of "
           "input.\n\n"

           "With no FILE, or when FILE is -, read standard input.\n\n"

           "The options below may be used to select which counts are printed, "
           "always in\n"
           "the following order: newline, word, character, byte, maximum line "
           "length.\n");

    for (size_t i = 0; i < NDEFS; i++) {
        if (opts[i].short_option)
            printf("  -%c, --%s\n         %s\n", opts[i].short_option, opts[i].long_option, opts[i].description);
        else
            printf("       --%s\n         %s\n", opts[i].long_option, opts[i].description);
    }

    printf("Report bugs to: <" REPO_URL ">\n");
}

void check_long_opt(const char *opt) {
    for (size_t j = 0; j < NDEFS; j++) {
        if (streq(opt+2, opts[j].long_option)) {
            opts[j].flag = true;
            return;
        }
    }

    error_out("unrecognized option '%s'", opt);
}

void check_short_opts(const char *opt) {
    for (int j = 1; opt[j] != '\0'; j++) {
        bool no_flag_matched = true;
        for (size_t k = 0; k < NDEFS; k++) {
            if (opt[j] == opts[k].short_option) {
                opts[k].flag = true;
                no_flag_matched = false;
            }
        }

        if (no_flag_matched) {
            error_out("invalid option -- '%c'", opt[j]);
        }
    }
}
