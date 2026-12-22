CFLAGS  = -Wall -Wextra -std=c11 -g -fsanitize=address,undefined
LDFLAGS = -fsanitize=address,undefined

wc: wc.c util.c util.h
	$(CC) $(CFLAGS) $(LDFLAGS) $(filter %.c,$^) -o $@
