// Optional build-time comparison with the extracted Amazon Linux 5.15 header.
#include <stddef.h>
#include <sys/ioctl.h>
#include <linux/hwtcon_ioctl_cmd.h>
#include "panel.h"
#define MATCH(a, b) _Static_assert((a) == (b), #a " differs from " #b)
#define FIELD(a,b) MATCH(offsetof(struct update,a),offsetof(struct mxcfb_update_data,b))
MATCH(INK_SEND, MXCFB_SEND_UPDATE);
MATCH(INK_SUBMITTED, MXCFB_WAIT_FOR_UPDATE_SUBMISSION);
MATCH(INK_COMPLETE, MXCFB_WAIT_FOR_UPDATE_COMPLETE);
MATCH(INK_SET_FLAGS, MXCFB_SET_UPDATE_FLAGS);
MATCH(INK_GET_FLAGS, MXCFB_GET_UPDATE_FLAGS);
MATCH(sizeof(struct update), sizeof(struct mxcfb_update_data));
FIELD(top, update_region.top);
FIELD(left, update_region.left);
FIELD(width, update_region.width);
FIELD(height, update_region.height);
FIELD(waveform, waveform_mode);
FIELD(mode, update_mode);
FIELD(marker, update_marker);
FIELD(flags, flags);
FIELD(swipe, swipe_data);
FIELD(history, hist_bw_waveform_mode);
