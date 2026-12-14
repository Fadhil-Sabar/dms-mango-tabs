#include <fcntl.h>
#include <linux/input.h>
#include <sys/ioctl.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#define MAX_FDS 16
#define BITS_PER_LONG (sizeof(long) * 8)
#define TEST_BIT(arr, bit) ((arr[(bit) / BITS_PER_LONG] >> ((bit) % BITS_PER_LONG)) & 1UL)

static const int alt_keys[] = { KEY_LEFTALT, KEY_RIGHTALT };

static int has_alt(const unsigned long *bits)
{
	for (size_t i = 0; i < sizeof(alt_keys) / sizeof(alt_keys[0]); i++)
		if (TEST_BIT(bits, alt_keys[i]))
			return 1;
	return 0;
}

static int alt_held(const int *fds, int n)
{
	unsigned long state[KEY_CNT / BITS_PER_LONG + 1];
	for (int i = 0; i < n; i++) {
		memset(state, 0, sizeof(state));
		if (ioctl(fds[i], EVIOCGKEY(sizeof(state)), state) < 0)
			continue;
		if (has_alt(state))
			return 1;
	}
	return 0;
}

static int parse_key_bits(const char *hex, unsigned long *bits, size_t nlongs)
{
	char *copy = strdup(hex);
	char *words[KEY_CNT / 32 + 2];
	int count = 0;
	if (!copy)
		return -1;
	for (char *tok = strtok(copy, " \n"); tok && count < (int)(sizeof(words) / sizeof(words[0])); tok = strtok(NULL, " \n"))
		words[count++] = tok;
	memset(bits, 0, nlongs * sizeof(long));
	for (int i = 0; i < count && (size_t)i < nlongs; i++)
		bits[i] = strtoul(words[count - 1 - i], NULL, 16);
	free(copy);
	return 0;
}

static int open_keyboards(int *fds)
{
	FILE *f = fopen("/proc/bus/input/devices", "r");
	char line[4096];
	char handlers[512] = "";
	unsigned long bits[KEY_CNT / BITS_PER_LONG + 1];
	int n = 0;
	if (!f)
		return 0;
	while (fgets(line, sizeof(line), f)) {
		if (!strncmp(line, "H: Handlers=", 12)) {
			strncpy(handlers, line + 12, sizeof(handlers) - 1);
			handlers[sizeof(handlers) - 1] = 0;
		} else if (!strncmp(line, "B: KEY=", 7)) {
			if (parse_key_bits(line + 7, bits, sizeof(bits) / sizeof(bits[0])) || !has_alt(bits))
				continue;
			for (char *tok = strtok(handlers, " \n"); tok && n < MAX_FDS; tok = strtok(NULL, " \n")) {
				char path[64];
				if (strncmp(tok, "event", 5))
					continue;
				snprintf(path, sizeof(path), "/dev/input/%s", tok);
				int fd = open(path, O_RDONLY | O_NONBLOCK | O_CLOEXEC);
				if (fd >= 0)
					fds[n++] = fd;
			}
			handlers[0] = 0;
		} else if (line[0] == '\n') {
			handlers[0] = 0;
		}
	}
	fclose(f);
	return n;
}

static double now(void)
{
	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	return ts.tv_sec + ts.tv_nsec / 1e9;
}

int main(void)
{
	int fds[MAX_FDS];
	struct pollfd pfds[MAX_FDS];
	struct input_event ev[64];
	int n = open_keyboards(fds);
	if (n == 0) {
		puts("unavailable");
		return 1;
	}
	for (int i = 0; i < n; i++)
		pfds[i] = (struct pollfd){ .fd = fds[i], .events = POLLIN };
	double deadline = now() + 60;
	while (alt_held(fds, n)) {
		int remaining = (int)((deadline - now()) * 1000);
		if (remaining <= 0) {
			puts("timeout");
			return 0;
		}
		if (poll(pfds, n, remaining < 1000 ? remaining : 1000) < 0)
			continue;
		for (int i = 0; i < n; i++)
			if (pfds[i].revents & POLLIN)
				while (read(fds[i], ev, sizeof(ev)) > 0)
					;
	}
	puts("released");
	fflush(stdout);
	_exit(0);
}
