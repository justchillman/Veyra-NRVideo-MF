#include "veyra/source/CaptureCardSource.h"
#include "veyra/pipeline/FramePacket.h"
#include <algorithm>
#include <chrono>
#include <filesystem>
#include <iostream>
#include <string>
#include <thread>
#include <vector>
extern "C" {
#include <libavformat/avformat.h>
#include <libavutil/frame.h>
}

using namespace veyra;
namespace {
bool rangeOverrideTest(AVFormatContext* file,int index,source::CaptureCodec codec){
    const auto* stream=file->streams[index];const auto* params=stream->codecpar;
    source::CaptureCardSource captures[3];
    for(unsigned range=0;range<3;++range)
        if(!captures[range].configureMfCompressedForTest(codec,unsigned(params->width),unsigned(params->height),
                {params->extradata,size_t(params->extradata_size)},range))return false;
    struct Result{bool got=false;int64_t pts=0;pipeline::ColorRange range=pipeline::ColorRange::Unknown;AVColorRange frameRange=AVCOL_RANGE_UNSPECIFIED;std::vector<uint16_t> samples;};
    Result results[3];AVPacket* packet=av_packet_alloc();if(!packet)return false;
    bool ok=true;
    while(ok&&av_read_frame(file,packet)>=0){
        if(packet->stream_index==index){
            if(packet->pts==AV_NOPTS_VALUE){ok=false;break;}
            const int64_t pts=av_rescale_q(packet->pts,stream->time_base,AVRational{1,10000000});
            const int64_t duration=av_rescale_q(packet->duration,stream->time_base,AVRational{1,10000000});
            for(unsigned i=0;i<3;++i){
                if(results[i].got)continue;
                captures[i].injectMfCompressedForTest({packet->data,size_t(packet->size)},pts,duration,false);
                pipeline::FramePacket out;const AVFrame* frame=nullptr;const auto state=captures[i].read(out,&frame);
                if(state==source::SourceReadStatus::Error){ok=false;break;}
                if(state!=source::SourceReadStatus::Frame)continue;
                if(!frame||frame->format!=AV_PIX_FMT_P010){ok=false;break;}
                auto& result=results[i];result.got=true;result.pts=out.pts.to100ns();result.range=out.colorInfo.range;result.frameRange=frame->color_range;
                for(int plane=0;plane<2;++plane)for(int y=0;y<(plane?frame->height/2:frame->height);++y){
                    const auto* row=reinterpret_cast<const uint16_t*>(frame->data[plane]+ptrdiff_t(y)*frame->linesize[plane]);
                    result.samples.insert(result.samples.end(),row,row+frame->width);
                }
            }
            if(results[0].got&&results[1].got&&results[2].got)break;
        }
        av_packet_unref(packet);
    }
    av_packet_free(&packet);
    const auto expectedAuto=codec==source::CaptureCodec::Mjpeg||params->color_range==AVCOL_RANGE_JPEG?pipeline::ColorRange::Full:pipeline::ColorRange::Limited;
    ok=ok&&results[0].got&&results[1].got&&results[2].got&&results[0].pts==results[1].pts&&results[1].pts==results[2].pts&&
        results[0].range==expectedAuto&&results[1].range==pipeline::ColorRange::Limited&&results[2].range==pipeline::ColorRange::Full&&
        results[0].frameRange==(expectedAuto==pipeline::ColorRange::Full?AVCOL_RANGE_JPEG:AVCOL_RANGE_MPEG)&&
        results[1].frameRange==AVCOL_RANGE_MPEG&&results[2].frameRange==AVCOL_RANGE_JPEG&&
        results[0].samples==results[1].samples&&results[1].samples==results[2].samples;
    std::cout<<"MF range override auto="<<int(results[0].range)<<" limited="<<int(results[1].range)<<" full="<<int(results[2].range)
             <<" samples="<<results[0].samples.size()<<" pixelsMatch="<<(results[0].samples==results[1].samples&&results[1].samples==results[2].samples)
             <<" status="<<(ok?"PASS":"FAIL")<<'\n';
    for(auto& capture:captures)capture.close();return ok;
}
}
int wmain(int argc,wchar_t** argv){
    if(argc<2||argc>3){std::cerr<<"usage: veyra_mf_compressed_ingress_tests <video fixture> [--discontinuity|--burst|--dependent-recovery|--expect-depth-error|--expect-decode-error]\n";return 2;}
    const bool discontinuity=argc==3&&std::wstring_view(argv[2])==L"--discontinuity";
    const bool burst=argc==3&&std::wstring_view(argv[2])==L"--burst";
    const bool dependentRecovery=argc==3&&std::wstring_view(argv[2])==L"--dependent-recovery";
    const bool expectDepthError=argc==3&&std::wstring_view(argv[2])==L"--expect-depth-error";
    const bool expectDecodeError=argc==3&&std::wstring_view(argv[2])==L"--expect-decode-error";
    const bool testRange=argc==3&&std::wstring_view(argv[2])==L"--range-override";
    if(argc==3&&!discontinuity&&!burst&&!dependentRecovery&&!expectDepthError&&!expectDecodeError&&!testRange)return 2;
    const auto name=std::filesystem::path(argv[1]).u8string();const std::string path(name.begin(),name.end());
    AVFormatContext* file=nullptr;if(avformat_open_input(&file,path.c_str(),nullptr,nullptr)<0)return 2;
    if(avformat_find_stream_info(file,nullptr)<0){avformat_close_input(&file);return 2;}
    const int index=av_find_best_stream(file,AVMEDIA_TYPE_VIDEO,-1,-1,nullptr,0);
    if(index<0){avformat_close_input(&file);return 2;}
    const auto* stream=file->streams[index];const auto* params=stream->codecpar;
    const auto codec=params->codec_id==AV_CODEC_ID_MJPEG?source::CaptureCodec::Mjpeg:
        params->codec_id==AV_CODEC_ID_H264?source::CaptureCodec::H264:
        params->codec_id==AV_CODEC_ID_HEVC?source::CaptureCodec::Hevc:source::CaptureCodec::None;
    if(testRange){const bool pass=codec!=source::CaptureCodec::None&&rangeOverrideTest(file,index,codec);avformat_close_input(&file);return pass?0:1;}
    const bool expectHdr=params->color_trc==AVCOL_TRC_SMPTE2084;
    source::CaptureCardSource capture;
    bool ok=codec!=source::CaptureCodec::None&&capture.configureMfCompressedForTest(codec,unsigned(params->width),unsigned(params->height),
        {params->extradata,size_t(params->extradata_size)});
    AVPacket* packet=av_packet_alloc();if(!packet)ok=false;
    std::vector<int64_t> inputs,outputs;uint64_t previousSequence=0;bool sawOpen=false,sawHdr=false,sawDetail=false,sawDiscontinuity=false,sawRecoveryKey=false,sawDepthError=false,sawDecodeError=false;
    auto read=[&]{
        pipeline::FramePacket framePacket;const AVFrame* frame=nullptr;const auto result=capture.read(framePacket,&frame);
        if(result==source::SourceReadStatus::Error){
            sawDepthError=expectDepthError&&capture.errorMessage().find(L"exceeds 10-bit precision")!=std::wstring::npos;
            sawDecodeError=expectDecodeError&&capture.errorMessage().find(L"could not decode the compressed stream")!=std::wstring::npos;
            if(!sawDepthError&&!sawDecodeError){std::cerr<<"capture read error\n";ok=false;}return;
        }
        if(result!=source::SourceReadStatus::Frame)return;
        if(!frame||frame->format!=AV_PIX_FMT_P010||framePacket.pts.isUnknown()||framePacket.sequence<=previousSequence||
           (!outputs.empty()&&framePacket.pts.to100ns()<=outputs.back())){ok=false;return;}
        const auto readHost=std::chrono::duration_cast<std::chrono::nanoseconds>(
            std::chrono::steady_clock::now().time_since_epoch()).count()/100;
        if(framePacket.arrivalHost100ns<=0||framePacket.decodedHost100ns<framePacket.arrivalHost100ns||
           framePacket.decodedHost100ns>readHost){std::cerr<<"invalid arrival/decode host timestamps\n";ok=false;return;}
        previousSequence=framePacket.sequence;outputs.push_back(framePacket.pts.to100ns());
        sawOpen|=pipeline::hasFrameFlag(framePacket.flags,pipeline::FrameFlagBits::Open);
        sawDiscontinuity|=pipeline::hasFrameFlag(framePacket.flags,pipeline::FrameFlagBits::Discontinuity);
        sawRecoveryKey|=pipeline::hasFrameFlag(framePacket.flags,pipeline::FrameFlagBits::Discontinuity)&&(frame->flags&AV_FRAME_FLAG_KEY);
        sawHdr|=framePacket.colorInfo.isHdrPath()&&framePacket.colorInfo.primaries==pipeline::ColorPrimaries::BT2020;
        for(int y=0;y<frame->height&&!sawDetail;++y){const auto* row=reinterpret_cast<const uint16_t*>(frame->data[0]+ptrdiff_t(y)*frame->linesize[0]);
            for(int x=0;x<frame->width;++x){if(row[x]&63)ok=false;if((row[x]>>6)&3)sawDetail=true;}}
        if(codec==source::CaptureCodec::Mjpeg&&framePacket.colorInfo.range!=pipeline::ColorRange::Full)ok=false;
    };
    if(expectDecodeError){
        constexpr uint8_t invalid[]={0xff,0xff,0xff,0xff};
        for(int i=0;i<1500&&!sawDecodeError;++i){
            const int64_t pts=int64_t(i)*333333;inputs.push_back(pts);
            capture.injectMfCompressedForTest(invalid,pts,333333,false);
            std::this_thread::sleep_for(std::chrono::milliseconds(1));
            pipeline::FramePacket ignored;const AVFrame* frame=nullptr;
            if(capture.tryRead(ignored,&frame)==source::SourceReadStatus::Error)
                sawDecodeError=capture.errorMessage().find(L"could not decode the compressed stream")!=std::wstring::npos;
        }
    }else if(dependentRecovery){
        std::vector<uint8_t> key,dependent;
        while(av_read_frame(file,packet)>=0){
            if(packet->stream_index==index){auto& selected=(packet->flags&AV_PKT_FLAG_KEY)?key:dependent;
                if(selected.empty())selected.assign(packet->data,packet->data+packet->size);}
            av_packet_unref(packet);
            if(!key.empty()&&!dependent.empty())break;
        }
        if(key.empty()||dependent.empty()||codec==source::CaptureCodec::Mjpeg)ok=false;
        if(ok){
            int64_t pts=0;inputs.push_back(pts);capture.injectMfCompressedForTest(key,pts,333333,false);read();
            for(int i=0;i<1200;++i){pts+=333333;inputs.push_back(pts);capture.injectMfCompressedForTest(dependent,pts,333333,false);}
            for(int i=0;i<8;++i){pts+=333333;inputs.push_back(pts);capture.injectMfCompressedForTest(key,pts,333333,false);}
        }
    }
    while(ok&&!sawDepthError&&!dependentRecovery&&!expectDecodeError&&av_read_frame(file,packet)>=0){
        if(packet->stream_index==index){
            if(packet->pts==AV_NOPTS_VALUE){ok=false;break;}
            const auto pts=av_rescale_q(packet->pts,stream->time_base,AVRational{1,10000000})+(discontinuity&&inputs.size()>=4?10000000:0);
            const auto duration=av_rescale_q(packet->duration,stream->time_base,AVRational{1,10000000});
            inputs.push_back(pts);capture.injectMfCompressedForTest({packet->data,size_t(packet->size)},pts,duration,discontinuity&&inputs.size()==5);
            if(burst){for(int i=1;i<1200;++i){const int64_t burstPts=pts+int64_t(i)*333333;inputs.push_back(burstPts);capture.injectMfCompressedForTest({packet->data,size_t(packet->size)},burstPts,333333,false);}av_packet_unref(packet);break;}
            else read();
        }
        av_packet_unref(packet);
    }
    for(int i=0;ok&&!sawDepthError&&!sawDecodeError&&i<10;++i)read();
    std::sort(inputs.begin(),inputs.end());
    for(const auto pts:outputs)if(!std::binary_search(inputs.begin(),inputs.end(),pts))ok=false;
    const auto metrics=capture.metrics();
    ok=ok&&(expectDecodeError?(sawDecodeError&&outputs.empty()):expectDepthError?(sawDepthError&&outputs.empty()):
        (!outputs.empty()&&sawOpen&&(!expectHdr||(sawHdr&&sawDetail))&&(!discontinuity||sawDiscontinuity)&&(!burst||metrics.dropped>0)&&
        (!burst||codec==source::CaptureCodec::Mjpeg||sawRecoveryKey)&&(!dependentRecovery||(metrics.dropped>0&&sawRecoveryKey))));
    const auto stopStart=std::chrono::steady_clock::now();capture.close();capture.close();
    pipeline::FramePacket afterStop;const AVFrame* afterFrame=nullptr;
    ok=ok&&capture.tryRead(afterStop,&afterFrame)==source::SourceReadStatus::Error&&afterFrame==nullptr&&
        std::chrono::steady_clock::now()-stopStart<std::chrono::seconds(5);
    std::cout<<"MF compressed injection packets="<<inputs.size()<<" frames="<<outputs.size()<<" open="<<sawOpen
             <<" hdr="<<sawHdr<<" tenBitDetail="<<sawDetail<<" discontinuity="<<sawDiscontinuity<<" recoveryKey="<<sawRecoveryKey<<" depthError="<<sawDepthError<<" decodeError="<<sawDecodeError<<" dropped="<<metrics.dropped<<" status="<<(ok?"PASS":"FAIL")<<'\n';
    av_packet_free(&packet);avformat_close_input(&file);return ok?0:1;
}
