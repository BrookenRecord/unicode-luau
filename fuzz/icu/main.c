// Reads base64 lines on standard input (`-` for the empty text) and prints, for each, the line and what ICU makes of the
// text, in the format that `.lute/lib/fuzz-*.luau` describes. The first argument names the target.
//
// ICU is the reference, so this program only calls it and prints the answer. Never add a rule, a correction or an
// exception here to make a comparison pass. When ICU and a package disagree, the text of the standard decides.
//
// `--version` prints the Unicode version of the ICU library.

#include "../input.h"
#include <stdbool.h>
#include <unicode/ubrk.h>
#include <unicode/ucasemap.h>
#include <unicode/unorm2.h>
#include <unicode/ustring.h>
#include <unicode/utf16.h>
#include <unicode/utf8.h>

static void check(UErrorCode status, const char *what) {
    if (U_FAILURE(status)) {
        fprintf(stderr, "ICU: %s: %s\n", what, u_errorName(status));
        exit(1);
    }
}

// The text of the current line: UTF-16 for ICU, and for each unit the 1-based byte offset in UTF-8 of the character
// that it belongs to. `offsets[length]` is the offset after the text.
typedef struct {
    UChar *units;
    int32_t *offsets;
    int32_t length;
} Text;

static Text readText(const char *line) {
    int32_t byteCount;
    uint8_t *bytes = readBytes(line, &byteCount);
    Text text = {allocate((size_t)(byteCount + 1) * sizeof(UChar)), allocate((size_t)(byteCount + 1) * sizeof(int32_t)), 0};
    for (int32_t i = 0; i < byteCount;) {
        int32_t start = i;
        UChar32 c;
        U8_NEXT(bytes, i, byteCount, c);
        if (c < 0) {
            fprintf(stderr, "not UTF-8: %s\n", line);
            exit(1);
        }
        int32_t first = text.length;
        U16_APPEND_UNSAFE(text.units, text.length, c);
        for (int32_t unit = first; unit < text.length; unit++) {
            text.offsets[unit] = start + 1;
        }
    }
    text.offsets[text.length] = byteCount + 1;
    free(bytes);
    return text;
}

static void printText(const UChar *units, int32_t length) {
    static const char DIGITS[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    if (length == 0) {
        putchar('-');
        return;
    }
    uint8_t *bytes = allocate((size_t)length * 3);
    int32_t count = 0;
    for (int32_t i = 0; i < length;) {
        UChar32 c;
        U16_NEXT(units, i, length, c);
        U8_APPEND_UNSAFE(bytes, count, c);
    }
    for (int32_t i = 0; i < count; i += 3) {
        uint32_t group = (uint32_t)bytes[i] << 16;
        if (i + 1 < count) group |= (uint32_t)bytes[i + 1] << 8;
        if (i + 2 < count) group |= bytes[i + 2];
        putchar(DIGITS[group >> 18 & 63]);
        putchar(DIGITS[group >> 12 & 63]);
        putchar(i + 1 < count ? DIGITS[group >> 6 & 63] : '=');
        putchar(i + 2 < count ? DIGITS[group & 63] : '=');
    }
    free(bytes);
}

static UBreakIterator *openBreaks(UBreakIteratorType type) {
    UErrorCode status = U_ZERO_ERROR;
    UBreakIterator *iterator = ubrk_open(type, "root", NULL, 0, &status);
    check(status, "ubrk_open");
    return iterator;
}

static void setText(UBreakIterator *iterator, Text text) {
    UErrorCode status = U_ZERO_ERROR;
    ubrk_setText(iterator, text.units, text.length, &status);
    check(status, "ubrk_setText");
}

// The offset where each segment starts, separated by commas.
static void printSegments(UBreakIterator *iterator, Text text) {
    setText(iterator, text);
    int32_t start = ubrk_first(iterator);
    for (int32_t end = ubrk_next(iterator); end != UBRK_DONE; start = end, end = ubrk_next(iterator)) {
        printf("%s%d", start > 0 ? "," : "", text.offsets[start]);
    }
}

// The offset of each line break opportunity, separated by commas, with `!` after those that are mandatory. The end of
// the text always is (LB3).
static void printLineBreaks(UBreakIterator *iterator, Text text) {
    setText(iterator, text);
    ubrk_first(iterator);
    const char *separator = "";
    for (int32_t end = ubrk_next(iterator); end != UBRK_DONE; end = ubrk_next(iterator)) {
        bool mandatory = end == text.length || ubrk_getRuleStatus(iterator) >= UBRK_LINE_HARD;
        printf("%s%d%s", separator, text.offsets[end], mandatory ? "!" : "");
        separator = ",";
    }
}

// No mapping or decomposition makes a text more than 18 times longer: U+FDFA has the longest, in NFKD.
#define CAPACITY(length) ((length) * 18 + 1)

static void printNormalized(Text text) {
    typedef const UNormalizer2 *(*GetInstance)(UErrorCode *);
    const GetInstance FORMS[] = {unorm2_getNFCInstance, unorm2_getNFDInstance, unorm2_getNFKCInstance, unorm2_getNFKDInstance};
    UChar *result = allocate((size_t)CAPACITY(text.length) * sizeof(UChar));
    for (int form = 0; form < 4; form++) {
        UErrorCode status = U_ZERO_ERROR;
        const UNormalizer2 *normalizer = FORMS[form](&status);
        int32_t length = unorm2_normalize(normalizer, text.units, text.length, result, CAPACITY(text.length), &status);
        check(status, "unorm2_normalize");
        putchar('\t');
        printText(result, length);
    }
    free(result);
}

// Title case for the root locale. U_TITLECASE_ADJUST_TO_CASED is R3 of The Unicode Standard: the first Cased character
// of each word takes its titlecase mapping.
static void printTitleCase(UCaseMap *caseMap, Text text) {
    UErrorCode status = U_ZERO_ERROR;
    UChar *result = allocate((size_t)CAPACITY(text.length) * sizeof(UChar));
    int32_t length = ucasemap_toTitle(caseMap, result, CAPACITY(text.length), text.units, text.length, &status);
    check(status, "ucasemap_toTitle");
    putchar('\t');
    printText(result, length);
    free(result);
}

// Lowercase, uppercase and full case folding, each for the root locale.
static void printCases(Text text) {
    int32_t capacity = CAPACITY(text.length);
    UChar *result = allocate((size_t)capacity * sizeof(UChar));
    for (int operation = 0; operation < 3; operation++) {
        UErrorCode status = U_ZERO_ERROR;
        int32_t length = 0;
        switch (operation) {
            case 0: length = u_strToLower(result, capacity, text.units, text.length, "", &status); break;
            case 1: length = u_strToUpper(result, capacity, text.units, text.length, "", &status); break;
            default: length = u_strFoldCase(result, capacity, text.units, text.length, U_FOLD_CASE_DEFAULT, &status);
        }
        check(status, "case mapping");
        putchar('\t');
        printText(result, length);
    }
    free(result);
}

int main(int argc, char **argv) {
    const char *target = argc == 2 ? argv[1] : "";
    if (strcmp(target, "--version") == 0) {
        UVersionInfo version;
        u_getUnicodeVersion(version);
        printf("%d.%d.%d\n", version[0], version[1], version[2]);
        return 0;
    }

    enum { GRAPHEME, WORD, SENTENCE, LINE, NORMALIZATION, CASEMAP, TITLECASE, TARGETS };
    const char *NAMES[TARGETS] = {"grapheme", "word", "sentence", "line", "normalization", "casemap", "titlecase"};
    int kind = 0;
    while (kind < TARGETS && strcmp(target, NAMES[kind]) != 0) kind++;
    if (kind == TARGETS) {
        fprintf(stderr, "usage: icu-fuzz <grapheme|word|sentence|line|normalization|casemap|titlecase|--version>\n");
        return 2;
    }

    const UBreakIteratorType TYPES[] = {UBRK_CHARACTER, UBRK_WORD, UBRK_SENTENCE, UBRK_LINE};
    UBreakIterator *breaks = kind <= LINE ? openBreaks(TYPES[kind]) : NULL;
    UErrorCode status = U_ZERO_ERROR;
    UCaseMap *caseMap = ucasemap_open("", U_TITLECASE_ADJUST_TO_CASED, &status);
    check(status, "ucasemap_open");
    ucasemap_setBreakIterator(caseMap, openBreaks(UBRK_WORD), &status);
    check(status, "ucasemap_setBreakIterator");

    char *line = NULL;
    size_t capacity = 0;
    while (getline(&line, &capacity, stdin) > 0) {
        line[strcspn(line, "\r\n")] = '\0';
        Text text = readText(line);
        fputs(line, stdout);
        switch (kind) {
            case NORMALIZATION: printNormalized(text); break;
            case CASEMAP: printCases(text); break;
            case TITLECASE: printTitleCase(caseMap, text); break;
            case LINE: putchar('\t'); printLineBreaks(breaks, text); break;
            default: putchar('\t'); printSegments(breaks, text);
        }
        putchar('\n');
        free(text.units);
        free(text.offsets);
    }
    free(line);
    return 0;
}
