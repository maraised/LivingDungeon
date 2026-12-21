#!/usr/bin/env bash
# Rebuilds the NetHack 3.6.7 engine that runs inside the game:
#
#   game/nethack/bin/libnhhost.linux.so    GDExtension NHHost + NetHack, Linux x86_64
#   game/nethack/bin/libnhhost.android.so  same for Android arm64-v8a (needs the NDK)
#   game/nethack/data/nhdat.txt            all dungeon levels, compiled data archive
#   game/nethack/data/sysconf.txt          NetHack system configuration
#
# Steps:
#   1. download NetHack 3.6.7 source (cached in the work directory)
#   2. extract a fresh copy and run sys/unix/setup.sh (hints/linux)
#   3. copy our overlay (nethack/overlay) over it:
#        include/unixconf.h      TERMINFO off (we use our own tiny termcap backend)
#        sys/unix/unixmain.c     main() renamed to nh_main()
#        sys/share/unixtty.c     no <curses.h> dependency
#        src/allmain.c           calls nh_sonde() before every command
#        src/nh_sonde.c          writes the probe file (level map, hero, monsters...)
#        win/tty/nh_termcap.c    tgetent/tgetstr/tgoto/tputs ... without ncurses
#   4. build the NetHack host tools (makedefs, lev_comp, dgn_comp, dlb), generate
#      the headers, the level files and the dlb archive dat/nhdat
#   5. compile NetHack + nethack/port/nh_host.c (the GDExtension) for Linux and
#      Android and link the shared libraries
#
# Requirements: bash, gcc, make, ar, tar, curl (or wget), bison ("bison -y")
#   or yacc, flex or lex. Android: Android NDK r27c; set ANDROID_NDK to its
#   folder or pass --download-ndk (fetches it into the work directory).
#   On Debian/Ubuntu: sudo apt install gcc make bison flex curl
#
# Usage:
#   tools/build_nethack.sh [all|linux|android] [--download-ndk] [--keep-tree]
#   NH_WORK=/tmp/nhwork-build tools/build_nethack.sh linux
#
# The built .so files use fork() + a pseudo terminal to run NetHack in-process
# (no exec), which keeps the same code working on Android.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="${NH_WORK:-/tmp/nhwork-build}"
VERSION="3.6.7"
URL="https://www.nethack.org/download/3.6.7/nethack-367-src.tgz"
TARBALL="nethack-367-src.tgz"
NDK_VERSION="r27c"
NDK_URL="https://dl.google.com/android/repository/android-ndk-${NDK_VERSION}-linux.zip"
API_LEVEL=24
JOBS="$(nproc 2>/dev/null || echo 4)"

TARGET="all"
DOWNLOAD_NDK=0
KEEP_TREE=0
for arg in "$@"; do
  case "$arg" in
    all|linux|android) TARGET="$arg" ;;
    --download-ndk) DOWNLOAD_NDK=1 ;;
    --keep-tree) KEEP_TREE=1 ;;
    -h|--help) sed -n '2,40p' "$0"; exit 0 ;;
    *) echo "unknown argument: $arg (use all, linux or android)" >&2; exit 2 ;;
  esac
done

die() { echo "build_nethack: $*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "missing tool '$1'"; }

need gcc
need make
need ar
need tar
[ "$TARGET" = "linux" ] || need gcc

# --- host parser tools
if command -v bison >/dev/null 2>&1; then YACC_CMD="bison -y"
elif command -v yacc >/dev/null 2>&1; then YACC_CMD="yacc"
else die "bison or yacc is required (sudo apt install bison)"; fi
if command -v flex >/dev/null 2>&1; then LEX_CMD="flex"
elif command -v lex >/dev/null 2>&1; then LEX_CMD="lex"
else die "flex or lex is required (sudo apt install flex)"; fi

# The 108 NetHack sources from src/Makefile HACKCSRC plus the extra Unix / tty
# pieces the tty port needs (in the same order as the Makefile lists them).
CORE_SRCS="allmain.c alloc.c apply.c artifact.c attrib.c ball.c bones.c botl.c cmd.c dbridge.c decl.c detect.c dig.c display.c dlb.c do.c do_name.c do_wear.c dog.c dogmove.c dokick.c dothrow.c drawing.c dungeon.c eat.c end.c engrave.c exper.c explode.c extralev.c files.c fountain.c hack.c hacklib.c invent.c isaac64.c light.c lock.c mail.c makemon.c mapglyph.c mcastu.c mhitm.c mhitu.c minion.c mklev.c mkmap.c mkmaze.c mkobj.c mkroom.c mon.c mondata.c monmove.c monst.c mplayer.c mthrowu.c muse.c music.c o_init.c objects.c objnam.c options.c pager.c pickup.c pline.c polyself.c potion.c pray.c priest.c quest.c questpgr.c read.c rect.c region.c restore.c rip.c rnd.c role.c rumors.c save.c shk.c shknam.c sit.c sounds.c sp_lev.c spell.c steal.c steed.c sys.c teleport.c timeout.c topten.c track.c trap.c u_init.c uhitm.c vault.c version.c vision.c weapon.c were.c wield.c windows.c wizard.c worm.c worn.c write.c zap.c"
EXTRA_SRCS="src/vis_tab.c src/nh_sonde.c sys/share/ioctl.c sys/share/unixtty.c sys/share/posixregex.c sys/unix/unixmain.c sys/unix/unixunix.c sys/unix/unixres.c win/tty/getline.c win/tty/termcap.c win/tty/topl.c win/tty/wintty.c win/tty/nh_termcap.c"

mkdir -p "$WORK"

# --- 1. NetHack source tarball
if [ ! -f "$WORK/$TARBALL" ]; then
  echo "== downloading NetHack $VERSION source"
  if command -v curl >/dev/null 2>&1; then
    curl -fL -o "$WORK/$TARBALL.part" "$URL" || die "download failed: $URL"
  elif command -v wget >/dev/null 2>&1; then
    wget -O "$WORK/$TARBALL.part" "$URL" || die "download failed: $URL"
  else
    die "curl or wget is required to download NetHack $VERSION"
  fi
  mv "$WORK/$TARBALL.part" "$WORK/$TARBALL"
fi

# --- 2. fresh tree + setup + overlay (--keep-tree reuses an existing tree)
TREE="$WORK/tree"
if [ "$KEEP_TREE" = "1" ] && [ -f "$TREE/src/hack.c" ] && [ -f "$TREE/include/config.h" ]; then
  echo "== keeping existing source tree $TREE"
else
  echo "== extracting $TARBALL into $TREE"
  rm -rf "$TREE"
  mkdir -p "$TREE"
  tar xzf "$WORK/$TARBALL" -C "$TREE" --strip-components=1
  (cd "$TREE" && sh sys/unix/setup.sh sys/unix/hints/linux >/dev/null)
fi
OV="$ROOT/nethack/overlay"
cp "$OV/include/unixconf.h" "$TREE/include/"
cp "$OV/sys/unix/unixmain.c" "$TREE/sys/unix/"
cp "$OV/sys/unix/sysconf" "$TREE/sys/unix/"
cp "$OV/sys/share/unixtty.c" "$TREE/sys/share/"
cp "$OV/src/allmain.c" "$OV/src/nh_sonde.c" "$TREE/src/"
cp "$OV/win/tty/nh_termcap.c" "$TREE/win/tty/"

# --- 3. host tools, generated headers, level data
echo "== building NetHack host tools (makedefs, lev_comp, dgn_comp, dlb)"
(cd "$TREE/util" && make -s CC=gcc YACC="$YACC_CMD" LEX="$LEX_CMD" makedefs lev_comp dgn_comp dlb >/dev/null)
echo "== generating headers and data files"
(cd "$TREE/src" && make -s CC=gcc CFLAGS="-O2 -I../include" ../include/onames.h ../include/pm.h ../include/vis_tab.h ../include/date.h >/dev/null)
(cd "$TREE/dat" && make -s CC=gcc all >/dev/null)
(cd "$TREE" && make -s CC=gcc dlb >/dev/null)
[ -s "$TREE/dat/nhdat" ] || die "dat/nhdat was not built"
DAT_OUT="$WORK/out"
mkdir -p "$DAT_OUT"
cp "$TREE/dat/nhdat" "$DAT_OUT/nhdat"
cp "$TREE/sys/unix/sysconf" "$DAT_OUT/sysconf"

# --- 4. compile NetHack + GDExtension for one target and link the .so
#   $1 = target name (linux / android), $2 = C compiler, $3 = archiver
build_target() {
  local name="$1" cc="$2" ar="$3"
  local obj="$WORK/build_$name"
  local so="$DAT_OUT/libnhhost.$name.so"
  local cflags="-O2 -fPIC -fno-strict-aliasing -I$TREE/include -I$TREE/src -DNOTPARMDECL -DDLB -DHACKDIR=\"/tmp/nh\" -Wno-implicit-function-declaration -Wno-implicit-int -Wno-return-type -Wno-int-conversion -Wno-incompatible-pointer-types"
  if [ "$name" = "android" ]; then
    cflags="$cflags -Wno-error=implicit-function-declaration -Wno-error=implicit-int -Wno-error=int-conversion -Wno-error=incompatible-function-pointer-types -Wno-error=return-type -Wno-deprecated-non-prototype"
  fi
  echo "== compiling NetHack for $name ($(echo $CORE_SRCS $EXTRA_SRCS | wc -w) files)"
  rm -rf "$obj"
  mkdir -p "$obj"
  local allsrc=""
  local f
  for f in $CORE_SRCS; do allsrc="$allsrc src/$f"; done
  for f in $EXTRA_SRCS; do allsrc="$allsrc $f"; done
  export TREE CC_BIN="$cc" NH_CFLAGS="$cflags" OBJ_DIR="$obj"
  printf '%s\n' $allsrc | xargs -P "$JOBS" -I{} sh -c '"$CC_BIN" $NH_CFLAGS -c "$TREE/{}" -o "$OBJ_DIR/$(basename "{}" .c).o"'
  # GDExtension glue (nethack/port/nh_host.c)
  "$cc" $cflags -I"$ROOT/nethack/port" -c "$ROOT/nethack/port/nh_host.c" -o "$obj/nh_host_ext.o"
  "$ar" rcs "$obj/libnethack.a" $(ls "$obj"/*.o | grep -v "/nh_host_ext.o$")
  # --wrap=exit: NetHack's exit() calls (nh_terminate -> exit) must end the
  # forked child at once with _exit() (see __wrap_exit in nh_host.c); without
  # it the child runs Godot's inherited static destructors, prints engine
  # errors into the pty and can hang on locks of threads that do not exist in
  # the child, so the frontend never sees the child exit.
  # Android 15+ devices can use 16 KB memory pages; the shared library must
  # request 16 KB segment alignment or the loader rejects it on such devices.
  local ldflags="-lm -Wl,--wrap=exit"
  if [ "$name" = "android" ]; then
    ldflags="$ldflags -Wl,-z,max-page-size=16384 -Wl,-z,common-page-size=16384"
  fi
  "$cc" -shared -o "$so" "$obj/nh_host_ext.o" "$obj/libnethack.a" $ldflags
  echo "   built $so ($(du -h "$so" | cut -f1))"
}

if [ "$TARGET" = "all" ] || [ "$TARGET" = "linux" ]; then
  build_target linux gcc ar
fi

# --- 5. Android (optional)
ANDROID_DONE=0
if [ "$TARGET" = "all" ] || [ "$TARGET" = "android" ]; then
  NDK="${ANDROID_NDK:-}"
  if [ -z "$NDK" ]; then
    for cand in "$WORK/android-ndk-$NDK_VERSION" "${ANDROID_NDK_ROOT:-}" "${ANDROID_NDK_HOME:-}"; do
      if [ -n "$cand" ] && [ -d "$cand/toolchains/llvm" ]; then NDK="$cand"; break; fi
    done
  fi
  if [ -z "$NDK" ] && [ "$DOWNLOAD_NDK" = "1" ]; then
    echo "== downloading Android NDK $NDK_VERSION"
    if [ ! -f "$WORK/ndk.zip" ]; then
      if command -v curl >/dev/null 2>&1; then curl -fL -o "$WORK/ndk.zip.part" "$NDK_URL" || die "NDK download failed"
      else wget -O "$WORK/ndk.zip.part" "$NDK_URL" || die "NDK download failed"; fi
      mv "$WORK/ndk.zip.part" "$WORK/ndk.zip"
    fi
    (cd "$WORK" && rm -rf "android-ndk-$NDK_VERSION" && unzip -q ndk.zip)
    NDK="$WORK/android-ndk-$NDK_VERSION"
  fi
  if [ -n "$NDK" ] && [ -d "$NDK/toolchains/llvm" ]; then
    TC="$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin"
    if [ -x "$TC/aarch64-linux-android${API_LEVEL}-clang" ]; then
      build_target android "$TC/aarch64-linux-android${API_LEVEL}-clang" "$TC/llvm-ar"
      ANDROID_DONE=1
    else
      echo "!! NDK at $NDK has no aarch64-linux-android${API_LEVEL}-clang; Android library skipped" >&2
    fi
  elif [ "$TARGET" = "android" ]; then
    die "no Android NDK found; set ANDROID_NDK or pass --download-ndk"
  else
    echo "!! Android NDK not found (set ANDROID_NDK or pass --download-ndk); Android library skipped"
  fi
fi

# --- 6. install into the project
echo "== installing into game/nethack"
mkdir -p "$ROOT/game/nethack/bin" "$ROOT/game/nethack/data"
cp "$DAT_OUT/nhdat" "$ROOT/game/nethack/data/nhdat.txt"
cp "$DAT_OUT/sysconf" "$ROOT/game/nethack/data/sysconf.txt"
if [ "$TARGET" = "all" ] || [ "$TARGET" = "linux" ]; then
  cp "$DAT_OUT/libnhhost.linux.so" "$ROOT/game/nethack/bin/libnhhost.linux.so"
fi
if [ "$ANDROID_DONE" = "1" ]; then
  cp "$DAT_OUT/libnhhost.android.so" "$ROOT/game/nethack/bin/libnhhost.android.so"
fi
echo "== done. Run:  godot --headless --path game --import   then   godot --headless --path game -- --selftest"
