/* Living Dungeon: NetHack 3.6.7 host for Godot 4.
 *
 * Two jobs in one file:
 *  1. Run NetHack in a child process inside a pseudo terminal (pty).
 *     NetHack's tty window port draws its normal 80x24 screen into the pty;
 *     the Godot frontend emulates that small terminal and sends keys back.
 *     The child runs in-process (fork, no exec), so this also works on
 *     Android where starting helper programs is not possible.
 *  2. Expose the host to GDScript as the GDExtension class "NHHost"
 *     (plain C against the GDExtension C API, no godot-cpp needed).
 *
 * Compiled with -DNH_STANDALONE_MAIN it becomes a small pipe-to-pty test
 * program instead (stdin -> NetHack, NetHack -> stdout).
 *
 * NetHack 3.6.7 is linked into this library: its main() was renamed nh_main
 * (sys/unix/unixmain.c), the termcap backend is win/tty/nh_termcap.c and the
 * level probe is src/nh_sonde.c.  GNU/Linux and Android (bionic) only.
 */
#if defined(__linux__) || defined(__ANDROID__)
#define _GNU_SOURCE

#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/wait.h>
#include <termios.h>
#include <unistd.h>

/* NetHack's entry point (sys/unix/unixmain.c, renamed by the overlay). */
extern int nh_main(int argc, char **argv);

/* NetHack ends with exit() (nh_terminate() -> exit()).  The child is a fork()
 * of the Godot process, so it has inherited Godot's atexit and static C++
 * destructors.  Running them in the child is wrong: they tear down the
 * parent's statics ("BUG: Unreferenced static string", "Pages in use exist at
 * exit") and can deadlock on locks that a Godot thread held at fork() time,
 * so the child never exits.  The library is linked with -Wl,--wrap=exit: every
 * exit() call from the NetHack objects comes here and ends the child at once,
 * like _exit() in the child branch of nh_start(). NetHack's tty code has
 * already flushed its output (exit_nhwindows) before it calls exit(). */
void __wrap_exit(int status);
void
__wrap_exit(int status)
{
    _exit(status);
}

typedef struct {
    int master;     /* pty master file descriptor, -1 when closed */
    pid_t pid;      /* child process id, <= 0 when none */
    int alive;      /* child not yet reaped */
    int status;     /* waitpid status */
} nh_state;

static void
nh_close_master(nh_state *s)
{
    if (s->master >= 0) {
        close(s->master);
        s->master = -1;
    }
}

static void
nh_reap(nh_state *s)
{
    int st;
    pid_t r;

    if (s->pid <= 0 || !s->alive)
        return;
    r = waitpid(s->pid, &st, WNOHANG);
    if (r == s->pid || (r < 0 && errno == ECHILD)) {
        s->status = (r == s->pid) ? st : 0;
        s->alive = 0;
        s->pid = 0;
    }
}

static void
nh_stop(nh_state *s)
{
    if (s->pid > 0) {
        if (s->alive) {
            kill(s->pid, SIGKILL);
            waitpid(s->pid, &s->status, 0);
        }
        s->alive = 0;
        s->pid = 0;
    }
    nh_close_master(s);
}

extern char **environ;

static char *
nh_env_str(const char *key, const char *val)
{
    size_t n = strlen(key) + 1 + (val ? strlen(val) : 0) + 1;
    char *s = (char *) malloc(n);

    if (s)
        snprintf(s, n, "%s=%s", key, val ? val : "");
    return s;
}

static int
nh_env_skip(const char *e)
{
    static const char *const keys[] = { "TERM=", "LINES=", "COLUMNS=",
        "HACKDIR=", "NETHACKDIR=", "NH_PROBE_FILE=", "NETHACKOPTIONS=" };
    size_t i;

    for (i = 0; i < sizeof keys / sizeof keys[0]; i++)
        if (strncmp(e, keys[i], strlen(keys[i])) == 0)
            return 1;
    return 0;
}

/* Build the child's complete environment in the parent. After fork() the
 * child only assigns environ = envp: no setenv/malloc in the child, which
 * could deadlock on a libc lock held by another Godot thread at fork(). */
static char **
nh_build_env(const char *hackdir, const char *probe, const char *options,
             char **owned, int *nowned, int maxowned)
{
    char **old = environ, **envp;
    int n = 0, out = 0, i;

    *nowned = 0;
    if (old)
        while (old[n])
            n++;
    envp = (char **) calloc((size_t) n + (size_t) maxowned + 1,
                            sizeof(char *));
    if (!envp)
        return NULL;
#define NH_ADD_ENV(k, v)                                              \
    do {                                                              \
        char *s_;                                                     \
        if (*nowned >= maxowned) {                                    \
            free(envp);                                               \
            return NULL;                                              \
        }                                                             \
        s_ = nh_env_str((k), (v));                                    \
        if (!s_) {                                                    \
            for (i = 0; i < *nowned; i++)                             \
                free(owned[i]);                                       \
            *nowned = 0;                                              \
            free(envp);                                               \
            return NULL;                                              \
        }                                                             \
        owned[(*nowned)++] = s_;                                      \
        envp[out++] = s_;                                             \
    } while (0)

    NH_ADD_ENV("TERM", "living");
    NH_ADD_ENV("LINES", "24");
    NH_ADD_ENV("COLUMNS", "80");
    if (hackdir && *hackdir) {
        NH_ADD_ENV("HACKDIR", hackdir);
        NH_ADD_ENV("NETHACKDIR", hackdir);
    }
    if (probe && *probe)
        NH_ADD_ENV("NH_PROBE_FILE", probe);
    if (options)
        NH_ADD_ENV("NETHACKOPTIONS", options);
#undef NH_ADD_ENV
    for (i = 0; i < n; i++)
        if (!nh_env_skip(old[i]))
            envp[out++] = old[i];
    envp[out] = NULL;
    return envp;
}

/* Fork a child, attach it to a fresh pty and start NetHack there. */
static int
nh_start(nh_state *s, const char *hackdir, const char *probe,
         const char *options)
{
    int master, fd;
    char slave_name[128];
    char *sn;
    struct winsize ws;
    pid_t pid;
    char *owned[8];
    char **envp = NULL;
    int nowned = 0, j;
    static const int sigs[] = { SIGINT, SIGQUIT, SIGTERM, SIGPIPE, SIGCHLD,
                                SIGSEGV, SIGBUS, SIGFPE, SIGHUP, SIGALRM,
                                SIGUSR1, SIGUSR2, SIGWINCH, SIGCONT,
                                SIGTSTP };
    size_t i;

    if (s->pid > 0)
        nh_stop(s);

    master = posix_openpt(O_RDWR | O_NOCTTY);
    if (master < 0)
        return 0;
    if (grantpt(master) != 0 || unlockpt(master) != 0) {
        close(master);
        return 0;
    }
    sn = ptsname(master);
    if (!sn || strlen(sn) >= sizeof slave_name) {
        close(master);
        return 0;
    }
    strcpy(slave_name, sn);
    memset(&ws, 0, sizeof ws);
    ws.ws_row = 24;
    ws.ws_col = 80;
    ioctl(master, TIOCSWINSZ, &ws);

    envp = nh_build_env(hackdir, probe, options, owned, &nowned, 8);
    if (!envp) {
        close(master);
        return 0;
    }

    pid = fork();
    if (pid < 0) {
        close(master);
        for (j = 0; j < nowned; j++)
            free(owned[j]);
        free(envp);
        return 0;
    }
    if (pid == 0) {
        /* ---- child: no malloc/setenv; only syscalls and NetHack ---- */
        int slave;
        sigset_t empty;
        char *argv[2];

        setsid();
        slave = open(slave_name, O_RDWR);
        if (slave < 0)
            _exit(127);
#ifdef TIOCSCTTY
        ioctl(slave, TIOCSCTTY, 0);
#endif
        dup2(slave, 0);
        dup2(slave, 1);
        dup2(slave, 2);
        if (slave > 2)
            close(slave);
        close(master);
        for (fd = 3; fd < 1024; fd++)
            close(fd);
        for (i = 0; i < sizeof sigs / sizeof sigs[0]; i++)
            signal(sigs[i], SIG_DFL);
        sigemptyset(&empty);
        sigprocmask(SIG_SETMASK, &empty, NULL);

        if (hackdir && *hackdir)
            chdir(hackdir);
        environ = envp;
        argv[0] = "nethack";
        argv[1] = NULL;
        nh_main(1, argv);
        _exit(0);
    }

    free(envp);
    for (j = 0; j < nowned; j++)
        free(owned[j]);

    fd = fcntl(master, F_GETFL, 0);
    fcntl(master, F_SETFL, fd | O_NONBLOCK);
    s->master = master;
    s->pid = pid;
    s->alive = 1;
    s->status = 0;
    return 1;
}

/* Non-blocking read of up to max bytes of terminal output. */
static int
nh_read(nh_state *s, char *buf, int max)
{
    int n;

    if (s->master < 0)
        return 0;
    n = (int) read(s->master, buf, (size_t) max);
    if (n > 0)
        return n;
    if (n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR))
        return 0;
    /* EOF or EIO: every slave descriptor is closed, the child is gone. */
    nh_close_master(s);
    nh_reap(s);
    return 0;
}

/* Send key bytes to NetHack. */
static void
nh_write(nh_state *s, const char *data, int len)
{
    int off = 0;

    if (s->master < 0)
        return;
    while (off < len) {
        ssize_t n = write(s->master, data + off, (size_t) (len - off));
        if (n > 0) {
            off += (int) n;
            continue;
        }
        if (n < 0 && errno == EINTR)
            continue;
        if (n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
            struct pollfd pfd;
            pfd.fd = s->master;
            pfd.events = POLLOUT;
            pfd.revents = 0;
            if (poll(&pfd, 1, 100) <= 0)
                break;
            continue;
        }
        break;
    }
}

static int
nh_alive(nh_state *s)
{
    nh_reap(s);
    return s->alive;
}

#ifdef NH_STANDALONE_MAIN
/* Pipe-to-pty test host: stdin -> NetHack, NetHack -> stdout. */
int
main(int argc, char **argv)
{
    nh_state st;

    if (argc < 3) {
        fprintf(stderr, "usage: %s hackdir probe_file [options]\n", argv[0]);
        return 2;
    }
    memset(&st, 0, sizeof st);
    st.master = -1;
    if (!nh_start(&st, argv[1], argv[2], argc > 3 ? argv[3] : "")) {
        perror("nh_start");
        return 1;
    }
    for (;;) {
        struct pollfd fds[2];
        int pr;

        if (!nh_alive(&st) && st.master < 0)
            break;
        fds[0].fd = 0;
        fds[0].events = POLLIN;
        fds[0].revents = 0;
        fds[1].fd = st.master;
        fds[1].events = POLLIN;
        fds[1].revents = 0;
        pr = poll(fds, st.master >= 0 ? 2 : 1, 200);
        if (pr > 0) {
            if (fds[0].revents & (POLLIN | POLLHUP)) {
                char b[512];
                ssize_t n = read(0, b, sizeof b);
                if (n > 0) {
                    nh_write(&st, b, (int) n);
                } else {
                    nh_stop(&st);
                    break;
                }
            }
            if (st.master >= 0 && (fds[1].revents & (POLLIN | POLLHUP | POLLERR))) {
                char b[8192];
                int n = nh_read(&st, b, (int) sizeof b);
                if (n > 0) {
                    int off = 0;
                    while (off < n) {
                        ssize_t w = write(1, b + off, (size_t) (n - off));
                        if (w <= 0)
                            break;
                        off += (int) w;
                    }
                }
            }
        }
    }
    return 0;
}

#else /* ------------------------- GDExtension ------------------------- */

#include "gdextension_interface.h"

static GDExtensionClassLibraryPtr g_library;
static GDExtensionInterfaceClassdbRegisterExtensionClass6 fn_register_class;
static GDExtensionInterfaceClassdbRegisterExtensionClassMethod fn_register_method;
static GDExtensionInterfaceClassdbConstructObject3 fn_construct_object;
static GDExtensionInterfaceObjectSetInstance fn_set_instance;
static GDExtensionInterfaceStringNameNewWithUtf8Chars fn_sn_new;
static GDExtensionInterfaceStringNewWithUtf8Chars fn_str_new;
static GDExtensionInterfaceStringToUtf8Chars fn_str_to_utf8;
static GDExtensionInterfaceVariantGetType fn_variant_type;
static GDExtensionInterfaceGetVariantToTypeConstructor fn_to_type;
static GDExtensionInterfaceGetVariantFromTypeConstructor fn_from_type;
static GDExtensionInterfaceVariantGetPtrDestructor fn_ptr_destructor;
static GDExtensionInterfaceVariantNewNil fn_new_nil;
static GDExtensionPtrDestructor g_destroy_string;
static GDExtensionPtrDestructor g_destroy_sn;
static GDExtensionVariantFromTypeConstructorFunc g_from_bool;
static GDExtensionVariantFromTypeConstructorFunc g_from_string;
static GDExtensionTypeFromVariantConstructorFunc g_to_string;
static _Alignas(8) uint8_t g_cls_name[8];
static _Alignas(8) uint8_t g_parent_name[8]; /* built-in parent class: RefCounted */
static int g_registered;

/* Native String / StringName objects are 8 bytes (Godot 4, 64-bit). */
static void
nh_make_sn(uint8_t *sn, const char *text)
{
    memset(sn, 0, 8);
    fn_sn_new(sn, text);
}

static int
arg_string(const GDExtensionConstVariantPtr *args, GDExtensionInt argc,
           int index, char *out, int outlen)
{
    uint8_t tmp[8];

    out[0] = '\0';
    if (index >= (int) argc)
        return 0;
    if (fn_variant_type((GDExtensionVariantPtr) args[index])
        != GDEXTENSION_VARIANT_TYPE_STRING)
        return 0;
    memset(tmp, 0, sizeof tmp);
    g_to_string(tmp, (GDExtensionVariantPtr) args[index]);
    {
        GDExtensionInt n = fn_str_to_utf8(tmp, out, outlen - 1);
        if (n < 0)
            n = 0;
        if (n > outlen - 1)
            n = outlen - 1;
        out[n] = '\0';
    }
    if (g_destroy_string)
        g_destroy_string(tmp);
    return 1;
}

static void
ret_string(GDExtensionVariantPtr r_ret, const char *data, int len)
{
    uint8_t tmp[8];
    static char copy[70000];

    if (!r_ret)
        return;
    if (len > (int) sizeof copy - 1)
        len = (int) sizeof copy - 1;
    if (len < 0)
        len = 0;
    memcpy(copy, data, (size_t) len);
    copy[len] = '\0';
    memset(tmp, 0, sizeof tmp);
    fn_str_new(tmp, copy);
    g_from_string(r_ret, tmp);
    if (g_destroy_string)
        g_destroy_string(tmp);
}

static void
call_start(void *ud, GDExtensionClassInstancePtr inst,
           const GDExtensionConstVariantPtr *p_args, GDExtensionInt argc,
           GDExtensionVariantPtr r_ret, GDExtensionCallError *r_err)
{
    nh_state *st = (nh_state *) inst;
    char hackdir[900], probe[900], options[900];
    GDExtensionBool ok;

    (void) ud;
    arg_string(p_args, argc, 0, hackdir, (int) sizeof hackdir);
    arg_string(p_args, argc, 1, probe, (int) sizeof probe);
    if (!arg_string(p_args, argc, 2, options, (int) sizeof options))
        options[0] = '\0';
    if (!options[0])
        strcpy(options, "number_pad:0,!hitpointbar,showexp,time,"
                        "autopickup,pickup_types:$");
    ok = nh_start(st, hackdir, probe, options) ? 1 : 0;
    r_err->error = GDEXTENSION_CALL_OK;
    if (r_ret)
        g_from_bool(r_ret, &ok);
}

static void
call_feed(void *ud, GDExtensionClassInstancePtr inst,
          const GDExtensionConstVariantPtr *p_args, GDExtensionInt argc,
          GDExtensionVariantPtr r_ret, GDExtensionCallError *r_err)
{
    char text[2048];
    int n;

    (void) ud;
    r_err->error = GDEXTENSION_CALL_OK;
    if (!arg_string(p_args, argc, 0, text, (int) sizeof text)) {
        if (r_ret)
            fn_new_nil(r_ret);
        return;
    }
    n = (int) strlen(text);
    nh_write((nh_state *) inst, text, n);
    if (r_ret)
        fn_new_nil(r_ret);
}

static void
call_poll(void *ud, GDExtensionClassInstancePtr inst,
          const GDExtensionConstVariantPtr *p_args, GDExtensionInt argc,
          GDExtensionVariantPtr r_ret, GDExtensionCallError *r_err)
{
    static char buf[65536];
    int total = 0;
    nh_state *st = (nh_state *) inst;

    (void) ud;
    (void) p_args;
    (void) argc;
    r_err->error = GDEXTENSION_CALL_OK;
    while (total < (int) sizeof buf) {
        int n = nh_read(st, buf + total, (int) sizeof buf - total);
        if (n <= 0)
            break;
        total += n;
        if (total > (int) sizeof buf - 64)
            break;
    }
    ret_string(r_ret, buf, total);
}

static void
call_alive(void *ud, GDExtensionClassInstancePtr inst,
           const GDExtensionConstVariantPtr *p_args, GDExtensionInt argc,
           GDExtensionVariantPtr r_ret, GDExtensionCallError *r_err)
{
    GDExtensionBool alive;

    (void) ud;
    (void) p_args;
    (void) argc;
    r_err->error = GDEXTENSION_CALL_OK;
    alive = nh_alive((nh_state *) inst) ? 1 : 0;
    if (r_ret)
        g_from_bool(r_ret, &alive);
}

static void
call_stop(void *ud, GDExtensionClassInstancePtr inst,
          const GDExtensionConstVariantPtr *p_args, GDExtensionInt argc,
          GDExtensionVariantPtr r_ret, GDExtensionCallError *r_err)
{
    (void) ud;
    (void) p_args;
    (void) argc;
    r_err->error = GDEXTENSION_CALL_OK;
    nh_stop((nh_state *) inst);
    if (r_ret)
        fn_new_nil(r_ret);
}

static GDExtensionObjectPtr
nh_create_instance(void *class_userdata, GDExtensionBool notify_postinit)
{
    GDExtensionObjectPtr obj;
    nh_state *st;

    (void) class_userdata;
    (void) notify_postinit;
    /* Construct the built-in parent object (constructing our own extension
     * class here would call this function again), then bind our data. */
    obj = fn_construct_object(g_parent_name);
    if (!obj)
        return NULL;
    st = (nh_state *) calloc(1, sizeof(nh_state));
    if (st) {
        st->master = -1;
        fn_set_instance(obj, g_cls_name, st);
    }
    return obj;
}

static void
nh_free_instance(void *class_userdata, GDExtensionClassInstancePtr inst)
{
    nh_state *st = (nh_state *) inst;

    (void) class_userdata;
    if (!st)
        return;
    nh_stop(st);
    free(st);
}

static void
register_method(const char *name, GDExtensionClassMethodCall call,
                int argcount, const char *const *argnames,
                const GDExtensionVariantType *argtypes,
                GDExtensionVariantType rettype, int has_ret)
{
    uint8_t mname[8], empty_sn[8], empty_str[8], rname[8];
    uint8_t an[8][8];
    GDExtensionPropertyInfo args_info[8];
    GDExtensionClassMethodArgumentMetadata args_meta[8];
    GDExtensionPropertyInfo ret_info;
    GDExtensionClassMethodInfo mi;
    int i;

    memset(&mi, 0, sizeof mi);
    memset(&ret_info, 0, sizeof ret_info);
    memset(args_info, 0, sizeof args_info);
    memset(args_meta, 0, sizeof args_meta);
    memset(empty_sn, 0, sizeof empty_sn);
    memset(empty_str, 0, sizeof empty_str);
    fn_sn_new(empty_sn, "");
    fn_str_new(empty_str, "");
    nh_make_sn(mname, name);

    if (argcount > 8)
        argcount = 8;
    for (i = 0; i < argcount; i++) {
        nh_make_sn(an[i], argnames[i]);
        args_info[i].type = argtypes[i];
        args_info[i].name = an[i];
        args_info[i].class_name = empty_sn;
        args_info[i].hint = 0;
        args_info[i].hint_string = empty_str;
        args_info[i].usage = 6; /* PROPERTY_USAGE_DEFAULT */
        args_meta[i] = GDEXTENSION_METHOD_ARGUMENT_METADATA_NONE;
    }
    if (has_ret) {
        nh_make_sn(rname, "result");
        ret_info.type = rettype;
        ret_info.name = rname;
        ret_info.class_name = empty_sn;
        ret_info.hint = 0;
        ret_info.hint_string = empty_str;
        ret_info.usage = 6;
    }
    mi.name = mname;
    mi.method_userdata = NULL;
    mi.call_func = call;
    mi.ptrcall_func = NULL;
    mi.method_flags = GDEXTENSION_METHOD_FLAG_NORMAL;
    mi.has_return_value = has_ret ? 1 : 0;
    mi.return_value_info = has_ret ? &ret_info : NULL;
    mi.return_value_metadata = GDEXTENSION_METHOD_ARGUMENT_METADATA_NONE;
    mi.argument_count = (uint32_t) argcount;
    mi.arguments_info = argcount ? args_info : NULL;
    mi.arguments_metadata = argcount ? args_meta : NULL;
    mi.default_argument_count = 0;
    mi.default_arguments = NULL;

    fn_register_method(g_library, g_cls_name, &mi);

    if (g_destroy_sn) {
        for (i = 0; i < argcount; i++)
            g_destroy_sn(an[i]);
        if (has_ret)
            g_destroy_sn(rname);
        g_destroy_sn(mname);
        g_destroy_sn(empty_sn);
    }
    if (g_destroy_string)
        g_destroy_string(empty_str);
}

static void
nh_extension_init(void *p_userdata, GDExtensionInitializationLevel level)
{
    GDExtensionClassCreationInfo6 info;
    GDExtensionVariantType ts = GDEXTENSION_VARIANT_TYPE_STRING;
    GDExtensionVariantType tb = GDEXTENSION_VARIANT_TYPE_BOOL;
    static const char *const args_start[3] = { "hackdir", "probe_path",
                                                "options" };
    static const GDExtensionVariantType start_types[3] = {
        GDEXTENSION_VARIANT_TYPE_STRING, GDEXTENSION_VARIANT_TYPE_STRING,
        GDEXTENSION_VARIANT_TYPE_STRING };
    static const char *const args_text[1] = { "text" };

    (void) p_userdata;
    if (level != GDEXTENSION_INITIALIZATION_SCENE || g_registered)
        return;

    nh_make_sn(g_cls_name, "NHHost");
    nh_make_sn(g_parent_name, "RefCounted");
    memset(&info, 0, sizeof info);
    info.is_virtual = 0;
    info.is_abstract = 0;
    info.is_exposed = 1;
    info.is_runtime = 0;
    info.create_instance_func = nh_create_instance;
    info.free_instance_func = nh_free_instance;
    info.class_userdata = NULL;
    fn_register_class(g_library, g_cls_name, g_parent_name, &info);

    register_method("start", call_start, 3, args_start, start_types, tb, 1);
    register_method("feed", call_feed, 1, args_text, &ts,
                    GDEXTENSION_VARIANT_TYPE_NIL, 0);
    register_method("poll", call_poll, 0, NULL, NULL, ts, 1);
    register_method("alive", call_alive, 0, NULL, NULL, tb, 1);
    register_method("stop", call_stop, 0, NULL, NULL,
                    GDEXTENSION_VARIANT_TYPE_NIL, 0);
    g_registered = 1;
}

static void
nh_extension_deinit(void *p_userdata, GDExtensionInitializationLevel level)
{
    (void) p_userdata;
    (void) level;
}

#define NH_LOAD(field, name, type) field = (type) p_get_proc_address(name)

GDExtensionBool
nhhost_library_init(GDExtensionInterfaceGetProcAddress p_get_proc_address,
                    GDExtensionClassLibraryPtr p_library,
                    GDExtensionInitialization *r_initialization)
{
    g_library = p_library;
    NH_LOAD(fn_register_class, "classdb_register_extension_class6",
            GDExtensionInterfaceClassdbRegisterExtensionClass6);
    NH_LOAD(fn_register_method, "classdb_register_extension_class_method",
            GDExtensionInterfaceClassdbRegisterExtensionClassMethod);
    NH_LOAD(fn_construct_object, "classdb_construct_object3",
            GDExtensionInterfaceClassdbConstructObject3);
    NH_LOAD(fn_set_instance, "object_set_instance",
            GDExtensionInterfaceObjectSetInstance);
    NH_LOAD(fn_sn_new, "string_name_new_with_utf8_chars",
            GDExtensionInterfaceStringNameNewWithUtf8Chars);
    NH_LOAD(fn_str_new, "string_new_with_utf8_chars",
            GDExtensionInterfaceStringNewWithUtf8Chars);
    NH_LOAD(fn_str_to_utf8, "string_to_utf8_chars",
            GDExtensionInterfaceStringToUtf8Chars);
    NH_LOAD(fn_variant_type, "variant_get_type",
            GDExtensionInterfaceVariantGetType);
    NH_LOAD(fn_to_type, "get_variant_to_type_constructor",
            GDExtensionInterfaceGetVariantToTypeConstructor);
    NH_LOAD(fn_from_type, "get_variant_from_type_constructor",
            GDExtensionInterfaceGetVariantFromTypeConstructor);
    NH_LOAD(fn_ptr_destructor, "variant_get_ptr_destructor",
            GDExtensionInterfaceVariantGetPtrDestructor);
    NH_LOAD(fn_new_nil, "variant_new_nil",
            GDExtensionInterfaceVariantNewNil);

    if (!fn_register_class || !fn_register_method || !fn_construct_object
        || !fn_set_instance || !fn_sn_new || !fn_str_new || !fn_str_to_utf8
        || !fn_variant_type || !fn_to_type || !fn_from_type || !fn_new_nil)
        return 0;

    g_from_bool = fn_from_type(GDEXTENSION_VARIANT_TYPE_BOOL);
    g_from_string = fn_from_type(GDEXTENSION_VARIANT_TYPE_STRING);
    g_to_string = fn_to_type(GDEXTENSION_VARIANT_TYPE_STRING);
    if (!g_from_bool || !g_from_string || !g_to_string)
        return 0;
    if (fn_ptr_destructor) {
        g_destroy_string = fn_ptr_destructor(GDEXTENSION_VARIANT_TYPE_STRING);
        g_destroy_sn =
            fn_ptr_destructor(GDEXTENSION_VARIANT_TYPE_STRING_NAME);
    }

    r_initialization->initialize = nh_extension_init;
    r_initialization->deinitialize = nh_extension_deinit;
    r_initialization->minimum_initialization_level =
        GDEXTENSION_INITIALIZATION_SCENE;
    r_initialization->userdata = NULL;
    return 1;
}
#endif /* NH_STANDALONE_MAIN */
#endif /* __linux__ || __ANDROID__ */
