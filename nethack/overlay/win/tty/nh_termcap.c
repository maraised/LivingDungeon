/* Living Dungeon: minimal termcap backend for NetHack 3.6.7's tty window port.
 *
 * NetHack normally needs ncurses/terminfo or a termcap library.  The 3D
 * frontend runs NetHack inside a pseudo terminal and emulates the screen
 * itself, so it only needs the small set of capabilities below.  The
 * frontend's terminal emulator understands exactly these escape sequences:
 *   ESC [ row ; col H   cursor position (1-based)
 *   ESC [ H             home
 *   ESC [ K             erase to end of line
 *   ESC [ J             erase to end of screen
 *   ESC [ 2 J           erase whole screen
 *   ESC [ C / ESC [ A   cursor right / up
 *   BS, CR, LF, BEL
 * No colour, no standout, no alternate character set and no keypad modes.
 */
#include "hack.h"

#if defined(TTY_GRAPHICS) && !defined(NO_TERMS)

short ospeed = 0;

/* Referenced by the Linux virtual console check in sys/share/unixtty.c (only
 * called when stdout is a Linux console; we always run on a pty). */
int
has_colors()
{
    return 0;
}

int
tgetent(bp, name)
char *bp;
const char *name;
{
    (void) bp;
    (void) name;
    return 1; /* every terminal name is "known" */
}

char *
tgetstr(id, area)
const char *id;
char **area;
{
    (void) area;
    if (!id || !id[0])
        return (char *) 0;
    switch (id[0]) {
    case 'c': /* cm: cursor motion; cl: clear screen; ce: clear to eol; cd: clear to eos */
        if (!strcmp(id, "cm")) return (char *) "\033[%i%d;%dH";
        if (!strcmp(id, "cl")) return (char *) "\033[H\033[2J";
        if (!strcmp(id, "ce")) return (char *) "\033[K";
        if (!strcmp(id, "cd")) return (char *) "\033[J";
        break;
    case 'h':
        if (!strcmp(id, "ho")) return (char *) "\033[H";
        break;
    case 'l':
        if (!strcmp(id, "le")) return (char *) "\b";
        break;
    case 'n':
        if (!strcmp(id, "nd")) return (char *) "\033[C";
        break;
    case 'u':
        if (!strcmp(id, "up")) return (char *) "\033[A";
        break;
    case 'm': /* attributes: present but empty (plain text) */
        if (!strcmp(id, "md") || !strcmp(id, "me") || !strcmp(id, "mr")
            || !strcmp(id, "mb") || !strcmp(id, "mh"))
            return (char *) "";
        break;
    case 's':
        if (!strcmp(id, "so") || !strcmp(id, "se"))
            return (char *) "";
        break;
    default:
        break;
    }
    if (!strcmp(id, "us") || !strcmp(id, "ue") || !strcmp(id, "ti")
        || !strcmp(id, "te"))
        return (char *) "";
    return (char *) 0;
}

int
tgetflag(id)
const char *id;
{
    (void) id;
    return 0;
}

int
tgetnum(id)
const char *id;
{
    if (!id)
        return -1;
    if (!strcmp(id, "li"))
        return 24;
    if (!strcmp(id, "co"))
        return 80;
    return -1;
}

char *
tgoto(cap, col, row)
const char *cap;
int col, row;
{
    static char buf[48];
    char *o = buf;
    const char *p = cap;
    int args[2], ai = 0, inc = 0;

    /* termcap convention: tgoto(cm, col, row); our "cm" string
     * "ESC [ %i%d;%dH" is row first (ANSI order), like real termcap
     * entries, and %r would swap. */
    args[0] = row;
    args[1] = col;
    if (!cap)
        return buf;
    while (*p && o < buf + sizeof buf - 12) {
        if (*p != '%') {
            *o++ = *p++;
            continue;
        }
        p++;
        switch (*p) {
        case 'i':
            inc = 1;
            p++;
            break;
        case 'r': {
            int t = args[0];
            args[0] = args[1];
            args[1] = t;
            p++;
            break;
        }
        case 'd':
            o += sprintf(o, "%d", args[ai < 2 ? ai : 1] + inc);
            ai++;
            p++;
            break;
        case '2':
        case '3': {
            char f[4];
            f[0] = '%';
            f[1] = *p;
            f[2] = 'd';
            f[3] = '\0';
            o += sprintf(o, f, args[ai < 2 ? ai : 1] + inc);
            ai++;
            p++;
            break;
        }
        case '%':
            *o++ = '%';
            p++;
            break;
        default:
            p++;
            break;
        }
    }
    *o = '\0';
    return buf;
}

void
tputs(str, affcnt, putc_fn)
const char *str;
int affcnt;
int (*putc_fn)();
{
    (void) affcnt;
    if (!str)
        return;
    while (*str)
        (*putc_fn)((int) (unsigned char) *str++);
}

#endif /* TTY_GRAPHICS && !NO_TERMS */
