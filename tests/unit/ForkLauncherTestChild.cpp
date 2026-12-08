#include <windows.h>
#include <shellapi.h>
#include <fstream>
#include <string>
int wmain(int argc, wchar_t** argv) {
    wchar_t path[32768]{};
    GetModuleFileNameW(nullptr,path,32768);
    wchar_t output[32768]{};
    GetEnvironmentVariableW(L"FORK_TEST_CHILD_LOG",output,32768);
    std::wofstream f{output};
    f << path << L'\n';
    for (int i=1;i<argc;++i) f << argv[i] << L'\n';
    f.close();
    wchar_t code[16]{};
    GetEnvironmentVariableW(L"FORK_TEST_EXIT",code,16);
    return _wtoi(code);
}
