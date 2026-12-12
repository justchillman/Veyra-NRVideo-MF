// Spatial scaling kernels for the presentation sampler. License and provenance:
// THIRD_PARTY_NOTICES.md, "Presentation scaling filters".
#ifndef VEYRA_SCALING_FILTERS_HLSLI
#define VEYRA_SCALING_FILTERS_HLSLI

float4 ScalingTexel(Texture2D<float4> tex, int2 p, int2 last)
{
    return tex.Load(int3(clamp(p, int2(0, 0), last), 0));
}

// A logical texel still comes from the processed texture, not from the
// original capture. Sample its center (a 2x virtual grid averages 2x2).
float4 ScalingGridSample(Texture2D<float4> tex, SamplerState samp, int2 p, float2 size)
{
    return tex.SampleLevel(samp, (clamp(float2(p), 0.0, size - 1.0) + 0.5) / size, 0);
}

float4 ScalingPoint(Texture2D<float4> tex, SamplerState samp, int2 p, float2 size, bool virtualGrid)
{
    [branch] if (virtualGrid) return ScalingGridSample(tex, samp, p, size);
    return ScalingTexel(tex, p, int2(size) - 1);
}

float4 ScalingSharpBilinear(Texture2D<float4> tex, SamplerState samp,
                            float2 uv, float2 size, float2 texelsPerPixel, bool virtualGrid)
{
    const float2 grid = uv * size;
    const float2 integerScale = floor(1.0 / max(texelsPerPixel, 1e-6) + 1e-4);
    const float2 phase = saturate((frac(grid) - 0.5) * max(integerScale, 1.0) + 0.5);
    const float2 q = floor(grid) + phase;
    [branch] if (virtualGrid) {
        const int2 lo=int2(floor(q-0.5));
        const float2 f=frac(q-0.5);
        const float4 a=ScalingGridSample(tex,samp,lo,size);
        const float4 b=ScalingGridSample(tex,samp,lo+int2(1,0),size);
        const float4 c=ScalingGridSample(tex,samp,lo+int2(0,1),size);
        const float4 d=ScalingGridSample(tex,samp,lo+int2(1,1),size);
        return lerp(lerp(a,b,f.x),lerp(c,d,f.x),f.y);
    }
    return tex.SampleLevel(samp, q / size, 0);
}

// Qualcomm SGSR v1 (RGBA mode). Preserve the presentation texture's alpha and
// extended colour range instead of emitting opaque, saturated RGBA.
float2 ScalingSgsrWeight(float2 d, float c, float stddev)
{
    const float x = dot(d, d) * 0.5 + saturate(abs(c) * stddev);
    const float a = x - 4.0;
    const float w = (x * a - a) * a * a;
    return float2(w, w * c);
}

float4 ScalingGatherGreen(Texture2D<float4> tex, SamplerState samp, int2 p, float2 size, bool virtualGrid)
{
    [branch] if (!virtualGrid) return tex.GatherGreen(samp, float2(p) / size);
    // HLSL Gather order: bottom-left, bottom-right, top-right, top-left.
    return float4(ScalingGridSample(tex,samp,p+int2(-1,0),size).g,
                  ScalingGridSample(tex,samp,p,size).g,
                  ScalingGridSample(tex,samp,p+int2(0,-1),size).g,
                  ScalingGridSample(tex,samp,p+int2(-1,-1),size).g);
}

float4 ScalingSgsr(Texture2D<float4> tex, SamplerState samp, float2 uv, float2 size, bool virtualGrid)
{
    const float2 q = uv * size + float2(-0.5, 0.5);
    const float2 p = frac(q);
    const int2 origin = int2(floor(q));
    float4 rgb = tex.SampleLevel(samp, uv, 0);
    float4 l = ScalingGatherGreen(tex,samp,origin,size,virtualGrid);
    const float vote = abs(l.z - l.y) + abs(rgb.g - l.y) + abs(rgb.g - l.z);
    [branch] if (vote <= 8.0 / 255.0) return rgb;
    float4 r = ScalingGatherGreen(tex,samp,origin+int2(2,0),size,virtualGrid);
    float4 ud;
    ud.xy = ScalingGatherGreen(tex,samp,origin+int2(1,-1),size,virtualGrid).wz;
    ud.zw = ScalingGatherGreen(tex,samp,origin+int2(1,1),size,virtualGrid).yx;
    const float mean = (l.y + l.z + r.x + r.w) * 0.25;
    l -= mean; r -= mean; ud -= mean;
    const float sum = dot(abs(l) + abs(r) + abs(ud), 1.0);
    const float sigma = 10.14185 / max(sum, 1e-6);
    const float s = sigma * sigma;
    float2 w = ScalingSgsrWeight(p - float2(0,-1), ud.x, s);
    w += ScalingSgsrWeight(p - float2(1,-1), ud.y, s);
    w += ScalingSgsrWeight(p - float2(1, 2), ud.z, s);
    w += ScalingSgsrWeight(p - float2(0, 2), ud.w, s);
    w += ScalingSgsrWeight(p - float2(-1,1), l.x, s);
    w += ScalingSgsrWeight(p - float2( 0,1), l.y, s);
    w += ScalingSgsrWeight(p, l.z, s);
    w += ScalingSgsrWeight(p - float2(-1,0), l.w, s);
    w += ScalingSgsrWeight(p - float2(1,1), r.x, s);
    w += ScalingSgsrWeight(p - float2(2,1), r.y, s);
    w += ScalingSgsrWeight(p - float2(2,0), r.z, s);
    w += ScalingSgsrWeight(p - float2(1,0), r.w, s);
    const float lo = min(min(l.y, l.z), min(r.x, r.w));
    const float hi = max(max(l.y, l.z), max(r.x, r.w));
    const float delta = clamp(2.0 * w.y / (abs(w.x) > 1e-6 ? w.x : 1.0), lo, hi) + mean - rgb.g;
    rgb.rgb += delta;
    return rgb;
}

// Fold the fractional output position into the five Gaussian weights first;
// then pair the resulting six texels into three hardware bilinear taps.
void ScalingDogAxis(float p, out float3 loc, out float3 weight)
{
    const float a = 0.06136, b = 0.24477, c = 0.38774;
    const float f = frac(p);
    const float3 even = lerp(float3(a,c,a), float3(0,b,b), f);
    const float3 odd = lerp(float3(b,b,0), float3(a,c,a), f);
    weight = even + odd;
    loc = floor(p) + float3(-1.5,0.5,2.5) + odd / weight;
}

// bloc97's Anime4K v3.2 DoG, fused at the target grid. Use the Gaussian
// samples as the anti-ringing envelope instead of a separate min/max pass.
float4 ScalingAnime4K(Texture2D<float4> tex, SamplerState samp, float2 uv, float2 size)
{
    const float3 luma = float3(0.299, 0.587, 0.114);
    const float2 p = uv * size - 0.5;
    float3 sx, sy, wx, wy;
    ScalingDogAxis(p.x, sx, wx);
    ScalingDogAxis(p.y, sy, wy);
    float4 center = tex.SampleLevel(samp, uv, 0);
    const float y0 = dot(center.rgb, luma);
    float blurred = 0.0;
    float lo = y0, hi = y0;
    [unroll] for (int y = 0; y < 3; ++y) {
        [unroll] for (int x = 0; x < 3; ++x) {
            const float yy = dot(tex.SampleLevel(samp,float2(sx[x],sy[y])/size,0).rgb,luma);
            blurred += yy * wx[x] * wy[y];
            lo = min(lo, yy); hi = max(hi, yy);
        }
    }
    center.rgb += clamp(y0 + (y0 - blurred) * 0.8, lo, hi) - y0;
    return center;
}

// Cubic B-spline: all four coefficients are positive, so each adjacent
// pair can be evaluated with one hardware bilinear sample (four taps in 2D).
void ScalingSplineAxis(float p, out float2 loc, out float2 weight)
{
    const float t = frac(p), f = 1.0 - t;
    const float4 w = float4(f*f*f, 4.0 + t*t*(3.0*t-6.0),
                            4.0 + f*f*(3.0*f-6.0), t*t*t) / 6.0;
    weight = w.xz + w.yw;
    loc = floor(p) + float2(-0.5, 1.5) + w.yw / weight;
}

float4 ScalingSpline(Texture2D<float4> tex, SamplerState samp, float2 uv, float2 size)
{
    const float2 p = uv * size - 0.5;
    float2 x, y, wx, wy;
    ScalingSplineAxis(p.x, x, wx);
    ScalingSplineAxis(p.y, y, wy);
    float4 c = 0.0;
    [unroll] for (int j = 0; j < 2; ++j)
        [unroll] for (int i = 0; i < 2; ++i)
            c += tex.SampleLevel(samp, float2(x[i], y[j]) / size, 0) * wx[i] * wy[j];
    return c;
}

// Bicubic followed by the FidelityFX CAS sharpen-only cross stencil, fused
// into the presentation draw. All five samples are on the output pixel grid.
float4 ScalingBcas(Texture2D<float4> tex, SamplerState samp, float2 uv, float2 size,
                   float2 dx, float2 dy)
{
    float4 center = ScalingSpline(tex, samp, uv, size);
    const float3 a = ScalingSpline(tex, samp, uv - dx, size).rgb;
    const float3 b = ScalingSpline(tex, samp, uv + dx, size).rgb;
    const float3 c = ScalingSpline(tex, samp, uv - dy, size).rgb;
    const float3 d = ScalingSpline(tex, samp, uv + dy, size).rgb;
    const float3 lo = min(center.rgb, min(min(a, b), min(c, d)));
    const float3 hi = max(center.rgb, max(max(a, b), max(c, d)));
    const float3 weight = -0.147 * sqrt(saturate(min(lo, 1.0 - hi) / max(hi, 1e-6)));
    center.rgb = (center.rgb + weight * (a + b + c + d)) / (1.0 + 4.0 * weight);
    return center;
}

// Hyllian xBR-LV2, corner A. The point sampler is implemented with clamped
// loads; the transition width follows the current magnification, not a
// hard-coded 4x. The original four lanes evaluate four rotated corners.
float4 ScalingXbrDistance(float4 a, float4 b, float4 c, float4 d,
                          float4 e, float4 f, float4 g, float4 h)
{
    return abs(a-b) + abs(a-c) + abs(d-e) + abs(d-f) + 4.0*abs(g-h);
}

float4 ScalingXbr(Texture2D<float4> tex, SamplerState samp, float2 uv, float2 size, float width, bool virtualGrid)
{
    const float2 p = uv * size;
    const float2 fp = frac(p);
    const int2 q = int2(floor(p));
    const float4 center = ScalingPoint(tex, samp, q, size, virtualGrid);
    const float3 E = center.rgb;
    const float3 Y = 48.0 * float3(0.2126, 0.7152, 0.0722);
#define VEYRA_XBR_RGB(X, Y) ScalingPoint(tex, samp, q + int2(X, Y), size, virtualGrid).rgb
#define VEYRA_XBR_LUMA(X, YY) dot(VEYRA_XBR_RGB(X, YY), Y)
    const float3 B = VEYRA_XBR_RGB(0,-1), D = VEYRA_XBR_RGB(-1,0);
    const float3 F = VEYRA_XBR_RGB(1,0), H = VEYRA_XBR_RGB(0,1);
    const float4 b = float4(dot(B,Y), dot(D,Y), dot(H,Y), dot(F,Y));
    const float4 c = float4(VEYRA_XBR_LUMA(1,-1), VEYRA_XBR_LUMA(-1,-1),
                            VEYRA_XBR_LUMA(-1,1), VEYRA_XBR_LUMA(1,1));
    const float4 i4 = float4(VEYRA_XBR_LUMA(2,1), VEYRA_XBR_LUMA(1,-2),
                             VEYRA_XBR_LUMA(-2,-1), VEYRA_XBR_LUMA(-1,2));
    const float4 i5 = float4(VEYRA_XBR_LUMA(1,2), VEYRA_XBR_LUMA(2,-1),
                             VEYRA_XBR_LUMA(-1,-2), VEYRA_XBR_LUMA(-2,1));
    const float4 h5 = float4(VEYRA_XBR_LUMA(0,2), VEYRA_XBR_LUMA(2,0),
                             VEYRA_XBR_LUMA(0,-2), VEYRA_XBR_LUMA(-2,0));
#undef VEYRA_XBR_LUMA
#undef VEYRA_XBR_RGB
    const float4 d=b.yzwx, f=b.wxyz, g=c.zwxy, h=b.zwxy, i=c.wxyz, f4=h5.yzwx;
    const float4 e = dot(E, Y);
    const float4 w1 = ScalingXbrDistance(e,c,g,i,h5,f4,h,f);
    const float4 w2 = ScalingXbrDistance(h,d,i5,f,i4,b,e,i);
    const bool4 allowed = and(e != f, e != h);
    const bool4 edi = and(w1 <= w2, allowed);
    const bool4 ed = and(and(w1 < w2, allowed), !(and(edi.yzwx, edi.wxyz)));
    const float4 fg = abs(f - g), hc = abs(h - c);
    const bool4 edL = and(and(ed,!edi.yzwx), and(2*fg <= hc, and(and(e != g,d != g),abs(e-c) < 25.0)));
    const bool4 edU = and(and(ed,!edi.wxyz), and(fg >= 2*hc, and(and(e != c,b != c),abs(e-g) < 25.0)));
    const float4 t = fp.y * float4(1,-1,-1,1);
    const float4 fx = t + fp.x * float4(1,1,-1,-1) - float4(1.5,0.5,-0.5,0.5);
    const float4 fxL = t + fp.x * float4(0.5,2,-0.5,-2) - float4(1,1,-0.5,0);
    const float4 fxU = t + fp.x * float4(2,0.5,-2,-0.5) - float4(2,0,-1,0.5);
    const float4 dL = width * float4(0.5,1,0.5,1), dU = dL.yxwz;
    const float4 m = max(max(ed * saturate(0.5 + fx/(2*width)),
                             edi * saturate(0.5 + (fx-0.25)/(2*width))),
                         max(edL * saturate(0.5 + fxL/(2*dL)), edU * saturate(0.5 + fxU/(2*dU))));
    const bool4 pick = abs(e-f) <= abs(e-h);
    const float3 a = lerp(lerp(E, pick.x ? F : H, m.x), pick.z ? D : B, m.z);
    const float3 z = lerp(lerp(E, pick.y ? B : F, m.y), pick.w ? H : D, m.w);
    return float4(dot(abs(E-a), 1.0) <= dot(abs(E-z), 1.0) ? z : a, center.a);
}

#endif
