#pragma once
#include <array>
#include <cstdint>
#include <string_view>

namespace veyra::engine {
// The numeric values are part of the PresentBlit shader ABI (bits 11–13).
enum class PresentationUpscaler : uint8_t {
    Legacy = 0, Sgsr = 1, Bcas = 2, Anime4k = 3, Xbr = 4,
    SharpBilinear = 5, Integer = 6, Nearest = 7,
    AnimeRestore, AnimeUpscale, Xbrz, ScaleFx, Hq2x, Lq2x, SuperEagle, SuperSai, Sai2x,
};

constexpr PresentationUpscaler parsePresentationUpscaler(std::string_view id) {
    constexpr std::array<std::string_view, 16> ids{
        "sgsr", "bcas", "anime4k", "xbr", "sharp-bilinear", "integer", "nearest",
        "anime4k-restore-cnn-s", "anime4k-upscale-cnn-s", "xbrz", "scalefx", "hq2x", "lq2x",
        "super-eagle", "super-2xsai", "2xsai",
    };
    for (unsigned i = 0; i < ids.size(); ++i)
        if (ids[i] == id) return static_cast<PresentationUpscaler>(i + 1);
    return PresentationUpscaler::Legacy;
}

inline constexpr unsigned kDefaultUpscalerStrength = 100;
inline constexpr unsigned kMaxUpscalerStrength = 200;

constexpr bool isAdvancedUpscaler(PresentationUpscaler mode) {
    return mode > PresentationUpscaler::Nearest;
}

constexpr unsigned presentationUpscalerFlags(PresentationUpscaler mode, unsigned strength = kDefaultUpscalerStrength) {
    if (mode == PresentationUpscaler::Legacy || strength == 0 || isAdvancedUpscaler(mode)) return 0;
    // Bits 14–21 store strength + 1; a zero field preserves the original 100% ABI.
    const unsigned amount = strength == kDefaultUpscalerStrength ? 0 :
        1 + (strength > kMaxUpscalerStrength ? kMaxUpscalerStrength : strength);
    return (unsigned(mode) << 11) | (amount << 14);
}

constexpr bool isSdrOnlyUpscaler(PresentationUpscaler mode) {
    return (mode >= PresentationUpscaler::Sgsr && mode <= PresentationUpscaler::Xbr)||isAdvancedUpscaler(mode);
}
}
