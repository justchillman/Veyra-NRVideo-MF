// HQ2x by Lior Halphon, ported to Slang by hunterk.
// https://raw.githubusercontent.com/libretro/slang-shaders/4227936b46c9f5a843e28031e449689c7a4df585/edge-smoothing/hqx/shaders/hq2x-halphon.slang
// Based on http://blog.pkh.me/p/19-butchering-hqx-scaling-filters.html
/*
MIT License

Copyright (c) 2015-2016 Lior Halphon

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
*/

// LQ2x (XRGB8888 path) from RetroArch.
// https://raw.githubusercontent.com/libretro/RetroArch/29ba278370f54083aa9d0af11751247f48b9cf96/gfx/video_filters/lq2x.c
/*  RetroArch - A frontend for libretro.
 *  Copyright (C) 2010-2014 - Hans-Kristian Arntzen
 *  Copyright (C) 2011-2017 - Daniel De Matteis
 *
 *  RetroArch is free software: you can redistribute it and/or modify it under the terms
 *  of the GNU General Public License as published by the Free Software Found-
 *  ation, either version 3 of the License, or (at your option) any later version.
 *
 *  RetroArch is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY;
 *  without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR
 *  PURPOSE.  See the GNU General Public License for more details.
 *
 *  You should have received a copy of the GNU General Public License along with RetroArch.
 *  If not, see <http://www.gnu.org/licenses/>.
 */

// Super Eagle, Super 2xSaI, and 2xSaI (32-bit RGB path) from DOSBox-X.
// https://raw.githubusercontent.com/joncampbell123/dosbox-x/05b0cfa68f9a95aacc0d462e96e3911cd597c98d/src/gui/render_templates_sai.h
// Tap definitions and interpolation are from render_templates.h and
// render_scalers.cpp at the same pinned commit.
/*
 *  Copyright (C) 2002-2021  The DOSBox Team
 *
 *  This program is free software; you can redistribute it and/or modify
 *  it under the terms of the GNU General Public License as published by
 *  the Free Software Foundation; either version 2 of the License, or
 *  (at your option) any later version.
 *
 *  This program is distributed in the hope that it will be useful,
 *  but WITHOUT ANY WARRANTY; without even the implied warranty of
 *  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 *  GNU General Public License for more details.
 *
 *  You should have received a copy of the GNU General Public License along
 *  with this program; if not, write to the Free Software Foundation, Inc.,
 *  51 Franklin Street, Fifth Floor, Boston, MA 02110-1301, USA.
 */

// Ported to HLSL compute: clamp and sample on a logical grid, ignore alpha,
// and write four absolute RGB pixels per source cell.

#if !defined(ADVANCED_LAYER) || ADVANCED_LAYER < 0 || ADVANCED_LAYER > 4
#error ADVANCED_LAYER must be in [0, 4]
#endif

Texture2D<float4> inputTex : register(t0);
SamplerState linearClamp : register(s1);
RWTexture2D<float4> outputTex : register(u0);

cbuffer Params : register(b0) {
    float logicalW;
    float logicalH;
    float reserved0;
    float reserved1;
}

float3 ReadTap(int2 p, int2 logicalSize) {
    p = clamp(p, int2(0, 0), logicalSize - 1);
    return inputTex.SampleLevel(linearClamp, (float2(p) + 0.5) / float2(logicalSize), 0).rgb;
}

struct RetroTile {
    float3 topLeft;
    float3 topRight;
    float3 bottomLeft;
    float3 bottomRight;
};

#if ADVANCED_LAYER == 0
struct HqTap {
    float3 rgb;
    float3 hq;
};

HqTap ReadHqTap(int2 p, int2 logicalSize) {
    HqTap tap;
    tap.rgb = ReadTap(p, logicalSize);
    // Halphon's non-normalized HQ color space, not standard YUV.
    tap.hq = float3(dot(tap.rgb, float3(0.250, 0.250, 0.250)),
                   dot(tap.rgb, float3(0.250, 0.000, -0.250)),
                   dot(tap.rgb, float3(-0.125, 0.250, -0.125)));
    return tap;
}

bool HqDifferent(float3 a, float3 b) {
    return any(abs(a - b) > float3(0.188, 0.027, 0.031));
}

float3 Blend2(float3 c1, float w1, float3 c2, float w2) {
    return (c1 * w1 + c2 * w2) / (w1 + w2);
}

float3 Blend3(float3 c1, float w1, float3 c2, float w2, float3 c3, float w3) {
    return (c1 * w1 + c2 * w2 + c3 * w3) / (w1 + w2 + w3);
}

// Evaluate the top-left rule, reflecting the taps for the other corners.
float3 HqCorner(HqTap t0, HqTap t1, HqTap t2, HqTap t3, HqTap t4,
                HqTap t5, HqTap t6, HqTap t7, HqTap t8) {
    uint pattern = 0;
    if (HqDifferent(t0.hq, t4.hq)) pattern |= 1;
    if (HqDifferent(t1.hq, t4.hq)) pattern |= 2;
    if (HqDifferent(t2.hq, t4.hq)) pattern |= 4;
    if (HqDifferent(t3.hq, t4.hq)) pattern |= 8;
    if (HqDifferent(t5.hq, t4.hq)) pattern |= 16;
    if (HqDifferent(t6.hq, t4.hq)) pattern |= 32;
    if (HqDifferent(t7.hq, t4.hq)) pattern |= 64;
    if (HqDifferent(t8.hq, t4.hq)) pattern |= 128;

#define P(m, r) ((pattern & (m)) == (r))
    if ((P(0xbf, 0x37) || P(0xdb, 0x13)) && HqDifferent(t1.hq, t5.hq))
        return Blend2(t4.rgb, 3.0, t3.rgb, 1.0);
    if ((P(0xdb, 0x49) || P(0xef, 0x6d)) && HqDifferent(t7.hq, t3.hq))
        return Blend2(t4.rgb, 3.0, t1.rgb, 1.0);
    if ((P(0x0b, 0x0b) || P(0xfe, 0x4a) || P(0xfe, 0x1a)) && HqDifferent(t3.hq, t1.hq))
        return t4.rgb;
    if ((P(0x6f, 0x2a) || P(0x5b, 0x0a) || P(0xbf, 0x3a) || P(0xdf, 0x5a) ||
         P(0x9f, 0x8a) || P(0xcf, 0x8a) || P(0xef, 0x4e) || P(0x3f, 0x0e) ||
         P(0xfb, 0x5a) || P(0xbb, 0x8a) || P(0x7f, 0x5a) || P(0xaf, 0x8a) ||
         P(0xeb, 0x8a)) && HqDifferent(t3.hq, t1.hq))
        return Blend2(t4.rgb, 3.0, t0.rgb, 1.0);
    if (P(0x0b, 0x08))
        return Blend3(t4.rgb, 2.0, t0.rgb, 1.0, t1.rgb, 1.0);
    if (P(0x0b, 0x02))
        return Blend3(t4.rgb, 2.0, t0.rgb, 1.0, t3.rgb, 1.0);
    if (P(0x2f, 0x2f))
        return Blend3(t4.rgb, 1.04, t3.rgb, 1.0, t1.rgb, 1.0);
    if (P(0xbf, 0x37) || P(0xdb, 0x13))
        return Blend3(t4.rgb, 5.0, t1.rgb, 2.0, t3.rgb, 1.0);
    if (P(0xdb, 0x49) || P(0xef, 0x6d))
        return Blend3(t4.rgb, 5.0, t3.rgb, 2.0, t1.rgb, 1.0);
    if (P(0x1b, 0x03) || P(0x4f, 0x43) || P(0x8b, 0x83) || P(0x6b, 0x43))
        return Blend2(t4.rgb, 3.0, t3.rgb, 1.0);
    if (P(0x4b, 0x09) || P(0x8b, 0x89) || P(0x1f, 0x19) || P(0x3b, 0x19))
        return Blend2(t4.rgb, 3.0, t1.rgb, 1.0);
    if (P(0x7e, 0x2a) || P(0xef, 0xab) || P(0xbf, 0x8f) || P(0x7e, 0x0e))
        return Blend3(t4.rgb, 2.0, t3.rgb, 3.0, t1.rgb, 3.0);
    if (P(0xfb, 0x6a) || P(0x6f, 0x6e) || P(0x3f, 0x3e) || P(0xfb, 0xfa) ||
        P(0xdf, 0xde) || P(0xdf, 0x1e))
        return Blend2(t4.rgb, 3.0, t0.rgb, 1.0);
    if (P(0x0a, 0x00) || P(0x4f, 0x4b) || P(0x9f, 0x1b) || P(0x2f, 0x0b) ||
        P(0xbe, 0x0a) || P(0xee, 0x0a) || P(0x7e, 0x0a) || P(0xeb, 0x4b) ||
        P(0x3b, 0x1b))
        return Blend3(t4.rgb, 2.0, t3.rgb, 1.0, t1.rgb, 1.0);

    return Blend3(t4.rgb, 6.0, t3.rgb, 1.0, t1.rgb, 1.0);
}
#undef P

RetroTile ScaleRetro(int2 p, int2 logicalSize) {
    const HqTap c0 = ReadHqTap(p + int2(-1, -1), logicalSize);
    const HqTap c1 = ReadHqTap(p + int2( 0, -1), logicalSize);
    const HqTap c2 = ReadHqTap(p + int2( 1, -1), logicalSize);
    const HqTap c3 = ReadHqTap(p + int2(-1,  0), logicalSize);
    const HqTap c4 = ReadHqTap(p, logicalSize);
    const HqTap c5 = ReadHqTap(p + int2( 1,  0), logicalSize);
    const HqTap c6 = ReadHqTap(p + int2(-1,  1), logicalSize);
    const HqTap c7 = ReadHqTap(p + int2( 0,  1), logicalSize);
    const HqTap c8 = ReadHqTap(p + int2( 1,  1), logicalSize);

    RetroTile tile;
    tile.topLeft     = HqCorner(c0, c1, c2, c3, c4, c5, c6, c7, c8);
    tile.topRight    = HqCorner(c2, c1, c0, c5, c4, c3, c8, c7, c6);
    tile.bottomLeft  = HqCorner(c6, c7, c8, c3, c4, c5, c0, c1, c2);
    tile.bottomRight = HqCorner(c8, c7, c6, c5, c4, c3, c2, c1, c0);
    return tile;
}

#else
struct Rgb8Tile {
    uint3 topLeft;
    uint3 topRight;
    uint3 bottomLeft;
    uint3 bottomRight;
};

uint3 ReadRgb8(int2 p, int2 logicalSize) {
    // These CPU rules take 8-bit RGB. Integer mixing floors each channel
    // independently, with no cross-channel carries from packed arithmetic.
    return uint3(round(saturate(ReadTap(p, logicalSize)) * 255.0));
}

bool Same(uint3 a, uint3 b) {
    return all(a == b);
}

uint3 Mix2(uint3 a, uint3 b, uint wa, uint wb) {
    return (a * wa + b * wb) / (wa + wb);
}

#if ADVANCED_LAYER == 1
Rgb8Tile ScaleRgb8(int2 p, int2 logicalSize) {
    const uint3 a = ReadRgb8(p + int2( 0, -1), logicalSize);
    const uint3 b = ReadRgb8(p + int2(-1,  0), logicalSize);
    const uint3 c = ReadRgb8(p, logicalSize);
    const uint3 d = ReadRgb8(p + int2( 1,  0), logicalSize);
    const uint3 e = ReadRgb8(p + int2( 0,  1), logicalSize);

    Rgb8Tile tile;
    if (!Same(a, e) && !Same(b, d)) {
        tile.topLeft     = Same(a, b) ? Mix2(c, a, 1, 1) : c;
        tile.topRight    = Same(a, d) ? Mix2(c, a, 1, 1) : c;
        tile.bottomLeft  = Same(e, b) ? Mix2(c, e, 1, 1) : c;
        tile.bottomRight = Same(e, d) ? Mix2(c, e, 1, 1) : c;
    } else {
        tile.topLeft = tile.topRight = tile.bottomLeft = tile.bottomRight = c;
    }
    return tile;
}

#else
uint3 Mix3(uint3 a, uint3 b, uint3 c, uint wa, uint wb, uint wc) {
    return (a * wa + b * wb + c * wc) / (wa + wb + wc);
}

uint3 Mix4(uint3 a, uint3 b, uint3 c, uint3 d, uint wa, uint wb, uint wc, uint wd) {
    return (a * wa + b * wb + c * wc + d * wd) / (wa + wb + wc + wd);
}

int GetResult(uint3 a, uint3 b, uint3 c, uint3 d) {
    const bool ac = Same(a, c);
    const bool ad = Same(a, d);
    const int x = int(ac) + int(ad);
    const int y = int(Same(b, c) && !ac) + int(Same(b, d) && !ad);
    // DOSBox-X rmap[y][x]: both comparison taps must vote alike to score.
    return (y == 2 ? 1 : 0) - (x == 2 ? 1 : 0);
}

Rgb8Tile ScaleRgb8(int2 p, int2 logicalSize) {
    // DOSBox-X tap names, with C4 corresponding to this thread:
    // C0 C1 C2 D3
    // C3 C4 C5 D4
    // C6 C7 C8 D5
    // D0 D1 D2 D6
    const uint3 C0 = ReadRgb8(p + int2(-1, -1), logicalSize);
    const uint3 C1 = ReadRgb8(p + int2( 0, -1), logicalSize);
    const uint3 C2 = ReadRgb8(p + int2( 1, -1), logicalSize);
    const uint3 D3 = ReadRgb8(p + int2( 2, -1), logicalSize);
    const uint3 C3 = ReadRgb8(p + int2(-1,  0), logicalSize);
    const uint3 C4 = ReadRgb8(p, logicalSize);
    const uint3 C5 = ReadRgb8(p + int2( 1,  0), logicalSize);
    const uint3 D4 = ReadRgb8(p + int2( 2,  0), logicalSize);
    const uint3 C6 = ReadRgb8(p + int2(-1,  1), logicalSize);
    const uint3 C7 = ReadRgb8(p + int2( 0,  1), logicalSize);
    const uint3 C8 = ReadRgb8(p + int2( 1,  1), logicalSize);
    const uint3 D5 = ReadRgb8(p + int2( 2,  1), logicalSize);
    const uint3 D0 = ReadRgb8(p + int2(-1,  2), logicalSize);
    const uint3 D1 = ReadRgb8(p + int2( 0,  2), logicalSize);
    const uint3 D2 = ReadRgb8(p + int2( 1,  2), logicalSize);
    const uint3 D6 = ReadRgb8(p + int2( 2,  2), logicalSize);

    Rgb8Tile tile;
#if ADVANCED_LAYER == 2
    // Super Eagle
    if (!Same(C4, C8)) {
        if (Same(C7, C5)) {
            tile.topRight = tile.bottomLeft = C7;
            if (Same(C6, C7) || Same(C5, C2)) {
                tile.topLeft = Mix2(C7, C4, 3U, 1U);
            } else {
                tile.topLeft = Mix2(C4, C5, 1U, 1U);
            }

            if (Same(C5, D4) || Same(C7, D1)) {
                tile.bottomRight = Mix2(C7, C8, 3U, 1U);
            } else {
                tile.bottomRight = Mix2(C7, C8, 1U, 1U);
            }
        } else {
            tile.bottomRight = Mix3(C8, C7, C5, 6U, 1U, 1U);
            tile.topLeft = Mix3(C4, C7, C5, 6U, 1U, 1U);

            tile.bottomLeft = Mix3(C7, C4, C8, 6U, 1U, 1U);
            tile.topRight = Mix3(C5, C4, C8, 6U, 1U, 1U);
        }
    } else {
        if (!Same(C7, C5)) {
            tile.bottomRight = tile.topLeft = C4;

            if (Same(C1, C4) || Same(C8, D5)) {
                tile.topRight = Mix2(C4, C5, 3U, 1U);
            } else {
                tile.topRight = Mix2(C4, C5, 1U, 1U);
            }

            if (Same(C8, D2) || Same(C3, C4)) {
                tile.bottomLeft = Mix2(C4, C7, 3U, 1U);
            } else {
                tile.bottomLeft = Mix2(C7, C8, 1U, 1U);
            }
        } else {
            int r = 0;
            r += GetResult(C5, C4, C6, D1);
            r += GetResult(C5, C4, C3, C1);
            r += GetResult(C5, C4, D2, D5);
            r += GetResult(C5, C4, C2, D4);

            if (r > 0) {
                tile.topRight = tile.bottomLeft = C7;
                tile.topLeft = tile.bottomRight = Mix2(C4, C5, 1U, 1U);
            } else if (r < 0) {
                tile.bottomRight = tile.topLeft = C4;
                tile.topRight = tile.bottomLeft = Mix2(C4, C5, 1U, 1U);
            } else {
                tile.bottomRight = tile.topLeft = C4;
                tile.topRight = tile.bottomLeft = C7;
            }
        }
    }
#elif ADVANCED_LAYER == 3
    // Super 2xSaI
    if (Same(C7, C5) && !Same(C4, C8)) {
        tile.bottomRight = tile.topRight = C7;
    } else if (Same(C4, C8) && !Same(C7, C5)) {
        tile.bottomRight = tile.topRight = C4;
    } else if (Same(C4, C8) && Same(C7, C5)) {
        int r = 0;
        r += GetResult(C5, C4, C6, D1);
        r += GetResult(C5, C4, C3, C1);
        r += GetResult(C5, C4, D2, D5);
        r += GetResult(C5, C4, C2, D4);

        if (r > 0)
            tile.bottomRight = tile.topRight = C5;
        else if (r < 0)
            tile.bottomRight = tile.topRight = C4;
        else {
            tile.bottomRight = tile.topRight = Mix2(C4, C5, 1U, 1U);
        }
    } else {
        if (Same(C5, C8) && Same(C8, D1) && !Same(C7, D2) && !Same(C8, D0))
            tile.bottomRight = Mix2(C8, C7, 3U, 1U);
        else if (Same(C4, C7) && Same(C7, D2) && !Same(D1, C8) && !Same(C7, D6))
            tile.bottomRight = Mix2(C7, C8, 3U, 1U);
        else
            tile.bottomRight = Mix2(C7, C8, 1U, 1U);

        if (Same(C5, C8) && Same(C5, C1) && !Same(C4, C2) && !Same(C5, C0))
            tile.topRight = Mix2(C5, C4, 3U, 1U);
        else if (Same(C4, C7) && Same(C4, C2) && !Same(C1, C5) && !Same(C4, D3))
            tile.topRight = Mix2(C4, C5, 3U, 1U);
        else
            tile.topRight = Mix2(C4, C5, 1U, 1U);
    }

    if (Same(C4, C8) && !Same(C7, C5) && Same(C3, C4) && !Same(C4, D2))
        tile.bottomLeft = Mix2(C7, C4, 1U, 1U);
    else if (Same(C4, C6) && Same(C5, C4) && !Same(C3, C7) && !Same(C4, D0))
        tile.bottomLeft = Mix2(C7, C4, 1U, 1U);
    else
        tile.bottomLeft = C7;

    if (Same(C7, C5) && !Same(C4, C8) && Same(C6, C7) && !Same(C7, C2))
        tile.topLeft = Mix2(C7, C4, 1U, 1U);
    else if (Same(C3, C7) && Same(C8, C7) && !Same(C6, C4) && !Same(C7, C0))
        tile.topLeft = Mix2(C7, C4, 1U, 1U);
    else
        tile.topLeft = C4;
#else // ADVANCED_LAYER == 4
    // 2xSaI
    if (Same(C4, C8) && !Same(C5, C7)) {
        if ((Same(C4, C1) && Same(C5, D5)) ||
            (Same(C4, C7) && Same(C4, C2) && !Same(C5, C1) && Same(C5, D3))) {
            tile.topRight = C4;
        } else {
            tile.topRight = Mix2(C4, C5, 1U, 1U);
        }

        if ((Same(C4, C3) && Same(C7, D2)) ||
            (Same(C4, C5) && Same(C4, C6) && !Same(C3, C7) && Same(C7, D0))) {
            tile.bottomLeft = C4;
        } else {
            tile.bottomLeft = Mix2(C4, C7, 1U, 1U);
        }
        tile.bottomRight = C4;
    } else if (Same(C5, C7) && !Same(C4, C8)) {
        if ((Same(C5, C2) && Same(C4, C6)) ||
            (Same(C5, C1) && Same(C5, C8) && !Same(C4, C2) && Same(C4, C0))) {
            tile.topRight = C5;
        } else {
            tile.topRight = Mix2(C4, C5, 1U, 1U);
        }

        if ((Same(C7, C6) && Same(C4, C2)) ||
            (Same(C7, C3) && Same(C7, C8) && !Same(C4, C6) && Same(C4, C0))) {
            tile.bottomLeft = C7;
        } else {
            tile.bottomLeft = Mix2(C4, C7, 1U, 1U);
        }
        tile.bottomRight = C5;
    } else if (Same(C4, C8) && Same(C5, C7)) {
        if (Same(C4, C5)) {
            tile.topRight = C4;
            tile.bottomLeft = C4;
            tile.bottomRight = C4;
        } else {
            int r = 0;
            r += GetResult(C4, C5, C3, C1);
            r -= GetResult(C5, C4, D4, C2);
            r -= GetResult(C5, C4, C6, D1);
            r += GetResult(C4, C5, D5, D2);

            if (r > 0)
                tile.bottomRight = C4;
            else if (r < 0)
                tile.bottomRight = C5;
            else {
                tile.bottomRight = Mix4(C4, C5, C7, C8, 1U, 1U, 1U, 1U);
            }

            tile.bottomLeft = Mix2(C4, C7, 1U, 1U);
            tile.topRight = Mix2(C4, C5, 1U, 1U);
        }
    } else {
        tile.bottomRight = Mix4(C4, C5, C7, C8, 1U, 1U, 1U, 1U);

        if (Same(C4, C7) && Same(C4, C2)
            && !Same(C5, C1) && Same(C5, D3)) {
            tile.topRight = C4;
        } else if (Same(C5, C1) && Same(C5, C8)
            && !Same(C4, C2) && Same(C4, C0)) {
            tile.topRight = C5;
        } else {
            tile.topRight = Mix2(C4, C5, 1U, 1U);
        }

        if (Same(C4, C5) && Same(C4, C6)
            && !Same(C3, C7) && Same(C7, D0)) {
            tile.bottomLeft = C4;
        } else if (Same(C7, C3) && Same(C7, C8)
            && !Same(C4, C6) && Same(C4, C0)) {
            tile.bottomLeft = C7;
        } else {
            tile.bottomLeft = Mix2(C4, C7, 1U, 1U);
        }
    }
    tile.topLeft = C4;
#endif
    return tile;
}
#endif

RetroTile ScaleRetro(int2 p, int2 logicalSize) {
    const Rgb8Tile rgb8 = ScaleRgb8(p, logicalSize);
    const float norm = 1.0 / 255.0;
    RetroTile tile;
    tile.topLeft     = float3(rgb8.topLeft) * norm;
    tile.topRight    = float3(rgb8.topRight) * norm;
    tile.bottomLeft  = float3(rgb8.bottomLeft) * norm;
    tile.bottomRight = float3(rgb8.bottomRight) * norm;
    return tile;
}
#endif

[numthreads(8, 8, 1)]
void main(uint3 dispatchId : SV_DispatchThreadID) {
    const int2 p = int2(dispatchId.xy);
    const int2 logicalSize = int2(logicalW, logicalH);
    if (any(p >= logicalSize))
        return;

    const RetroTile tile = ScaleRetro(p, logicalSize);
    const int2 dst = p * 2;
    outputTex[dst]              = float4(tile.topLeft, 1.0);
    outputTex[dst + int2(1, 0)] = float4(tile.topRight, 1.0);
    outputTex[dst + int2(0, 1)] = float4(tile.bottomLeft, 1.0);
    outputTex[dst + int2(1, 1)] = float4(tile.bottomRight, 1.0);
}
