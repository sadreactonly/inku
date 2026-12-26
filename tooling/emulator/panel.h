#ifndef INK_PANEL_H
#define INK_PANEL_H
#include <linux/types.h>
enum { W = 1272, H = 1696, FB_BYTES = 2*W*H };
// ARM32 MXCFB_SEND_UPDATE_MTK layout from Sangria include/linux/hwtcon_ioctl_cmd.h.
struct update {
    __u32 top, left, width, height, waveform, mode, marker;
    __u32 temp, flags, dither, quant, alternate[7], swipe[2], history[4];
};
struct tap { __s32 x, y; };
#define INK_SEND _IOW('F', 0x2e, struct update)
struct marker_data { __u32 marker, collision; };
#define INK_SUBMITTED _IOW('F', 0x37, __u32)
#define INK_COMPLETE _IOWR('F', 0x2f, struct marker_data)
#define INK_SET_FLAGS _IOW('F', 0x3b, __u32)
#define INK_GET_FLAGS _IOWR('F', 0x3c, __u32)
#define INK_CAPTURED _IO('I', 3)
#define INK_ACK _IO('I', 1)
#define INK_TAP _IOW('I', 2, struct tap)
#endif
