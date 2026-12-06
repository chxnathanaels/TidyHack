// NetStats.c — 64-bit byte counters (if_data64 via NET_RT_IFLIST2), so totals don't wrap at 4 GB.
#include "TidyBridge.h"
#include <sys/types.h>
#include <sys/socket.h>
#include <sys/sysctl.h>
#include <net/if.h>
#include <net/route.h>
#include <stdlib.h>

int tidy_net_totals(uint64_t *inBytes, uint64_t *outBytes) {
    int mib[6] = { CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0 };
    size_t len = 0;
    if (sysctl(mib, 6, NULL, &len, NULL, 0) < 0 || len == 0) return 0;
    char *buf = malloc(len);
    if (!buf) return 0;
    if (sysctl(mib, 6, buf, &len, NULL, 0) < 0) { free(buf); return 0; }
    uint64_t ib = 0, ob = 0;
    for (char *p = buf; p < buf + len; ) {
        struct if_msghdr *ifm = (struct if_msghdr *)p;
        if (ifm->ifm_msglen == 0) break;
        if (ifm->ifm_type == RTM_IFINFO2) {
            struct if_msghdr2 *m2 = (struct if_msghdr2 *)ifm;
            if ((m2->ifm_flags & IFF_UP) && !(m2->ifm_flags & IFF_LOOPBACK)) {
                ib += m2->ifm_data.ifi_ibytes;
                ob += m2->ifm_data.ifi_obytes;
            }
        }
        p += ifm->ifm_msglen;
    }
    free(buf);
    *inBytes = ib;
    *outBytes = ob;
    return 1;
}
