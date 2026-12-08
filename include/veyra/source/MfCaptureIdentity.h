#pragma once
#include <string_view>
#include <optional>
#include <cstddef>
#include <windows.h>

namespace veyra::source {
inline bool mfIdentityTextEqual(std::wstring_view a,std::wstring_view b) {
    return !a.empty()&&!b.empty()&&CompareStringOrdinal(a.data(),int(a.size()),b.data(),int(b.size()),TRUE)==CSTR_EQUAL;
}
inline std::wstring_view mfDeviceInterface(std::wstring_view path) {
    constexpr std::wstring_view prefix=L"@device:pnp:";
    constexpr std::wstring_view suffix=L"\\global";
    if(path.size()>=prefix.size()&&mfIdentityTextEqual(path.substr(0,prefix.size()),prefix))path.remove_prefix(prefix.size());
    if(path.size()>=suffix.size()&&mfIdentityTextEqual(path.substr(path.size()-suffix.size()),suffix))path.remove_suffix(suffix.size());
    return path;
}
inline bool sameMfDeviceInterface(std::wstring_view a,std::wstring_view b) {
    return mfIdentityTextEqual(mfDeviceInterface(a),mfDeviceInterface(b));
}
// Only strip the final interface-class GUID for known hardware device paths.
// Preserve the complete PnP instance, including USB interface number and
// location/serial. A caller must still reject multiple matches.
inline std::wstring_view mfHardwareInstance(std::wstring_view path) {
    path=mfDeviceInterface(path);
    constexpr std::wstring_view usb=L"\\\\?\\usb#",pci=L"\\\\?\\pci#";
    if(!((path.size()>=usb.size()&&mfIdentityTextEqual(path.substr(0,usb.size()),usb))||
         (path.size()>=pci.size()&&mfIdentityTextEqual(path.substr(0,pci.size()),pci))))return {};
    const auto guid=path.rfind(L"#{");
    if(guid==std::wstring_view::npos||path.back()!=L'}'||guid+39!=path.size())return {};
    for(size_t i=0;i<36;++i){
        const wchar_t c=path[guid+2+i];
        if(i==8||i==13||i==18||i==23){if(c!=L'-')return {};}
        else if(!((c>=L'0'&&c<=L'9')||(c>=L'a'&&c<=L'f')||(c>=L'A'&&c<=L'F')))return {};
    }
    return path.substr(0,guid);
}
struct MfIdentityMatches {
    size_t exact=0,instance=0,exactIndex=0,instanceIndex=0;
    void add(std::wstring_view requested,std::wstring_view candidate,size_t index) {
        if(sameMfDeviceInterface(requested,candidate)){++exact;exactIndex=index;return;}
        if(mfIdentityTextEqual(mfHardwareInstance(requested),mfHardwareInstance(candidate))){++instance;instanceIndex=index;}
    }
    std::optional<size_t> selected() const {
        if(exact)return exact==1?std::optional<size_t>{exactIndex}:std::nullopt;
        return instance==1?std::optional<size_t>{instanceIndex}:std::nullopt;
    }
};
}
