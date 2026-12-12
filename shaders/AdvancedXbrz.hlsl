// Compute port of Magpie's xBRZ 2x, distributed under GPL-3.0; see LICENSE.
// https://github.com/Blinue/Magpie/blob/664e0f4c8a9aca4e6efb0e37f52be6dc62414f7b/src/Effects/xBRZ/xBRZ_2x.hlsl
// Magpie adapted the libretro Cg shader, whose notices are reproduced below:
// https://github.com/libretro/common-shaders/blob/9c0d839a19651dffc9898da7673574a20fb39415/xbrz/shaders/2xbrz.cg
// This port replaces Magpie's thread remapping and tap addressing with the
// Veyra logical grid. The corner decisions and rotated blends are unchanged.

// 2xBRZ shader - Copyright (C) 2014-2016 DeSmuME team
//
// This file is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 2 of the License, or
// (at your option) any later version.
//
// This file is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with the this software.  If not, see <http://www.gnu.org/licenses/>.


/*
   Hyllian's xBR-vertex code and texel mapping

   Copyright (C) 2011/2016 Hyllian - sergiogdb@gmail.com

   Permission is hereby granted, free of charge, to any person obtaining a copy
   of this software and associated documentation files (the "Software"), to deal
   in the Software without restriction, including without limitation the rights
   to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
   copies of the Software, and to permit persons to whom the Software is
   furnished to do so, subject to the following conditions:

   The above copyright notice and this permission notice shall be included in
   all copies or substantial portions of the Software.

   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
   IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
   FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
   AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
   LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
   OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
   THE SOFTWARE.

*/

#if !defined(ADVANCED_LAYER) || ADVANCED_LAYER != 0
#error ADVANCED_LAYER must be 0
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

float3 ReadRgb(int2 p, int2 logicalSize) {
    // Replicate the edge texel of the resampled logical source, not the
    // physical edge texel of a potentially differently sized input.
    p = clamp(p, int2(0, 0), logicalSize - 1);
    return inputTex.SampleLevel(linearClamp, (float2(p) + 0.5) / float2(logicalSize), 0).rgb;
}

#define BLEND_NONE 0
#define BLEND_NORMAL 1
#define BLEND_DOMINANT 2
#define LUMINANCE_WEIGHT 1.0
#define EQUAL_COLOR_TOLERANCE 30.0/255.0
#define STEEP_DIRECTION_THRESHOLD 2.2
#define DOMINANT_DIRECTION_THRESHOLD 3.6
#define M_PI 3.1415926535897932384626433832795

float reduce(const float3 color) {
    return dot(color, float3(65536.0, 256.0, 1.0));
}

float DistYCbCr(const float3 pixA, const float3 pixB) {
    const float3 w = float3(0.2627, 0.6780, 0.0593);
    const float scaleB = 0.5 / (1.0 - w.b);
    const float scaleR = 0.5 / (1.0 - w.r);
    float3 diff = pixA - pixB;
    float Y = dot(diff, w);
    float Cb = scaleB * (diff.b - Y);
    float Cr = scaleR * (diff.r - Y);

    return sqrt(((LUMINANCE_WEIGHT * Y) * (LUMINANCE_WEIGHT * Y)) + (Cb * Cb) + (Cr * Cr));
}

bool IsPixEqual(const float3 pixA, const float3 pixB) {
    return (DistYCbCr(pixA, pixB) < EQUAL_COLOR_TOLERANCE);
}

bool IsBlendingNeeded(const int4 blend) {
    return any(blend != BLEND_NONE);
}

void ScalePixel(const int4 blend, const float3 k[9], inout float3 dst[4]) {
    float v0 = reduce(k[0]);
    float v4 = reduce(k[4]);
    float v5 = reduce(k[5]);
    float v7 = reduce(k[7]);
    float v8 = reduce(k[8]);

    float dist_01_04 = DistYCbCr(k[1], k[4]);
    float dist_03_08 = DistYCbCr(k[3], k[8]);
    bool haveShallowLine = (STEEP_DIRECTION_THRESHOLD * dist_01_04 <= dist_03_08) && (v0 != v4) && (v5 != v4);
    bool haveSteepLine = (STEEP_DIRECTION_THRESHOLD * dist_03_08 <= dist_01_04) && (v0 != v8) && (v7 != v8);
    bool needBlend = (blend[2] != BLEND_NONE);
    bool doLineBlend = (blend[2] >= BLEND_DOMINANT ||
        !((blend[1] != BLEND_NONE && !IsPixEqual(k[0], k[4])) ||
            (blend[3] != BLEND_NONE && !IsPixEqual(k[0], k[8])) ||
            (IsPixEqual(k[4], k[3]) && IsPixEqual(k[3], k[2]) && IsPixEqual(k[2], k[1]) && IsPixEqual(k[1], k[8]) && !IsPixEqual(k[0], k[2]))));

    float3 blendPix = (DistYCbCr(k[0], k[1]) <= DistYCbCr(k[0], k[3])) ? k[1] : k[3];
    dst[1] = lerp(dst[1], blendPix, (needBlend && doLineBlend && haveSteepLine) ? 0.25 : 0.00);
    dst[2] = lerp(dst[2], blendPix, (needBlend) ? ((doLineBlend) ? ((haveShallowLine) ? ((haveSteepLine) ? 5.0 / 6.0 : 0.75) : ((haveSteepLine) ? 0.75 : 0.50)) : 1.0 - (M_PI / 4.0)) : 0.00);
    dst[3] = lerp(dst[3], blendPix, (needBlend && doLineBlend && haveShallowLine) ? 0.25 : 0.00);
}

//---------------------------------------
// Input Pixel Mapping:  --|21|22|23|--
//                       19|06|07|08|09
//                       18|05|00|01|10
//                       17|04|03|02|11
//                       --|15|14|13|--
//
// Output Pixel Mapping:     00|01
//                           03|02
[numthreads(8, 8, 1)]
void main(uint3 dispatchId : SV_DispatchThreadID) {
    const int2 p = int2(dispatchId.xy);
    const int2 logicalSize = int2(logicalW, logicalH);
    if (any(p >= logicalSize))
        return;

    float3 src[25];
    src[21] = ReadRgb(p + int2(-1, -2), logicalSize);
    src[22] = ReadRgb(p + int2( 0, -2), logicalSize);
    src[23] = ReadRgb(p + int2( 1, -2), logicalSize);
    src[6] = ReadRgb(p + int2(-1, -1), logicalSize);
    src[7] = ReadRgb(p + int2( 0, -1), logicalSize);
    src[8] = ReadRgb(p + int2( 1, -1), logicalSize);
    src[5] = ReadRgb(p + int2(-1,  0), logicalSize);
    src[0] = ReadRgb(p + int2( 0,  0), logicalSize);
    src[1] = ReadRgb(p + int2( 1,  0), logicalSize);
    src[4] = ReadRgb(p + int2(-1,  1), logicalSize);
    src[3] = ReadRgb(p + int2( 0,  1), logicalSize);
    src[2] = ReadRgb(p + int2( 1,  1), logicalSize);
    src[15] = ReadRgb(p + int2(-1,  2), logicalSize);
    src[14] = ReadRgb(p + int2( 0,  2), logicalSize);
    src[13] = ReadRgb(p + int2( 1,  2), logicalSize);
    src[19] = ReadRgb(p + int2(-2, -1), logicalSize);
    src[18] = ReadRgb(p + int2(-2,  0), logicalSize);
    src[17] = ReadRgb(p + int2(-2,  1), logicalSize);
    src[9] = ReadRgb(p + int2( 2, -1), logicalSize);
    src[10] = ReadRgb(p + int2( 2,  0), logicalSize);
    src[11] = ReadRgb(p + int2( 2,  1), logicalSize);

    float v[9];
    v[0] = reduce(src[0]);
    v[1] = reduce(src[1]);
    v[2] = reduce(src[2]);
    v[3] = reduce(src[3]);
    v[4] = reduce(src[4]);
    v[5] = reduce(src[5]);
    v[6] = reduce(src[6]);
    v[7] = reduce(src[7]);
    v[8] = reduce(src[8]);

    int4 blendResult = int4(BLEND_NONE, BLEND_NONE, BLEND_NONE, BLEND_NONE);

    // Preprocess corners
    // Pixel Tap Mapping: --|--|--|--|--
    //                    --|--|07|08|--
    //                    --|05|00|01|10
    //                    --|04|03|02|11
    //                    --|--|14|13|--

    // Corner (1, 1)
    if (!((v[0] == v[1] && v[3] == v[2]) || (v[0] == v[3] && v[1] == v[2]))) {
        float dist_03_01 = DistYCbCr(src[4], src[0]) + DistYCbCr(src[0], src[8]) + DistYCbCr(src[14], src[2]) + DistYCbCr(src[2], src[10]) + (4.0 * DistYCbCr(src[3], src[1]));
        float dist_00_02 = DistYCbCr(src[5], src[3]) + DistYCbCr(src[3], src[13]) + DistYCbCr(src[7], src[1]) + DistYCbCr(src[1], src[11]) + (4.0 * DistYCbCr(src[0], src[2]));
        bool dominantGradient = (DOMINANT_DIRECTION_THRESHOLD * dist_03_01) < dist_00_02;
        blendResult[2] = ((dist_03_01 < dist_00_02) && (v[0] != v[1]) && (v[0] != v[3])) ? ((dominantGradient) ? BLEND_DOMINANT : BLEND_NORMAL) : BLEND_NONE;
    }


    // Pixel Tap Mapping: --|--|--|--|--
    //                    --|06|07|--|--
    //                    18|05|00|01|--
    //                    17|04|03|02|--
    //                    --|15|14|--|--
    // Corner (0, 1)
    if (!((v[5] == v[0] && v[4] == v[3]) || (v[5] == v[4] && v[0] == v[3]))) {
        float dist_04_00 = DistYCbCr(src[17], src[5]) + DistYCbCr(src[5], src[7]) + DistYCbCr(src[15], src[3]) + DistYCbCr(src[3], src[1]) + (4.0 * DistYCbCr(src[4], src[0]));
        float dist_05_03 = DistYCbCr(src[18], src[4]) + DistYCbCr(src[4], src[14]) + DistYCbCr(src[6], src[0]) + DistYCbCr(src[0], src[2]) + (4.0 * DistYCbCr(src[5], src[3]));
        bool dominantGradient = (DOMINANT_DIRECTION_THRESHOLD * dist_05_03) < dist_04_00;
        blendResult[3] = ((dist_04_00 > dist_05_03) && (v[0] != v[5]) && (v[0] != v[3])) ? ((dominantGradient) ? BLEND_DOMINANT : BLEND_NORMAL) : BLEND_NONE;
    }

    // Pixel Tap Mapping: --|--|22|23|--
    //                    --|06|07|08|09
    //                    --|05|00|01|10
    //                    --|--|03|02|--
    //                    --|--|--|--|--
    // Corner (1, 0)
    if (!((v[7] == v[8] && v[0] == v[1]) || (v[7] == v[0] && v[8] == v[1]))) {
        float dist_00_08 = DistYCbCr(src[5], src[7]) + DistYCbCr(src[7], src[23]) + DistYCbCr(src[3], src[1]) + DistYCbCr(src[1], src[9]) + (4.0 * DistYCbCr(src[0], src[8]));
        float dist_07_01 = DistYCbCr(src[6], src[0]) + DistYCbCr(src[0], src[2]) + DistYCbCr(src[22], src[8]) + DistYCbCr(src[8], src[10]) + (4.0 * DistYCbCr(src[7], src[1]));
        bool dominantGradient = (DOMINANT_DIRECTION_THRESHOLD * dist_07_01) < dist_00_08;
        blendResult[1] = ((dist_00_08 > dist_07_01) && (v[0] != v[7]) && (v[0] != v[1])) ? ((dominantGradient) ? BLEND_DOMINANT : BLEND_NORMAL) : BLEND_NONE;
    }

    // Pixel Tap Mapping: --|21|22|--|--
    //                    19|06|07|08|--
    //                    18|05|00|01|--
    //                    --|04|03|--|--
    //                    --|--|--|--|--
    // Corner (0, 0)
    if (!((v[6] == v[7] && v[5] == v[0]) || (v[6] == v[5] && v[7] == v[0]))) {
        float dist_05_07 = DistYCbCr(src[18], src[6]) + DistYCbCr(src[6], src[22]) + DistYCbCr(src[4], src[0]) + DistYCbCr(src[0], src[8]) + (4.0 * DistYCbCr(src[5], src[7]));
        float dist_06_00 = DistYCbCr(src[19], src[5]) + DistYCbCr(src[5], src[3]) + DistYCbCr(src[21], src[7]) + DistYCbCr(src[7], src[1]) + (4.0 * DistYCbCr(src[6], src[0]));
        bool dominantGradient = (DOMINANT_DIRECTION_THRESHOLD * dist_05_07) < dist_06_00;
        blendResult[0] = ((dist_05_07 < dist_06_00) && (v[0] != v[5]) && (v[0] != v[7])) ? ((dominantGradient) ? BLEND_DOMINANT : BLEND_NORMAL) : BLEND_NONE;
    }

    float3 dst[4];
    dst[0] = src[0];
    dst[1] = src[0];
    dst[2] = src[0];
    dst[3] = src[0];

    // Scale pixel
    if (IsBlendingNeeded(blendResult)) {
        float3 k[9];
        float3 tempDst3;

        k[0] = src[0];
        k[1] = src[1];
        k[2] = src[2];
        k[3] = src[3];
        k[4] = src[4];
        k[5] = src[5];
        k[6] = src[6];
        k[7] = src[7];
        k[8] = src[8];
        ScalePixel(blendResult.xyzw, k, dst);

        k[1] = src[7];
        k[2] = src[8];
        k[3] = src[1];
        k[4] = src[2];
        k[5] = src[3];
        k[6] = src[4];
        k[7] = src[5];
        k[8] = src[6];
        tempDst3 = dst[3];
        dst[3] = dst[2];
        dst[2] = dst[1];
        dst[1] = dst[0];
        dst[0] = tempDst3;
        ScalePixel(blendResult.wxyz, k, dst);

        k[1] = src[5];
        k[2] = src[6];
        k[3] = src[7];
        k[4] = src[8];
        k[5] = src[1];
        k[6] = src[2];
        k[7] = src[3];
        k[8] = src[4];
        tempDst3 = dst[3];
        dst[3] = dst[2];
        dst[2] = dst[1];
        dst[1] = dst[0];
        dst[0] = tempDst3;
        ScalePixel(blendResult.zwxy, k, dst);

        k[1] = src[3];
        k[2] = src[4];
        k[3] = src[5];
        k[4] = src[6];
        k[5] = src[7];
        k[6] = src[8];
        k[7] = src[1];
        k[8] = src[2];
        tempDst3 = dst[3];
        dst[3] = dst[2];
        dst[2] = dst[1];
        dst[1] = dst[0];
        dst[0] = tempDst3;
        ScalePixel(blendResult.yzwx, k, dst);

        // Rotate the destination pixels back to 0 degrees.
        tempDst3 = dst[3];
        dst[3] = dst[2];
        dst[2] = dst[1];
        dst[1] = dst[0];
        dst[0] = tempDst3;
    }

    const uint2 outPos = dispatchId.xy * 2u;
    outputTex[outPos] = float4(dst[0], 1.0);
    outputTex[outPos + uint2(1, 0)] = float4(dst[1], 1.0);
    outputTex[outPos + uint2(1, 1)] = float4(dst[2], 1.0);
    outputTex[outPos + uint2(0, 1)] = float4(dst[3], 1.0);
}
