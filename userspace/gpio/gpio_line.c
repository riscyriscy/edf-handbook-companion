#include <fcntl.h>
#include <linux/gpio.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>

/* Drives one GPIO line through the character device (uapi version 2) and reads it back.
   Usage: gpio_line /dev/gpiochipN <line> <0|1>. */

int main(int argc, char **argv)
{
    if (argc != 4) {
        fprintf(stderr, "usage: %s <chip> <line> <0|1>\n", argv[0]);
        return 2;
    }
    unsigned line = (unsigned)atoi(argv[2]);
    unsigned value = (unsigned)atoi(argv[3]) & 1u;

    int chip = open(argv[1], O_RDWR | O_CLOEXEC);
    if (chip < 0) {
        perror(argv[1]);
        return 1;
    }
    struct gpiochip_info info;
    memset(&info, 0, sizeof info);
    if (ioctl(chip, GPIO_GET_CHIPINFO_IOCTL, &info) < 0) {
        perror("chipinfo");
        return 1;
    }
    printf("chip %s, label %s, %u lines\n", info.name, info.label, info.lines);

    struct gpio_v2_line_request req;
    memset(&req, 0, sizeof req);
    req.offsets[0] = line;
    req.num_lines = 1;
    strcpy(req.consumer, "gpio_line");
    req.config.flags = GPIO_V2_LINE_FLAG_OUTPUT;
    req.config.num_attrs = 1;
    req.config.attrs[0].mask = 1;
    req.config.attrs[0].attr.id = GPIO_V2_LINE_ATTR_ID_OUTPUT_VALUES;
    req.config.attrs[0].attr.values = value;
    if (ioctl(chip, GPIO_V2_GET_LINE_IOCTL, &req) < 0) {
        perror("line request");
        return 1;
    }

    struct gpio_v2_line_values lv = { .mask = 1, .bits = 0 };
    if (ioctl(req.fd, GPIO_V2_LINE_GET_VALUES_IOCTL, &lv) < 0) {
        perror("get values");
        return 1;
    }
    printf("line %u driven to %u, reads back %llu\n", line, value,
           (unsigned long long)(lv.bits & 1u));

    struct gpio_v2_line_info li;
    memset(&li, 0, sizeof li);
    li.offset = line;
    if (ioctl(chip, GPIO_V2_GET_LINEINFO_IOCTL, &li) < 0) {
        perror("lineinfo");
        return 1;
    }
    printf("line %u: consumer %s, %s\n", line, li.consumer,
           (li.flags & GPIO_V2_LINE_FLAG_OUTPUT) ? "output" : "input");
    close(req.fd);
    close(chip);
    return 0;
}
