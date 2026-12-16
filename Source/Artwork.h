#pragma once
#include <stdint.h>
// The buffer contains width * width straight-alpha sRGB pixels, top row first.
void drawFolder(uint8_t *buffer, int width, uint32_t rgb);
void drawAppIcon(uint8_t *buffer, int width);
int parseColor(const char *text, uint32_t *value);
