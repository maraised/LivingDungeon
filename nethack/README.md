# NetHack 3.6.7 inside Living Dungeon

This folder holds everything needed to rebuild the NetHack engine that runs
inside the game. Nothing here is a full NetHack source tree: `tools/build_nethack.sh`
downloads `nethack-367-src.tgz`, extracts a fresh copy, copies `overlay/` over it
and compiles it.

```
overlay/                     files copied over the pristine 3.6.7 tree
  include/unixconf.h         TERMINFO disabled (no ncurses; our termcap backend is used)
  sys/unix/unixmain.c        main() renamed to nh_main()
  sys/share/unixtty.c        no <curses.h>
  src/allmain.c              calls nh_sonde() before every command and during multi-turn occupations
  src/nh_sonde.c             writes the probe file (atomic rename), format at the top
  win/tty/nh_termcap.c       tgetent/tgetstr/tgetflag/tgetnum/tgoto/tputs/has_colors/ospeed
port/
  nh_host.c                  GDExtension class NHHost: fork + pty + nh_main; feeds keys,
                             polls the terminal, the child dies with stop()
  gdextension_interface.h    generated Godot 4.7 GDExtension interface header
```

## How the engine is driven

- `NHHost.start(hackdir, probe_path, options)` forks. The child opens a pseudo
  terminal as its controlling terminal (80×24), `chdir(hackdir)`, sets
  `TERM=living`, `HACKDIR`, `NH_PROBE_FILE` and `NETHACKOPTIONS`, then calls
  `nh_main(1, argv)`. It never calls `exec`, which is what makes the same code
  work on Android.
- `NHHost.feed(text)` writes keys to the pty master; `NHHost.poll()` returns
  available terminal bytes (read non-blocking).
- Before NetHack reads the next command, `nh_sonde()` writes the probe file:
  branch/depth, HP, Pw, AC, Xp, gold, turns, hunger, hero cell, weapon, 21 terrain
  rows (79 chars, 0-based cells, from the hero's map memory), seen items and seen
  monsters. The Godot side (`game/scripts/nh_state.gd`) parses it.
- NetHack's tty output only needs a handful of ANSI sequences (cursor position,
  erase line/screen, cursor moves, CR/LF/BS); `game/scripts/nh_term.gd` keeps the
  24×80 character grid, and `nh_main.gd` turns the screen into the prompt panel
  (menus, `[ynq]` answers, `--More--`, item questions, typed input).

## Options passed to NetHack

`name:Adventurer,number_pad:0,!hitpointbar,showexp,time,autopickup,pickup_types:$,travel,autodescribe,color,altmeta`

`number_pad:0` keeps the classic `h j k l y u b n` movement keys, matching the
frontend's direction keys and the 8-way pad. `altmeta` makes NetHack accept
ESC-prefixed Meta keys from the popup keyboard (`M-a` adjust, `M-c` chat).
`sysconf` leaves `GENERICUSERS` commented out, so hero names such as `play` or
`nethack` do not make NetHack ask for a username.

## Rebuild

```bash
tools/build_nethack.sh linux                     # game/nethack/bin/libnhhost.linux.so + nhdat.txt + sysconf.txt
tools/build_nethack.sh android --download-ndk    # + game/nethack/bin/libnhhost.android.so
tools/build_nethack.sh all --keep-tree           # reuse the extracted source tree
```

The Linux library is compiled with gcc, the Android one with NDK r27c's
`aarch64-linux-android24-clang` (`-shared -lm`, only libc/libm/libdl needed).
The Android link uses `-Wl,-z,max-page-size=16384 -Wl,-z,common-page-size=16384`
so the library loads on Android 15+ devices with 16 KB memory pages. The probe
runs during multi-turn actions too (`allmain.c` occupation branch), hides
disguised mimics, reports airplanes/clouds as passable floor and raised
drawbridges as walls, and saves/restores item knowledge flags around
`doname()`/`xname()` so reading the probe never identifies items for the hero.
`nh_host.c` builds the child's environment before `fork()` (no `setenv` in the
child) and passes the three `start` argument types correctly to Godot.
