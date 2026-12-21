/* Living Dungeon probe for NetHack 3.6.7.
 *
 * Based on the idea and format of We Are Hack's wah_sonde.c (Petzisoft,
 * 2026): before each player command a read-only snapshot of the current
 * level is written to a small text file which the 3D frontend reads.
 * Changes for Living Dungeon: own file path (environment NH_PROBE_FILE),
 * 0-based map coordinates, exact terrain characters, species names for the
 * 3D models, atomic replace so the frontend never reads a half written file.
 *
 * Format (one item per line, spaces inside names are written as '_'):
 *   nhprobe 1 seq <n>   (n = probe write counter: rises on every command loop pass)
 *   level depth <d> branch <dnum> hp <n> maxhp <n> moves <n> ac <n> xp <n>
 *         exp <n> gold <n> energy <cur> <max> hunger <n> dark <0|1> poly <0|1>
 *   hero <x> <y>
 *   weapon <0 none|1 melee|2 launcher> <name>
 *   karte <y> <79 terrain characters, x = 0..78>   (for y = 0..20)
 *     ' ' unknown/stone  '|' '-' 'c' wall  '+' doorway  'o' open door
 *     'D' closed door  '.' room floor  '#' corridor  '<' '>' stairs/ladder
 *     'B' bars  'T' tree  's' sink  '_' altar  'G' grave  '\' throne
 *     '{' fountain  '~' pool  '}' water  'L' lava  'I' ice  '=' drawbridge
 *     '^' trap
 *   lit <y> <79 characters 1 = lit by the level, 0 = dark>   (for y = 0..20)
 *   tty <y> <79 characters: what the NetHack tty map shows on this row>
 *         (mapglyph(glyph_at(x, y)) as in tty_print_glyph; ' ' = nothing)
 *   ttyc <y> <79 hex digits: NetHack colour of each tty character
 *         (0..15 = CLR_*, n = NO_COLOR)
 *   look <y> <x> <text>   NetHack's farlook text for the cell (spaces as '_'):
 *         the same text getpos()/autodescribe prints (do_screen_description)
 *   inv <invlet> <name>   (player's inventory, for the mobile item prompts)
 *   item <x> <y> <class char> <seen 0|1> <name> <descr> <color>
 *         name  = cxname_singular(otmp): the singular name the player sees,
 *                 without +N, BUC or
 *                 quantity or article (a stack of darts is "dart", an
 *                 unidentified potion stays "white_potion")
 *         descr = OBJ_DESCR(objects[otyp]) (appearance word: potion colour,
 *                 scroll label, wand wood, ring stone, amulet shape, gem
 *                 colour) or "-" when the object has none
 *         color = objects[otyp].oc_color as a CLR_* hex digit (shuffled
 *                 together with descr in NetHack, so it is the real colour
 *                 of that appearance) or "n" for NO_COLOR
 *   monster <x> <y> <monsndx> <hp> <maxhp> <letter> <awake 0|1>
 *           <tame 0|1> <peaceful 0|1> <seen 0|1> <name>
 */
#include "hack.h"
#include <stdarg.h>

#define NH_PROBE_MAX 262144
static char nh_buf[NH_PROBE_MAX];
static size_t nh_len;
static unsigned long nh_seq;

static void
nh_put(const char *fmt, ...)
{
    va_list ap;
    int n;
    size_t freeb = sizeof nh_buf - nh_len;

    if (freeb < 400)
        return;
    va_start(ap, fmt);
    n = vsnprintf(nh_buf + nh_len, freeb, fmt, ap);
    va_end(ap);
    if (n > 0 && (size_t) n < freeb)
        nh_len += (size_t) n;
}

static void
nh_name(char *dst, const char *src, size_t n)
{
    size_t i;

    for (i = 0; src && src[i] && i < n - 1; i++)
        dst[i] = (src[i] == ' ') ? '_' : src[i];
    dst[i] = '\0';
    if (!i)
        Strcpy(dst, "?");
}

static char
nh_terrain(x, y)
int x, y;
{
    int glyph = levl[x][y].glyph, c;

    if (!glyph_is_cmap(glyph)) {
        if (!levl[x][y].seenv)
            return ' ';
        glyph = back_to_glyph(x, y);
        if (!glyph_is_cmap(glyph))
            return ' ';
    }
    c = glyph_to_cmap(glyph);
    switch (c) {
    case S_stone:
        return ' ';
    case S_vwall:
        return '|';
    case S_hwall:
        return '-';
    case S_tlcorn:
    case S_trcorn:
    case S_blcorn:
    case S_brcorn:
    case S_crwall:
    case S_tuwall:
    case S_tdwall:
    case S_tlwall:
    case S_trwall:
        return 'c';
    case S_ndoor:
        return '+';
    case S_vodoor:
    case S_hodoor:
        return 'o';
    case S_vcdoor:
    case S_hcdoor:
        return 'D';
    case S_bars:
        return 'B';
    case S_tree:
        return 'T';
    case S_room:
    case S_darkroom:
        return '.';
    case S_corr:
    case S_litcorr:
        return '#';
    case S_upstair:
    case S_upladder:
        return '<';
    case S_dnstair:
    case S_dnladder:
        return '>';
    case S_altar:
        return '_';
    case S_grave:
        return 'G';
    case S_throne:
        return '\\';
    case S_sink:
        return 's';
    case S_fountain:
        return '{';
    case S_pool:
        return '~';
    case S_water:
        return '}';
    case S_lava:
        return 'L';
    case S_ice:
        return 'I';
    case S_vodbridge:
    case S_hodbridge:
        return '=';
    case S_vcdbridge:
        return '|'; /* raised drawbridge: a wall, not a door: blocks and
                       cannot be opened with the open command */
    case S_hcdbridge:
        return '-';
    case S_air:
    case S_cloud:
        return '.'; /* open air / cloud on the elemental planes: passable
                       floor, never the blank unexplored/rock tile */
    default:
        if (is_cmap_trap(c))
            return '^';
        return ' ';
    }
}

void
nh_sonde()
{
    static char path[1024];
    static char tmp[1050];
    char nm[192];
    struct monst *mtmp;
    struct obj *otmp;
    FILE *f;
    int x, y;

    nh_len = 0;
    if (!path[0]) {
        const char *p = getenv("NH_PROBE_FILE");
        if (p && *p)
            snprintf(path, sizeof path, "%s", p);
        else
            snprintf(path, sizeof path, "nh_probe.txt");
    }
    snprintf(tmp, sizeof tmp, "%s.tmp", path);

    nh_put("nhprobe 1 seq %lu\n", ++nh_seq);
    nh_put("level depth %d branch %d hp %d maxhp %d moves %ld ac %d xp %d exp %ld gold %ld energy %d %d hunger %d dark %d poly %d\n",
           (int) depth(&u.uz), (int) u.uz.dnum,
           Upolyd ? u.mh : u.uhp, Upolyd ? u.mhmax : u.uhpmax,
           moves, u.uac, u.ulevel, u.uexp, money_cnt(invent), u.uen,
           u.uenmax, u.uhs, levl[u.ux][u.uy].lit ? 0 : 1,
           Upolyd ? 1 : 0);
    nh_put("hero %d %d\n", u.ux - 1, u.uy);
    if (uwep) {
        nh_name(nm, OBJ_NAME(objects[uwep->otyp]), sizeof nm);
        nh_put("weapon %d %s\n", is_launcher(uwep) ? 2 : 1, nm);
    } else {
        nh_put("weapon 0 none\n");
    }

    for (y = 0; y < ROWNO; y++) {
        char row[COLNO + 1];
        for (x = 1; x < COLNO; x++)
            row[x - 1] = nh_terrain(x, y);
        row[COLNO - 1] = '\0';
        nh_put("karte %d %s\n", y, row);
    }

    for (y = 0; y < ROWNO; y++) {
        char row[COLNO + 1];
        for (x = 1; x < COLNO; x++)
            row[x - 1] = levl[x][y].lit ? '1' : '0';
        row[COLNO - 1] = '\0';
        nh_put("lit %d %s\n", y, row);
    }

    /* exact tty screen characters and colours: mapglyph() is the call the
       tty port makes in tty_print_glyph() for every map cell */
    {
        static const char hexc[] = "0123456789abcdef";
        int ch, color;
        unsigned special;
        for (y = 0; y < ROWNO; y++) {
            char row[COLNO + 1], crow[COLNO + 1];
            for (x = 1; x < COLNO; x++) {
                ch = ' ';
                color = NO_COLOR;
                special = 0;
                mapglyph(glyph_at(x, y), &ch, &color, &special, x, y, 0);
                if (ch <= 32 || ch > 126)
                    ch = ' ';
                row[x - 1] = (char) ch;
                crow[x - 1] = (color >= 0 && color < 16) ? hexc[color] : 'n';
            }
            row[COLNO - 1] = '\0';
            crow[COLNO - 1] = '\0';
            nh_put("tty %d %s\n", y, row);
            nh_put("ttyc %d %s\n", y, crow);
        }
    }

    /* NetHack's own farlook / autodescribe text for every cell
       (do_screen_description is what getpos() prints on the bottom line) */
    for (y = 0; y < ROWNO; y++) {
        for (x = 1; x < COLNO; x++) {
            char tmpbuf[BUFSZ];
            const char *firstmatch = "", *tp;
            coord cc;
            int i, j = 0;

            if (levl[x][y].glyph == cmap_to_glyph(S_stone) && !levl[x][y].seenv)
                continue; /* never seen: the frontend shows it as unknown */
            cc.x = x;
            cc.y = y;
            tmpbuf[0] = '\0';
            if (!do_screen_description(cc, TRUE, 0, tmpbuf, &firstmatch,
                                       (struct permonst **) 0))
                continue;
            /* out_str starts with the click-look glyph code encglyph() plus
               spaces; the tty port turns it back into the map symbol. Drop
               it and keep the text, e.g. "a trap (arrow trap)" */
            tp = tmpbuf;
            if (tp[0] == '\\' && tp[1] == 'G' && strlen(tp) >= 10) {
                tp += 10;
                while (*tp == ' ')
                    tp++;
            }
            for (i = 0; tp[i] && j < (int) sizeof tmpbuf - 1; i++) {
                unsigned char c = (unsigned char) tp[i];
                if (c == ' ')
                    c = '_';
                else if (c < 33 || c > 126 || c == '\\')
                    continue;
                tmpbuf[j++] = (char) c;
            }
            tmpbuf[j] = '\0';
            if (j)
                nh_put("look %d %d %s\n", y, x - 1, tmpbuf);
        }
    }

    for (otmp = invent; otmp; otmp = otmp->nobj) {
        /* name functions set dknown (and for some objects known/bknown) as
           a side effect; the probe is read-only and must not change the
           player's knowledge of items. Save and restore those flags. */
        boolean k0 = otmp->known, d0 = otmp->dknown, b0 = otmp->bknown;
        nh_name(nm, doname(otmp), sizeof nm);
        otmp->known = k0;
        otmp->dknown = d0;
        otmp->bknown = b0;
        nh_put("inv %c %s\n", otmp->invlet, nm);
    }

    for (otmp = fobj; otmp; otmp = otmp->nobj) {
        char dsb[192];
        const char *ds;
        int col;

        if (!otmp->ox || !otmp->oy)
            continue;
        {
            boolean k0 = otmp->known, d0 = otmp->dknown, b0 = otmp->bknown;
            nh_name(nm, cxname_singular(otmp), sizeof nm);
            otmp->known = k0;
            otmp->dknown = d0;
            otmp->bknown = b0;
        }
        ds = OBJ_DESCR(objects[otmp->otyp]);
        if (!ds || !*ds)
            ds = "-";
        nh_name(dsb, ds, sizeof dsb);
        col = (int) objects[otmp->otyp].oc_color;
        nh_put("item %d %d %c %d %s %s %c\n", otmp->ox - 1, otmp->oy,
               def_oc_syms[(int) otmp->oclass].sym,
               glyph_is_object(levl[otmp->ox][otmp->oy].glyph) ? 1 : 0, nm,
               dsb, (col >= 0 && col < 16) ? "0123456789abcdef"[col] : 'n');
    }

    for (mtmp = fmon; mtmp; mtmp = mtmp->nmon) {
        if (DEADMONSTER(mtmp) || !mtmp->mx)
            continue;
        boolean mimic_hidden;
        /* A mimic disguised as an object or furniture is drawn as that
           object, not as a mimic (display.c display_monster): do not put a
           3D mimic on the square unless it is sensed as a mimic. */
        mimic_hidden = (M_AP_TYPE(mtmp) != M_AP_NOTHING)
                       && !(Protection_from_shape_changers || sensemon(mtmp));
        nh_name(nm, mtmp->data->mname, sizeof nm);
        nh_put("monster %d %d %d %d %d %c %d %d %d %d %s\n",
               mtmp->mx - 1, mtmp->my, monsndx(mtmp->data),
               mtmp->mhp, mtmp->mhpmax,
               def_monsyms[(int) mtmp->data->mlet].sym,
               (!mtmp->msleeping && mtmp->mcanmove) ? 1 : 0,
               mtmp->mtame ? 1 : 0, mtmp->mpeaceful ? 1 : 0,
               (canspotmon(mtmp) && !mimic_hidden) ? 1 : 0, nm);
    }
    nh_put("end\n");

    f = fopen(tmp, "wb");
    if (f) {
        fwrite(nh_buf, 1, nh_len, f);
        fclose(f);
        remove(path);
        rename(tmp, path);
    }
}
