// Test host for the real Windows ShareTarget route. Build in an MSVC developer shell:
// cl /std:c++20 /EHsc /DUNICODE /D_UNICODE share-source.cpp windowsapp.lib user32.lib
#include <windows.h>
#include <shobjidl_core.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.ApplicationModel.DataTransfer.h>
#include <winrt/Windows.Storage.h>
using namespace winrt;
using namespace Windows::ApplicationModel::DataTransfer;
using namespace Windows::Storage;
int WINAPI wWinMain(HINSTANCE instance,HINSTANCE,PWSTR path,int) {
    init_apartment(apartment_type::single_threaded);
    WNDCLASSW type{};type.lpfnWndProc=[](HWND hwnd,UINT message,WPARAM wp,LPARAM lp)->LRESULT{if(message==WM_DESTROY){PostQuitMessage(0);return 0;}return DefWindowProcW(hwnd,message,wp,lp);};
    type.hInstance=instance;type.lpszClassName=L"SefirahShareTestSource";RegisterClassW(&type);
    HWND window=CreateWindowW(type.lpszClassName,L"Sefirah system share test source",WS_OVERLAPPEDWINDOW,CW_USEDEFAULT,CW_USEDEFAULT,500,200,nullptr,nullptr,instance,nullptr);
    ShowWindow(window,SW_SHOW);
    auto interop=get_activation_factory<DataTransferManager,IDataTransferManagerInterop>();
    DataTransferManager manager{nullptr};check_hresult(interop->GetForWindow(window,guid_of<DataTransferManager>(),put_abi(manager)));
    hstring filePath(path);
    manager.DataRequested([filePath](DataTransferManager const&,DataRequestedEventArgs const& args)->fire_and_forget{
        auto request=args.Request();auto deferral=request.GetDeferral();
        try{request.Data().Properties().Title(L"Sefirah system ShareTarget acceptance");
            auto file=co_await StorageFile::GetFileFromPathAsync(filePath);
            auto files=single_threaded_vector<IStorageItem>();files.Append(file);request.Data().SetStorageItems(files);
        }catch(hresult_error const& error){request.FailWithDisplayText(error.message());}
        deferral.Complete();
    });
    check_hresult(interop->ShowShareUIForWindow(window));
    MSG message;while(GetMessageW(&message,nullptr,0,0)>0){TranslateMessage(&message);DispatchMessageW(&message);}return 0;
}
