#pragma once
#include <cstddef>
#include <cstdint>

namespace veyra::source {
struct MfCaptureBufferView {
    size_t offset = 0;
    unsigned stride = 0;
    bool bottomUp = false;
};

// Validate the entire storage, including the padding in the final row. For
// negative pitch, scanlineOffset is the displayed top row, not buffer start.
inline bool mfCaptureBufferView(size_t length, size_t scanlineOffset, int32_t pitch,
    unsigned rowBytes, unsigned height, bool semiplanar, MfCaptureBufferView& out, unsigned alignment = 1, bool fullChromaHeight = false)
{
    if (!height || !rowBytes || !pitch || scanlineOffset > length) return false;
    const uint64_t stride = pitch < 0 ? uint64_t(-int64_t(pitch)) : uint64_t(pitch);
    if (!alignment || stride % alignment || stride < rowBytes || (semiplanar && (pitch < 0 || (!fullChromaHeight && height % 2)))) return false;
    const uint64_t backwards = pitch < 0 ? stride * (height - 1) : 0;
    if (scanlineOffset < backwards) return false;
    const size_t offset = scanlineOffset - size_t(backwards);
    const uint64_t rows = uint64_t(height) + (semiplanar ? (fullChromaHeight ? height : height / 2) : 0);
    if (stride * rows > length - offset) return false;
    out = {offset, unsigned(stride), pitch < 0};
    return true;
}
}
