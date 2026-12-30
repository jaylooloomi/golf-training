#ifndef GOLF_TRACKER_H
#define GOLF_TRACKER_H
#ifdef __cplusplus
extern "C" {
#endif
typedef struct GTTracker GTTracker;
// One state per fixed, upright camera. Each row contains at least width bytes.
GTTracker *gt_create(int width, int height);
void gt_destroy(GTTracker *tracker);
// Supply monotonically increasing presentation times in seconds and full range Y.
// 0: no observation, 1: observed flight, 2: new hit and first observation.
// x/y use pixel centres from the upper left. Outputs are valid only for 1 or 2.
int gt_step(GTTracker *tracker, const unsigned char *luma, int stride,
            double timestamp, float *x, float *y);
// Optional lazy conversion. Before reading luma, call fill for the upright
// rectangle [l,r) x [t,b). The callback and its context are synchronous.
typedef void (*GTFill)(void *context, int l, int t, int r, int b);
int gt_step_lazy(GTTracker *tracker, unsigned char *luma, int stride,
                 double timestamp, float *x, float *y, GTFill fill, void *context);
// Last address position in pixels, for offline calibration experiments.
int gt_origin(const GTTracker *tracker, float *x, float *y);
#ifdef __cplusplus
}
#endif
#endif
