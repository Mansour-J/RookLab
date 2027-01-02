#ifndef RUNNER_PICTURES_H_
#define RUNNER_PICTURES_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

// Needs what is in windows.h.
#include <shellapi.h>

#include <memory>

// Pictures from the clipboard, from the screens, and files that somebody drops
// on the window. The other side is in lib/pictures/picture_channel.dart.
class Pictures {
 public:
  // The |window| is that of the app.
  Pictures(flutter::BinaryMessenger* messenger, HWND window);
  ~Pictures();

  // Takes the first of the files that were dropped on the window.
  void OnDrop(HDROP drop);

 private:
  HWND window_;

  // The path of a file that nobody has asked for yet, or null.
  flutter::EncodableValue waiting_;

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
};

#endif  // RUNNER_PICTURES_H_
