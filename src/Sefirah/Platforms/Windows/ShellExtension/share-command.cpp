// Native Explorer command: opening a context menu must not start the .NET application.
#include <windows.h>
#include <shobjidl.h>
#include <shlobj.h>
#include <shlwapi.h>
#include <appmodel.h>
#include <wrl.h>
#include <string>
#include <vector>
#include <atomic>
using Microsoft::WRL::ComPtr;
static HMODULE module;
static std::atomic<long> objects{0};
static const CLSID ShareClsid = {0x4d70a2ae,0x01d3,0x4c2a,{0xb3,0xd6,0xb3,0xd7,0x2f,0x6d,0x59,0xda}};
static std::wstring StatePath() {
    UINT32 length=0;
    if (GetCurrentPackageFamilyName(&length,nullptr)!=ERROR_INSUFFICIENT_BUFFER) return {};
    std::vector<wchar_t> family(length);
    if (GetCurrentPackageFamilyName(&length,family.data())!=ERROR_SUCCESS) return {};
    PWSTR local=nullptr;
    if (FAILED(SHGetKnownFolderPath(FOLDERID_LocalAppData,KF_FLAG_DEFAULT,nullptr,&local))) return {};
    std::wstring path=std::wstring(local)+L"\\Packages\\"+family.data()+L"\\LocalState";
    CoTaskMemFree(local); return path;
}
class ShareCommand final : public IExplorerCommand {
    std::atomic<ULONG> refs{1};
public:
    ShareCommand(){++objects;} ~ShareCommand(){--objects;}
    IFACEMETHODIMP QueryInterface(REFIID id,void** result) override {
        if(!result)return E_POINTER; *result=nullptr;
        if(id==IID_IUnknown||id==__uuidof(IExplorerCommand)){*result=static_cast<IExplorerCommand*>(this);AddRef();return S_OK;}return E_NOINTERFACE;
    }
    IFACEMETHODIMP_(ULONG) AddRef() override{return ++refs;}
    IFACEMETHODIMP_(ULONG) Release() override{ULONG value=--refs;if(!value)delete this;return value;}
    IFACEMETHODIMP GetTitle(IShellItemArray*,PWSTR* title) override {
        wchar_t locale[LOCALE_NAME_MAX_LENGTH]{};GetUserDefaultLocaleName(locale,LOCALE_NAME_MAX_LENGTH);
        return SHStrDupW(wcsncmp(locale,L"zh",2)==0?L"\u901a\u8fc7 Sefirah \u5206\u4eab":L"Share with Sefirah",title);
    }
    IFACEMETHODIMP GetIcon(IShellItemArray*,PWSTR* icon) override {
        wchar_t path[32768]{};GetModuleFileNameW(module,path,32768);
        std::wstring folder(path);folder.resize(folder.find_last_of(L'\\'));
        return SHStrDupW((folder+L"\\Assets\\Icons\\SefirahDark.ico").c_str(),icon);
    }
    IFACEMETHODIMP GetToolTip(IShellItemArray*,PWSTR* tip) override{*tip=nullptr;return E_NOTIMPL;}
    IFACEMETHODIMP GetCanonicalName(GUID* id) override{*id=ShareClsid;return S_OK;}
    IFACEMETHODIMP GetState(IShellItemArray* items,BOOL,EXPCMDSTATE* state) override {
        *state=ECS_HIDDEN;
        auto folder=StatePath();
        if(folder.empty()||GetFileAttributesW((folder+L"\\WindowsShareMenu.disabled").c_str())!=INVALID_FILE_ATTRIBUTES)return S_OK;
        DWORD count=0;if(!items||FAILED(items->GetCount(&count))||!count||count>1000)return S_OK;
        for(DWORD i=0;i<count;++i){ComPtr<IShellItem> item;SFGAOF attrs=0;
            if(FAILED(items->GetItemAt(i,&item))||FAILED(item->GetAttributes(SFGAO_FILESYSTEM|SFGAO_FOLDER|SFGAO_STREAM,&attrs))||!(attrs&SFGAO_FILESYSTEM)||((attrs&SFGAO_FOLDER)&&!(attrs&SFGAO_STREAM)))return S_OK;
        }
        *state=ECS_ENABLED;return S_OK;
    }
    IFACEMETHODIMP Invoke(IShellItemArray* items,IBindCtx*) override {
        EXPCMDSTATE state;GetState(items,TRUE,&state);if(state!=ECS_ENABLED)return E_ACCESSDENIED;
        DWORD count=0;items->GetCount(&count);std::wstring data;
        for(DWORD i=0;i<count;++i){ComPtr<IShellItem> item;PWSTR path=nullptr;
            HRESULT hr=items->GetItemAt(i,&item);if(FAILED(hr))return hr;
            hr=item->GetDisplayName(SIGDN_FILESYSPATH,&path);if(FAILED(hr))return hr;
            data+=path;data.push_back(L'\0');CoTaskMemFree(path);
        }
        if(data.size()*sizeof(wchar_t)>4*1024*1024)return E_INVALIDARG;
        auto folder=StatePath()+L"\\ShareRequests";CreateDirectoryW(folder.c_str(),nullptr);
        // Remove only stale requests from this inbox (e.g. a failed system activation).
        WIN32_FIND_DATAW found{};HANDLE search=FindFirstFileW((folder+L"\\*.share").c_str(),&found);
        if(search!=INVALID_HANDLE_VALUE){FILETIME now;GetSystemTimeAsFileTime(&now);ULARGE_INTEGER n{},t{};n.LowPart=now.dwLowDateTime;n.HighPart=now.dwHighDateTime;
            do{t.LowPart=found.ftLastWriteTime.dwLowDateTime;t.HighPart=found.ftLastWriteTime.dwHighDateTime;if(n.QuadPart>t.QuadPart+6000000000ULL)DeleteFileW((folder+L"\\"+found.cFileName).c_str());}while(FindNextFileW(search,&found));FindClose(search);}
        GUID id;HRESULT hr=CoCreateGuid(&id);if(FAILED(hr))return hr;
        wchar_t guid[40];StringFromGUID2(id,guid,40);std::wstring token(guid+1,36);
        auto destination=folder+L"\\"+token+L".share";auto temporary=destination+L".tmp";
        HANDLE file=CreateFileW(temporary.c_str(),GENERIC_WRITE,0,nullptr,CREATE_NEW,FILE_ATTRIBUTE_NORMAL,nullptr);
        if(file==INVALID_HANDLE_VALUE)return HRESULT_FROM_WIN32(GetLastError());
        DWORD written=0;BOOL ok=WriteFile(file,data.data(),static_cast<DWORD>(data.size()*sizeof(wchar_t)),&written,nullptr);CloseHandle(file);
        if(!ok||written!=data.size()*sizeof(wchar_t)){DeleteFileW(temporary.c_str());return E_FAIL;}
        if(!MoveFileW(temporary.c_str(),destination.c_str())){auto error=GetLastError();DeleteFileW(temporary.c_str());return HRESULT_FROM_WIN32(error);}
        auto uri=L"sefirah://share/"+token;
        SHELLEXECUTEINFOW launch{sizeof(launch)};launch.fMask=SEE_MASK_FLAG_NO_UI;launch.lpVerb=L"open";launch.lpFile=uri.c_str();launch.nShow=SW_SHOWNORMAL;
        if(!ShellExecuteExW(&launch)){auto error=GetLastError();DeleteFileW(destination.c_str());return HRESULT_FROM_WIN32(error);}return S_OK;
    }
    IFACEMETHODIMP GetFlags(EXPCMDFLAGS* flags) override{*flags=ECF_DEFAULT;return S_OK;}
    IFACEMETHODIMP EnumSubCommands(IEnumExplorerCommand** commands) override{*commands=nullptr;return E_NOTIMPL;}
};
class Factory final : public IClassFactory {
    std::atomic<ULONG> refs{1};
public:
    Factory(){++objects;}~Factory(){--objects;}
    IFACEMETHODIMP QueryInterface(REFIID id,void** result) override{if(!result)return E_POINTER;*result=nullptr;if(id==IID_IUnknown||id==IID_IClassFactory){*result=static_cast<IClassFactory*>(this);AddRef();return S_OK;}return E_NOINTERFACE;}
    IFACEMETHODIMP_(ULONG) AddRef() override{return ++refs;}
    IFACEMETHODIMP_(ULONG) Release() override{ULONG value=--refs;if(!value)delete this;return value;}
    IFACEMETHODIMP CreateInstance(IUnknown* outer,REFIID id,void** result) override{if(outer)return CLASS_E_NOAGGREGATION;auto command=new(std::nothrow) ShareCommand();if(!command)return E_OUTOFMEMORY;auto hr=command->QueryInterface(id,result);command->Release();return hr;}
    IFACEMETHODIMP LockServer(BOOL lock) override{if(lock)++objects;else --objects;return S_OK;}
};
extern "C" HRESULT __stdcall DllGetClassObject(REFCLSID clsid,REFIID id,void** result){if(clsid!=ShareClsid)return CLASS_E_CLASSNOTAVAILABLE;auto factory=new(std::nothrow) Factory();if(!factory)return E_OUTOFMEMORY;auto hr=factory->QueryInterface(id,result);factory->Release();return hr;}
extern "C" HRESULT __stdcall DllCanUnloadNow(){return objects==0?S_OK:S_FALSE;}
BOOL WINAPI DllMain(HINSTANCE instance,DWORD reason,LPVOID){if(reason==DLL_PROCESS_ATTACH){module=instance;DisableThreadLibraryCalls(instance);}return TRUE;}
