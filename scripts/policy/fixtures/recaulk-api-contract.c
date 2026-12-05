#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/uio.h>
#include <unistd.h>

extern ssize_t preadv(int, const struct iovec *, int, off_t);
extern ssize_t pwritev(int, const struct iovec *, int, off_t);

static int check_strtonum(void)
{
    const char *error = "sentinel";
    if (strtonum("  +42", 0, 99, &error) != 42 || error != NULL)
        return 1;
    if (strtonum("12 ", 0, 99, &error) != 0 || errno != EINVAL ||
        error == NULL || strcmp(error, "invalid") != 0)
        return 1;
    if (strtonum("100", 0, 99, &error) != 0 || errno != ERANGE ||
        error == NULL || strcmp(error, "too large") != 0)
        return 1;
    return 0;
}

static int check_aligned_alloc(void)
{
    unsigned char *block = aligned_alloc(64, 128);
    if (block == NULL)
        return 1;
    int failed = (uintptr_t)block % 64 != 0;
    memset(block, 0x5a, 128);
    free(block);

    errno = 0;
    size_t invalid_alignment = 24;
    block = aligned_alloc(invalid_alignment, 48);
    failed |= block != NULL || errno != EINVAL;
    free(block);
    return failed;
}

static int check_positional_io(void)
{
    char path[] = "contract-data.XXXXXX";
    int fd = mkstemp(path);
    if (fd < 0)
        return 1;
    int failed = unlink(path) != 0;
    char first[] = "abc", second[] = "def";
    char readback[8] = {0};
    struct iovec write_parts[] = {{first, 3}, {second, 3}};
    struct iovec read_parts[] = {{readback, 2}, {readback + 2, 5}};

    failed |= lseek(fd, 1, SEEK_SET) != 1;
    failed |= pwritev(fd, write_parts, 2, 15) != 6;
    failed |= lseek(fd, 0, SEEK_CUR) != 1;
    failed |= preadv(fd, read_parts, 2, 15) != 6;
    failed |= lseek(fd, 0, SEEK_CUR) != 1;
    failed |= memcmp(readback, "abcdef", 7) != 0;
    failed |= close(fd) != 0;
    return failed;
}

int main(void)
{
    if (check_strtonum()) {
        fputs("strtonum returned an unexpected parse, bound, or error\n", stderr);
        return 1;
    }
    if (check_aligned_alloc()) {
        fputs("aligned_alloc violated alignment or invalid-input reporting\n", stderr);
        return 1;
    }
    if (check_positional_io()) {
        fputs("preadv/pwritev violated positional, short transfer, or offset semantics\n", stderr);
        return 1;
    }
    return 0;
}
