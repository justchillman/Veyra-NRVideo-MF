#pragma once
#include "veyra/engine/PresentationUpscaler.h"
#include "veyra/pipeline/GpuPassUtils.h"
#include <array>

namespace veyra::engine {
// Owned by one presenter and submitted on its ordered graphics queue. Caller
// resets after draining. Per-command-slot SRV/UAV descriptors are writable only
// after that slot's command allocator is acquired. Scratch is reused in queue order.
class AdvancedPreviewPass {
public:
    struct Draw {
        const pipeline::GraphicsPass* pass=nullptr;
        ID3D12PipelineState* pso=nullptr;
        ID3D12Resource* result=nullptr;
        D3D12_GPU_DESCRIPTOR_HANDLE srv{};
        bool residual=false;
        explicit operator bool()const{return result!=nullptr;}
    };
    Draw record(ID3D12Device*,ID3D12GraphicsCommandList*,unsigned commandSlot,
                ID3D12Resource* source,DXGI_FORMAT presentationFormat,
                PresentationUpscaler,unsigned inputWidth,unsigned inputHeight,bool adaptive);
private:
    static constexpr unsigned kSlots=4;
    struct Program {
        std::array<pipeline::ComputePass,5> stages;
        bool attempted=false,ready=false,allocationFailed=false;
    };
    struct Scratch {
        std::array<Microsoft::WRL::ComPtr<ID3D12Resource>,3> features;
        Microsoft::WRL::ComPtr<ID3D12Resource> result;
        bool attempted=false;
    };
    bool ensureCompose(ID3D12Device*,DXGI_FORMAT);
    pipeline::GraphicsPass compose_;
    Microsoft::WRL::ComPtr<ID3D12PipelineState> adaptive_;
    bool composeAttempted_=false;
    std::array<Program,9> programs_;
    // Restore, shared 2x family, and ScaleFX each allocate on first use.
    std::array<Scratch,3> scratch_;
};
}
