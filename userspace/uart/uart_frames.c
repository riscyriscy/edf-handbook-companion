#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <termios.h>
#include <unistd.h>

/* Reads frames "name,sequence,value" that end with a newline from a serial port.
   The port is raw, 8 data bits, no parity, 1 stop bit, and a read gives up after
   1 second without data. Usage: uart_frames <device> <baud>. */

static speed_t speed_for(long baud)
{
    switch (baud) {
    case 9600:   return B9600;
    case 57600:  return B57600;
    case 115200: return B115200;
    default:     return B0;
    }
}

static int open_port(const char *path, speed_t speed)
{
    int fd = open(path, O_RDWR | O_NOCTTY);
    if (fd < 0) {
        return -1;
    }
    struct termios tio;
    if (tcgetattr(fd, &tio) < 0) {
        close(fd);
        return -1;
    }
    cfmakeraw(&tio);
    tio.c_cflag |= CLOCAL | CREAD;
    tio.c_cflag &= ~(tcflag_t)(PARENB | CSTOPB | CSIZE);
    tio.c_cflag |= CS8;
    tio.c_cc[VMIN] = 0;
    tio.c_cc[VTIME] = 10; /* tenths of a second */
    cfsetspeed(&tio, speed);
    if (tcsetattr(fd, TCSANOW, &tio) < 0) {
        close(fd);
        return -1;
    }
    return fd;
}

int main(int argc, char **argv)
{
    if (argc != 3 || speed_for(atol(argv[2])) == B0) {
        fprintf(stderr, "usage: %s <device> <9600|57600|115200>\n", argv[0]);
        return 2;
    }
    int fd = open_port(argv[1], speed_for(atol(argv[2])));
    if (fd < 0) {
        perror(argv[1]);
        return 1;
    }
    char buffer[64];
    size_t used = 0;
    for (;;) {
        ssize_t n = read(fd, buffer + used, sizeof buffer - used - 1);
        if (n < 0) {
            perror("read");
            return 1;
        }
        if (n == 0) {
            printf("no data for 1 s, %zu byte(s) of a partial frame kept\n", used);
            return 0;
        }
        used += (size_t)n;
        char *end;
        while ((end = memchr(buffer, '\n', used)) != NULL) {
            *end = '\0';
            char name[16];
            unsigned seq;
            int value;
            if (sscanf(buffer, "%15[^,],%u,%d", name, &seq, &value) == 3) {
                printf("frame from %s, number %u, value %d\n", name, seq, value);
            } else {
                printf("bad frame \"%s\"\n", buffer);
            }
            used -= (size_t)(end + 1 - buffer);
            memmove(buffer, end + 1, used);
        }
    }
}
