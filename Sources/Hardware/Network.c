#include "Hardware.h"
#include <net/if.h>
#include <net/route.h>
#include <sys/sysctl.h>
#include <stdlib.h>
#include <string.h>

bool interfaceBytes(unsigned index, uint64_t *received, uint64_t *sent) {
    int mib[] = {CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, (int)index};
    size_t length = 0;
    if (!index || sysctl(mib,6,NULL,&length,NULL,0) || !length) return false;
    char *bytes = malloc(length);
    if (!bytes) return false;
    bool found = false;
    if (!sysctl(mib,6,bytes,&length,NULL,0)) {
        for (size_t p=0; p+sizeof(struct if_msghdr)<=length;) {
            struct if_msghdr h;
            memcpy(&h,bytes+p,sizeof(h));
            if (!h.ifm_msglen || h.ifm_msglen > length-p) break;
            if (h.ifm_type == RTM_IFINFO2 && h.ifm_index == index &&
                h.ifm_msglen >= sizeof(struct if_msghdr2)) {
                struct if_msghdr2 info;
                memcpy(&info,bytes+p,sizeof(info));
                *received = info.ifm_data.ifi_ibytes;
                *sent = info.ifm_data.ifi_obytes;
                found = true;
                break;
            }
            p += h.ifm_msglen;
        }
    }
    free(bytes);
    return found;
}
