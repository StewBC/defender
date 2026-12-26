#include "platform/storage.h"
#include <string.h>

void scores_default(HighScore table[8])
{
    static const HighScore defaults[] = {
        {21270, "DRJ"}, {18315, "SAM"}, {15920, "LED"}, {14285, "PGD"},
        {12520, "CRB"}, {11035, "MRS"}, {8265, "SSR"}, {6010, "TMH"}
    };
    memcpy(table, defaults, sizeof defaults);
}

void scores_encode(const HighScore table[8], uint8_t bytes[SCORE_BYTES])
{
    for (int i = 0; i < 8; ++i) {
        for (int j = 0; j < 4; ++j) bytes[7*i+j] = table[i].score >> (8*j);
        memcpy(bytes+7*i+4, table[i].initials, 3);
    }
}

bool scores_decode(HighScore table[8], const uint8_t bytes[SCORE_BYTES])
{
    HighScore tmp[8] = {0};
    for (int i = 0; i < 8; ++i) {
        for (int j = 0; j < 4; ++j)
            tmp[i].score |= (uint32_t)bytes[7*i+j] << (8*j);
        if (i && tmp[i].score > tmp[i-1].score) return false;
        for (int j = 0; j < 3; ++j) {
            uint8_t c = bytes[7*i+4+j];
            if (c != ' ' && (c < 'A' || c > 'Z')) return false;
            tmp[i].initials[j] = (char)c;
        }
    }
    memcpy(table, tmp, sizeof tmp);
    return true;
}

bool scores_insert(HighScore table[8], HighScore entry)
{
    if (entry.score <= table[7].score) return false;
    int i = 7;
    while (i && table[i-1].score <= entry.score) {
        table[i] = table[i-1];
        --i;
    }
    table[i] = entry;
    return true;
}
