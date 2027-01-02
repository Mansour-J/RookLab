#include "pictures.h"

#include <dwmapi.h>
#include <flutter/standard_method_codec.h>

#include <cstring>
#include <optional>
#include <string>
#include <vector>

#include "utils.h"

namespace {

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;
using Bytes = std::vector<uint8_t>;

// The name under which browsers and other programs put a PNG on the clipboard.
UINT PngFormat() { return RegisterClipboardFormatW(L"PNG"); }

// The clipboard, for as long as this exists. Only one program at a time can
// have it.
class Clipboard {
 public:
  explicit Clipboard(HWND owner) {
    for (int i = 0; i < 5 && !is_open_; i++) {
      if (i > 0) Sleep(10);
      is_open_ = OpenClipboard(owner);
    }
  }
  ~Clipboard() {
    if (is_open_) CloseClipboard();
  }
  Clipboard(const Clipboard&) = delete;
  Clipboard& operator=(const Clipboard&) = delete;

  bool is_open() const { return is_open_; }

  std::optional<Bytes> Read(UINT format) const {
    HANDLE handle = GetClipboardData(format);
    if (!handle) return std::nullopt;
    const auto* data = static_cast<const uint8_t*>(GlobalLock(handle));
    if (!data) return std::nullopt;
    Bytes bytes(data, data + GlobalSize(handle));
    GlobalUnlock(handle);
    return bytes;
  }

  bool Write(UINT format, const Bytes& bytes) const {
    HGLOBAL handle = GlobalAlloc(GMEM_MOVEABLE, bytes.size());
    if (!handle) return false;
    std::memcpy(GlobalLock(handle), bytes.data(), bytes.size());
    GlobalUnlock(handle);
    // From then on it belongs to Windows.
    if (SetClipboardData(format, handle)) return true;
    GlobalFree(handle);
    return false;
  }

 private:
  bool is_open_ = false;
};

// The path of the first of some files, or null.
EncodableValue FirstFile(HDROP files) {
  const UINT length = DragQueryFileW(files, 0, nullptr, 0);
  if (length == 0) return EncodableValue();
  std::wstring path(length + 1, L'\0');
  DragQueryFileW(files, 0, path.data(), length + 1);
  const std::string name = Utf8FromUtf16(path.c_str());
  return name.empty() ? EncodableValue()
                      : EncodableValue(EncodableMap{{"path", name}});
}

// A picture as it is on the clipboard, which is a BMP file without its first
// header.
std::optional<Bytes> ToBmp(const Bytes& dib) {
  if (dib.size() < sizeof(BITMAPINFOHEADER)) return std::nullopt;
  BITMAPINFOHEADER header;
  std::memcpy(&header, dib.data(), sizeof(header));
  size_t colors = header.biClrUsed;
  if (colors == 0 && header.biBitCount <= 8) {
    colors = size_t{1} << header.biBitCount;
  }
  // The newer headers have room for the masks.
  const size_t masks = header.biSize == sizeof(BITMAPINFOHEADER) &&
                               header.biCompression == BI_BITFIELDS
                           ? 3 * sizeof(DWORD)
                           : 0;
  const size_t pixels = header.biSize + masks + colors * sizeof(RGBQUAD);
  if (pixels > dib.size()) return std::nullopt;

  BITMAPFILEHEADER file = {};
  file.bfType = 0x4d42;  // BM
  file.bfOffBits = static_cast<DWORD>(sizeof(file) + pixels);
  file.bfSize = static_cast<DWORD>(sizeof(file) + dib.size());
  Bytes bytes(file.bfSize);
  std::memcpy(bytes.data(), &file, sizeof(file));
  std::memcpy(bytes.data() + sizeof(file), dib.data(), dib.size());
  return bytes;
}

// The picture on the clipboard: its content, or the path of its file. Null if
// there is none.
EncodableValue Paste(HWND window) {
  const Clipboard clipboard(window);
  if (!clipboard.is_open()) return EncodableValue();
  auto picture = clipboard.Read(PngFormat());
  if (!picture) {
    if (const auto dib = clipboard.Read(CF_DIB)) picture = ToBmp(*dib);
  }
  if (picture) {
    return EncodableValue(EncodableMap{{"bytes", std::move(*picture)}});
  }
  // A file that was copied in the Explorer.
  const auto files = static_cast<HDROP>(GetClipboardData(CF_HDROP));
  return files ? FirstFile(files) : EncodableValue();
}

// Puts a picture on the clipboard: as a PNG, and as the |pixels| that every
// program understands. Those are red, green, blue and opacity, from the top.
bool Copy(HWND window, const Bytes& png, const Bytes& pixels, int width) {
  const size_t row = static_cast<size_t>(width) * 4;
  const size_t height = pixels.size() / row;
  BITMAPINFOHEADER header = {};
  header.biSize = sizeof(header);
  header.biWidth = width;
  header.biHeight = static_cast<LONG>(height);
  header.biPlanes = 1;
  header.biBitCount = 32;
  header.biCompression = BI_RGB;
  header.biSizeImage = static_cast<DWORD>(pixels.size());
  Bytes dib(sizeof(header) + pixels.size());
  std::memcpy(dib.data(), &header, sizeof(header));
  for (size_t y = 0; y < height; y++) {
    // It begins at the bottom.
    const uint8_t* from = pixels.data() + (height - 1 - y) * row;
    uint8_t* to = dib.data() + sizeof(header) + y * row;
    for (size_t x = 0; x < row; x += 4) {
      to[x] = from[x + 2];
      to[x + 1] = from[x + 1];
      to[x + 2] = from[x];
      to[x + 3] = 255;
    }
  }

  const Clipboard clipboard(window);
  if (!clipboard.is_open() || !EmptyClipboard()) return false;
  const bool has_png = clipboard.Write(PngFormat(), png);
  return clipboard.Write(CF_DIB, dib) || has_png;
}

BOOL CALLBACK AddMonitor(HMONITOR, HDC, LPRECT place, LPARAM places) {
  reinterpret_cast<std::vector<RECT>*>(places)->push_back(*place);
  return TRUE;
}

// What is on one screen: blue, green, red and opacity of each pixel.
std::optional<EncodableValue> CaptureScreen(HDC screen, const RECT& place) {
  const int width = place.right - place.left;
  const int height = place.bottom - place.top;
  BITMAPINFO info = {};
  info.bmiHeader.biSize = sizeof(info.bmiHeader);
  info.bmiHeader.biWidth = width;
  info.bmiHeader.biHeight = -height;  // From the top.
  info.bmiHeader.biPlanes = 1;
  info.bmiHeader.biBitCount = 32;
  info.bmiHeader.biCompression = BI_RGB;
  void* data = nullptr;
  HBITMAP bitmap =
      CreateDIBSection(screen, &info, DIB_RGB_COLORS, &data, nullptr, 0);
  if (!bitmap) return std::nullopt;
  HDC memory = CreateCompatibleDC(screen);
  HGDIOBJ before = SelectObject(memory, bitmap);
  const bool is_done = BitBlt(memory, 0, 0, width, height, screen, place.left,
                              place.top, SRCCOPY);
  GdiFlush();
  std::optional<EncodableValue> result;
  if (is_done) {
    const auto* first = static_cast<const uint8_t*>(data);
    Bytes pixels(first, first + static_cast<size_t>(width) * height * 4);
    for (size_t i = 3; i < pixels.size(); i += 4) pixels[i] = 255;
    result = EncodableValue(EncodableMap{
        {"width", width}, {"height", height}, {"pixels", std::move(pixels)}});
  }
  SelectObject(memory, before);
  DeleteDC(memory);
  DeleteObject(bitmap);
  return result;
}

// What is on all screens, without the |window| of this app: what is behind it
// is there instead.
EncodableValue CaptureScreens(HWND window) {
  // Nobody sees this. Before Windows 10 2004 it is not possible, so the window
  // has to go away for a moment.
  const bool is_left_out =
      SetWindowDisplayAffinity(window, WDA_EXCLUDEFROMCAPTURE);
  if (is_left_out) {
    // The next pictures of the screen are made without it.
    DwmFlush();
    DwmFlush();
  } else {
    ShowWindow(window, SW_HIDE);
    Sleep(300);
  }

  std::vector<RECT> places;
  EnumDisplayMonitors(nullptr, nullptr, AddMonitor,
                      reinterpret_cast<LPARAM>(&places));
  EncodableList screens;
  HDC screen = GetDC(nullptr);
  for (const RECT& place : places) {
    if (auto picture = CaptureScreen(screen, place)) {
      screens.push_back(std::move(*picture));
    }
  }
  ReleaseDC(nullptr, screen);

  if (is_left_out) {
    SetWindowDisplayAffinity(window, WDA_NONE);
  } else {
    ShowWindow(window, SW_SHOW);
    SetForegroundWindow(window);
  }
  return EncodableValue(std::move(screens));
}

}  // namespace

Pictures::Pictures(flutter::BinaryMessenger* messenger, HWND window)
    : window_(window),
      channel_(std::make_unique<flutter::MethodChannel<EncodableValue>>(
          messenger, "app.rooklab/pictures",
          &flutter::StandardMethodCodec::GetInstance())) {
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    const std::string& method = call.method_name();
    if (method == "paste") {
      result->Success(Paste(window_));
    } else if (method == "copy") {
      const auto& arguments = std::get<EncodableMap>(*call.arguments());
      const bool is_done =
          Copy(window_, std::get<Bytes>(arguments.at(EncodableValue("png"))),
               std::get<Bytes>(arguments.at(EncodableValue("pixels"))),
               std::get<int>(arguments.at(EncodableValue("width"))));
      result->Success(EncodableValue(is_done));
    } else if (method == "screens") {
      result->Success(CaptureScreens(window_));
    } else if (method == "take") {
      result->Success(waiting_);
      waiting_ = EncodableValue();
    } else {
      result->NotImplemented();
    }
  });
  DragAcceptFiles(window_, TRUE);
}

Pictures::~Pictures() { DragAcceptFiles(window_, FALSE); }

void Pictures::OnDrop(HDROP drop) {
  EncodableValue file = FirstFile(drop);
  DragFinish(drop);
  if (file.IsNull()) return;
  waiting_ = std::move(file);
  channel_->InvokeMethod("arrive", nullptr);
}
