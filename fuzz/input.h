// What the fuzz programs in C share: reading one line of input.

#ifndef INPUT_H
#define INPUT_H

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static void *allocate(size_t size) {
    void *memory = malloc(size > 0 ? size : 1);
    if (memory == NULL) {
        fprintf(stderr, "out of memory\n");
        exit(1);
    }
    return memory;
}

static int base64Value(char c) {
    if (c >= 'A' && c <= 'Z') return c - 'A';
    if (c >= 'a' && c <= 'z') return c - 'a' + 26;
    if (c >= '0' && c <= '9') return c - '0' + 52;
    if (c == '+') return 62;
    if (c == '/') return 63;
    return -1;
}

// The bytes of a base64 line, with `-` for none. The caller frees them.
static uint8_t *readBytes(const char *line, int32_t *count) {
    size_t size = strcmp(line, "-") == 0 ? 0 : strlen(line);
    uint8_t *bytes = allocate(size);
    uint32_t bits = 0;
    int bitCount = 0;
    *count = 0;
    for (size_t i = 0; i < size && line[i] != '='; i++) {
        int value = base64Value(line[i]);
        if (value < 0) {
            fprintf(stderr, "not base64: %s\n", line);
            exit(1);
        }
        bits = (bits << 6 | (uint32_t)value) & 0xFFFFFF;
        bitCount += 6;
        if (bitCount >= 8) {
            bitCount -= 8;
            bytes[(*count)++] = (uint8_t)(bits >> bitCount);
        }
    }
    return bytes;
}

#endif
