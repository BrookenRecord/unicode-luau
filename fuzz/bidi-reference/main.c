// Reads base64 lines on standard input and prints, for each, the line and how Unicode's reference implementation of
// UAX #9 resolves the text as one paragraph, with the paragraph direction auto, left to right and right to left. Each
// result is `level;levels` in the form of BidiCharacterTest.txt, after a tab, with `;order` for the first.
//
// The reference is the unmodified source in `unicode-data/bidi-reference/`. This program only calls it. Never add a
// rule, a correction or an exception here to make a comparison pass.
//
// The first argument is the directory with UnicodeData.txt and BidiBrackets.txt, ending in a slash.

#include "../input.h"
#include "bidiref.h"
#include <unistd.h>

// A level takes at most four characters with its space, and an index as many.
#define OUTPUT_SIZE (BR_MAXINPUTLEN * 4 + 1)

static int readCodepoints(const char *line, U_Int_32 *text) {
    int32_t count;
    uint8_t *bytes = readBytes(line, &count);
    int length = 0;
    for (int32_t i = 0; i < count;) {
        uint8_t first = bytes[i++];
        int trailing = first < 0x80 ? 0 : first < 0xE0 ? 1 : first < 0xF0 ? 2 : 3;
        U_Int_32 codepoint = trailing == 0 ? first : first & (0x3F >> trailing);
        for (; trailing > 0 && i < count; trailing--) {
            codepoint = codepoint << 6 | (bytes[i++] & 0x3F);
        }
        // The reference copies its input to a buffer of this size without a check.
        if (length == BR_MAXINPUTLEN) {
            fprintf(stderr, "longer than %d code points: %s\n", BR_MAXINPUTLEN, line);
            exit(1);
        }
        text[length++] = codepoint;
    }
    free(bytes);
    return length;
}

int main(int argc, char **argv) {
    if (argc != 2) {
        fprintf(stderr, "usage: bidi-reference <directory of the Unicode files>\n");
        return 2;
    }
    // The reference announces its version on standard output, which is for the results.
    int results = dup(STDOUT_FILENO);
    dup2(STDERR_FILENO, STDOUT_FILENO);
    int initialized = br_InitWithPath(UBACUR, argv[1]);
    fflush(stdout);
    dup2(results, STDOUT_FILENO);
    if (initialized != 1) {
        fprintf(stderr, "the reference could not read the Unicode files in %s\n", argv[1]);
        return 1;
    }
    TraceOff(0xFFFFFFFF);

    static U_Int_32 text[BR_MAXINPUTLEN];
    static char levels[OUTPUT_SIZE], order[OUTPUT_SIZE];
    const int DIRECTIONS[] = {2, 0, 1};
    char *line = NULL;
    size_t capacity = 0;
    while (getline(&line, &capacity, stdin) > 0) {
        line[strcspn(line, "\r\n")] = '\0';
        int length = readCodepoints(line, text);
        fputs(line, stdout);
        for (int i = 0; i < 3; i++) {
            int level;
            int result = br_QueryOneTestCase(text, length, DIRECTIONS[i], &level, levels, OUTPUT_SIZE, order, OUTPUT_SIZE);
            if (result != 1) {
                fprintf(stderr, "the reference failed with %d: %s\n", result, line);
                return 1;
            }
            printf("\t%d;%s", level, levels);
            if (i == 0) printf(";%s", order);
        }
        putchar('\n');
    }
    free(line);
    return 0;
}
