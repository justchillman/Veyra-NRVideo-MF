#include "AdvancedPreviewPass.h"
#include <algorithm>
#include <format>

namespace veyra::engine {
namespace {
constexpr auto kIntermediate=DXGI_FORMAT_R16G16B16A16_FLOAT;
auto fit(unsigned w,unsigned h,unsigned capW,unsigned capH) {
    const auto scale=std::min({1.0,double(capW)/w,double(capH)/h});
    return std::pair{std::max(1u,unsigned(w*scale)),std::max(1u,unsigned(h*scale))};
}
}

bool AdvancedPreviewPass::ensureCompose(ID3D12Device* d,DXGI_FORMAT format) {
    if(composeAttempted_)return bool(compose_.heap);
    composeAttempted_=true;
    std::vector<uint8_t> vs,ps;
    if(!pipeline::loadShaderBytes("PresentBlit_vs.dxil",vs)||
       !pipeline::loadShaderBytes("PresentAdvanced_ps.dxil",ps)||
       !compose_.create(d,vs,ps,2*kSlots,format,20,true,2))return false;
    if(pipeline::loadShaderBytes("PresentAdaptiveAdvanced_ps.dxil",ps))
        compose_.createPipelineState(d,vs,ps,format,adaptive_);
    return true;
}

AdvancedPreviewPass::Draw AdvancedPreviewPass::record(ID3D12Device* d,ID3D12GraphicsCommandList* list,
    unsigned slot,ID3D12Resource* source,DXGI_FORMAT format,PresentationUpscaler mode,unsigned inputWidth,
    unsigned inputHeight,bool adaptive) {
    if(slot>=kSlots||!source||!inputWidth||!inputHeight||!ensureCompose(d,format))return {};
    auto* pso=adaptive?adaptive_.Get():compose_.pso.Get();
    if(!pso)return {};
    if(!isAdvancedUpscaler(mode)||mode>PresentationUpscaler::Sai2x)return {};
    const bool restore=mode==PresentationUpscaler::AnimeRestore;
    const bool cnn=restore||mode==PresentationUpscaler::AnimeUpscale;
    const bool scaleFx=mode==PresentationUpscaler::ScaleFx;
    const bool xbrz=mode==PresentationUpscaler::Xbrz;
    const unsigned n=restore?1:scaleFx?3:2;
    const unsigned stages=cnn?4:scaleFx?5:1;
    const unsigned index=unsigned(mode)-unsigned(PresentationUpscaler::AnimeRestore);
    const auto src=source->GetDesc();
    // Budget the optional intermediates at no more than 3840 x 2160;
    // restoration has its own 1440p cap. HDMI is the earliest available grid.
    const auto [w,h]=restore?fit(unsigned(src.Width),src.Height,2560,1440):
        fit(inputWidth,inputHeight,3840/n,2160/n);
    auto& program=programs_[index];
    if(!program.attempted){
        program.attempted=true;
        program.ready=true;
        for(unsigned i=0;i<stages&&program.ready;++i){
            std::vector<uint8_t> bytes;
            const auto file=cnn?std::format("AdvancedAnime4K{}.dxil",i+(restore?0:4)):
                scaleFx?std::format("AdvancedScaleFx{}.dxil",i):xbrz?std::string("AdvancedXbrz0.dxil"):
                std::format("AdvancedRetro2x{}.dxil",unsigned(mode)-unsigned(PresentationUpscaler::Hq2x));
            const unsigned srvCount=scaleFx?2:1;
            program.ready=pipeline::loadShaderBytes(file.c_str(),bytes)&&
                program.stages[i].create(d,bytes,(srvCount+1)*kSlots,srvCount,1,4,0,true);
        }
        if(!program.ready)log::warn("advanced-scaling","Shader or PSO unavailable; using standard preview");
    }
    if(!program.ready)return {};
    // Separate the CNN 2x scratch from the one-pass modes so switching to a
    // one-pass mode doesn't allocate CNN feature maps. All 2x modes share output.
    auto& scratch=scratch_[restore?0:scaleFx?2:1];
    if(!scratch.attempted){
        scratch.attempted=true;
        scratch.result=pipeline::makeTexture(d,w*n,h*n,kIntermediate,true);
        if(!scratch.result)log::warn("advanced-scaling","Result allocation failed; using standard preview");
    }
    if(!scratch.result)return {};
    const unsigned featureCount=cnn?2:scaleFx?3:0;
    for(unsigned i=0;i<featureCount;++i){
        if(!scratch.features[i]&&!program.allocationFailed)
            scratch.features[i]=pipeline::makeTexture(d,w,h,kIntermediate,true);
        if(!scratch.features[i]){
            if(!program.allocationFailed)log::warn("advanced-scaling","Scratch allocation failed; using standard preview");
            program.allocationFailed=true;
            return {};
        }
    }
    pipeline::StateTracker state;
    const float constants[4]={float(w),float(h),0,0};
    std::array<ID3D12Resource*,5> textures{source,scratch.features[0].Get(),scratch.features[1].Get(),
        scratch.features[2].Get(),scratch.result.Get()};
    constexpr unsigned cnnIn[]={0,1,2,1},cnnOut[]={1,2,1,4};
    constexpr unsigned fxIn[]={0,1,2,3,1},fxAux[]={0,0,1,0,0},fxOut[]={1,2,3,1,4};
    for(unsigned i=0;i<stages;++i){
        const unsigned in=cnn?cnnIn[i]:scaleFx?fxIn[i]:0,out=cnn?cnnOut[i]:scaleFx?fxOut[i]:4;
        const auto& pass=program.stages[i];
        const unsigned srvCount=scaleFx?2:1;
        const auto offset=(srvCount+1)*slot;
        const auto bindInput=[&](unsigned t,unsigned descriptor){
            state.transition(list,textures[t],D3D12_RESOURCE_STATE_NON_PIXEL_SHADER_RESOURCE);
            pipeline::makeSrv(d,textures[t],t==0?format:kIntermediate,pipeline::cpuHandleOf(pass,descriptor));
        };
        bindInput(in,offset);
        if(scaleFx)bindInput(fxAux[i],offset+1);
        state.transition(list,textures[out],D3D12_RESOURCE_STATE_UNORDERED_ACCESS);
        pipeline::makeUav(d,textures[out],kIntermediate,pipeline::cpuHandleOf(pass,offset+srvCount));
        pass.bind(list,constants,pipeline::gpuHandleOf(pass,offset).ptr,pipeline::gpuHandleOf(pass,offset+srvCount).ptr);
        list->Dispatch((w+7)/8,(h+7)/8,1);
    }
    for(auto* t:textures)if(t)state.transition(list,t,D3D12_RESOURCE_STATE_COMMON);
    const auto cpu=compose_.heap->GetCPUDescriptorHandleForHeapStart().ptr+2*size_t(slot)*compose_.increment;
    pipeline::makeSrv(d,source,format,{cpu});
    pipeline::makeSrv(d,textures.back(),kIntermediate,{cpu+compose_.increment});
    return {&compose_,pso,textures.back(),
        {compose_.heap->GetGPUDescriptorHandleForHeapStart().ptr+2*size_t(slot)*compose_.increment},cnn};
}
}
