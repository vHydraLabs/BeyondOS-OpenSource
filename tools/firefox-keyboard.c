/* Firefox crea un segundo wl_keyboard y el compositor de Qt 6.4 solo manda las teclas al último,
 * así que la ventana no recibe nada. Solo el primer wl_seat (el de GTK) conserva su oyente. */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <string.h>

struct wl_proxy;
const char *wl_proxy_get_class(struct wl_proxy *);

int wl_proxy_add_listener(struct wl_proxy *proxy, void (**implementation)(void), void *data)
{
    static int (*real)(struct wl_proxy *, void (**)(void), void *);
    static int seats;
    if (!real)
        real = (int (*)(struct wl_proxy *, void (**)(void), void *))dlsym(RTLD_NEXT, "wl_proxy_add_listener");
    if (!strcmp(wl_proxy_get_class(proxy), "wl_seat") && seats++)
        return 0;
    return real(proxy, implementation, data);
}
