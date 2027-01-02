#ifndef RUNNER_CRASH_NOTE_H_
#define RUNNER_CRASH_NOTE_H_

// Writes down where the app was when it crashes, in a file that it reads when it
// is started again. The other side is in lib/app/past_run.dart.
//
// Only crashes outside of Dart get here. Windows still does what it does with
// every program that crashes.
void NoteCrashes();

#endif  // RUNNER_CRASH_NOTE_H_
