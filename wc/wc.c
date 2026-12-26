#include <ctype.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "util.h"

#define AUTHOR "Yasho"
#define COPYRIGHT "nano"
#define VERSION "1.0"
#define REPO_URL "https://github.com/nanohills/coreutils"

#define CLR_WHITE "\033[1;97m"
#define CLR_RESET "\033[0m"

typedef struct opt_type {
    char short_option;
    const char *long_option;
    bool *flag;
    const char *description;
} opt_type;

struct opt_prototype {
    bool bytes;
    bool chars;
    bool lines;
    bool max_length;
    bool words;
    bool help;
    bool version;
};

struct opt_prototype options = {0};

#define NL "\n         "

static opt_type opts[] = {
    {'c', "bytes", &options.bytes, "print the byte counts"},
    {'m', "chars", &options.chars, "print the character counts"},
    {'l', "lines", &options.lines, "print the newline counts"},
    {'L', "max-line-length", &options.max_length,
     "print the maximum display width"},
    {'w', "words", &options.words, "print the word counts"},
    {'\0', "help", &options.help, "display this help and exit"},
    {'\0', "version", &options.version, "output version information and exit"},
};

#define NDEFS (sizeof(opts) / sizeof(opt_type))

void print_version();
void print_help();
void check_long_opt(const char *opt);
void check_short_opts(const char *opt);


int main(int argc, char *argv[]) {

    bool ok = true;

    // remove everything before and including the '/'
    char *slash = strrchr(argv[0], '/');
    program_name = slash ? slash + 1 : argv[0];

    char *files[argc];
    int total_files = 0;

    bool end_options = false;

    for (int i = 1; i < argc; i++) {

        if (argv[i][0] == '-' && !end_options) {

            // end options after '--'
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

    // if no arguments, take stdin as file
    if (total_files == 0) {
        files[0] = NULL;
        total_files = 1;
    }

    if (options.help) {
        print_help();
        return 0;
    }

    if (options.version) {
        print_version();
        return 0;
    }

    // reading files
    for (int i = 0; i < total_files; i++) {
        const char *filename = files[i];

        if (filename == NULL)
            // stdin
            // TODO
            continue;

        FILE *fptr = fopen(filename, "rb");
        if (fptr == NULL) {
            warn_file(filename);
            ok = false;
            continue;
        }

        unsigned char buf[4096];
        size_t n, lines = 0, words = 0, chars = 0, bytes = 0;
        bool prev_space = true;

        while ((n = fread(buf, 1, sizeof buf, fptr)) > 0) {
            bytes += n;
            for (size_t j = 0; j < n; j++) {
                bool space = isspace(buf[j]);
                lines += buf[j] == '\n';
                words += prev_space && !space;
                chars +=
                    (buf[j] & 0xC0) != 0x80; // skip UTF-8 continuation bytes
                prev_space = space;
            }
        }

        if (ferror(fptr)) { // e.g. filename is a directory
            warn_file(filename);
            ok = false;
            fclose(fptr);
            continue;
        }

        fclose(fptr);

        // padding width
        int width = 1;


        // none of the options are selected -> print all 3
        bool none = !(options.lines || options.words || options.bytes);

        struct to_print {
            bool enabled;
            size_t count;
        } flags[] = {{options.lines || none, lines},
                     {options.words || none, words},
                     {options.bytes || none, bytes},
                     {options.chars, chars}};

        int selected_options = 0;

        for (int i = 0; i < 4; i++)
            selected_options += flags[i].enabled;

        // if more than one options selected
        if (selected_options > 1) {
            width = digits(bytes);
        }

        for (int i = 0; i < 4; i++) {
            if (flags[i].enabled)
            printf("%*zu ", width, flags[i].count);
        }

        if (filename) {
            printf("%s\n", filename);
        }
    }

    return ok ? 0 : 1;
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
            printf(CLR_WHITE "  -%c, --%s" CLR_RESET NL "%s\n",
                   opts[i].short_option, opts[i].long_option,
                   opts[i].description);
        else
            printf(CLR_WHITE "      --%s" CLR_RESET NL "%s\n",
                   opts[i].long_option, opts[i].description);
    }

    printf("\nReport bugs to: <" REPO_URL ">\n");
}

void check_long_opt(const char *opt) {
    for (size_t j = 0; j < NDEFS; j++) {
        if (streq(opt + 2, opts[j].long_option)) {
            *opts[j].flag = true;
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
                *opts[k].flag = true;
                no_flag_matched = false;
            }
        }

        if (no_flag_matched) {
            error_out("invalid option -- '%c'", opt[j]);
        }
    }
}