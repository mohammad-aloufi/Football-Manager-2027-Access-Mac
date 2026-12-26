#!/bin/bash
# Builds and runs the tests of getting a Mac ready and starting the game: tests/mac/setup.sh [words of a test name]
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd -P)"; mac="$here/../../mac"; out="$(mktemp -d)"; trap 'rm -rf "$out"' EXIT
# The pretend game writes down how it was started, then waits until it is told to end.
cat > "$out/game.c" <<'C'
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
extern char **environ;
int main(int n, char **a) {
  char told[4096]; const char *mark = getenv("PRETEND"); snprintf(told, sizeof told, "%s/started", mark); FILE *f = fopen(told, "w"); char here[4096]; fprintf(f, "folder=%s\n", getcwd(here, sizeof here));
  for (int i = 0; i < n; i++) fprintf(f, "word=%s\n", a[i]);
  for (char **e = environ; *e; e++) fprintf(f, "%s\n", *e);
  fclose(f); snprintf(told, sizeof told, "%s/ends-early", mark); if (!access(told, F_OK)) return 3;
  snprintf(told, sizeof told, "%s/end", mark); for (int i = 0; i < 1500 && access(told, F_OK); i++) usleep(20000);
  return 0;
}
C
clang -arch arm64 "$out/game.c" -o "$out/game"; echo 'int nothing;' > "$out/lib.c"; clang -arch arm64 -dynamiclib "$out/lib.c" -o "$out/library"
swiftc -parse-as-library -suppress-warnings -target arm64-apple-macos15 "$mac/Setup.swift" "$here/setuptests.swift" -o "$out/setup"
PRETEND_PARTS="$out" PRETEND_RULES="$mac/launcher.plist" "$out/setup" "$@"
