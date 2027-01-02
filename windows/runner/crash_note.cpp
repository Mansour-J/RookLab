#include "crash_note.h"

#include <windows.h>

#include <cstdio>
#include <cstring>
#include <cwchar>

namespace {

// Nobody knows what still works during a crash, so everything that can be there
// before is.
wchar_t path[MAX_PATH + 32];
char note[8192];
LPTOP_LEVEL_EXCEPTION_FILTER before = nullptr;

// Adds the library that has this address, and where in it that is. Returns
// whether there is one.
bool AddPlace(DWORD64 address) {
  HMODULE library = nullptr;
  if (!::GetModuleHandleExW(
          GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS |
              GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
          reinterpret_cast<LPCWSTR>(address), &library)) {
    return false;
  }
  wchar_t file[MAX_PATH];
  const DWORD length = ::GetModuleFileNameW(library, file, MAX_PATH);
  if (length == 0 || length == MAX_PATH) {
    return false;
  }
  // Not the folder, which can have the name of the user in it.
  const wchar_t *slash = wcsrchr(file, L'\\');
  const size_t used = strlen(note);
  _snprintf_s(note + used, sizeof(note) - used, _TRUNCATE, "%ls %llx\n",
              slash ? slash + 1 : file,
              address - reinterpret_cast<DWORD64>(library));
  return true;
}

void Write() {
  const HANDLE file =
      ::CreateFileW(path, GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS,
                    FILE_ATTRIBUTE_NORMAL, nullptr);
  if (file == INVALID_HANDLE_VALUE) {
    return;
  }
  DWORD written = 0;
  ::WriteFile(file, note, static_cast<DWORD>(strlen(note)), &written, nullptr);
  ::CloseHandle(file);
}

LONG WINAPI OnCrash(EXCEPTION_POINTERS *crash) {
  const EXCEPTION_RECORD *what = crash->ExceptionRecord;
  _snprintf_s(note, sizeof(note), _TRUNCATE, "%08lx\n", what->ExceptionCode);
  const DWORD64 address = reinterpret_cast<DWORD64>(what->ExceptionAddress);
  AddPlace(address);
  // What follows can go wrong too, and this much is known already.
  Write();
#ifdef _M_X64
  // After a stack overflow, there is no room for it.
  if (what->ExceptionCode != EXCEPTION_STACK_OVERFLOW) {
    CONTEXT context = *crash->ContextRecord;
    for (int i = 0; i < 30; i++) {
      DWORD64 base = 0;
      const auto function =
          ::RtlLookupFunctionEntry(context.Rip, &base, nullptr);
      if (function) {
        void *data = nullptr;
        DWORD64 frame = 0;
        ::RtlVirtualUnwind(UNW_FLAG_NHANDLER, base, context.Rip, function,
                           &context, &data, &frame, nullptr);
      } else {
        // It calls nothing, so the address to go back to is at the top.
        context.Rip = *reinterpret_cast<DWORD64 *>(context.Rsp);
        context.Rsp += sizeof(DWORD64);
      }
      // The code from Dart is in no library, and nobody can look beyond it.
      if (context.Rip == 0 || !AddPlace(context.Rip)) {
        break;
      }
    }
    Write();
  }
#endif
  return before ? before(crash) : EXCEPTION_CONTINUE_SEARCH;
}

}  // namespace

void NoteCrashes() {
  const DWORD length = ::GetTempPathW(MAX_PATH, path);
  if (length == 0 || length > MAX_PATH) {
    return;
  }
  wcscat_s(path, L"rooklab-crash.txt");
  before = ::SetUnhandledExceptionFilter(OnCrash);
}
