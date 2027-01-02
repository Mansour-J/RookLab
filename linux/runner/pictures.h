#ifndef RUNNER_PICTURES_H_
#define RUNNER_PICTURES_H_

#include <flutter_linux/flutter_linux.h>

// Lets the app have pictures from the clipboard, and files that somebody drops
// on |view|. The other side is in lib/pictures/picture_channel.dart.
void pictures_listen(FlView* view);

#endif  // RUNNER_PICTURES_H_
