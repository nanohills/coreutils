#ifndef UTIL_H
#define UTIL_H

#include <stdbool.h>
#include <stdio.h>

extern const char *program_name;

bool streq(const char *a, const char *b);    
void error_out(const char *format, ...);
void warn_file(const char *filename);
int digits(size_t n);

#endif
