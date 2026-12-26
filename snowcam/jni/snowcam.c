#include <jni.h>
#include <android/native_window_jni.h>
#include <android/bitmap.h>
#include <android/log.h>
#include <linux/videodev2.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <fcntl.h>
#include <poll.h>
#include <unistd.h>
#include <pthread.h>
#include <string.h>
#include <errno.h>
#include <stdlib.h>
#include <stdint.h>

#define LOG_TAG "SnowCam"
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, LOG_TAG, __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, LOG_TAG, __VA_ARGS__)

#define CAM_DEV "/dev/video0"
#define CAM_W 1280
#define CAM_H 720
#define NBUF 4

static pthread_t g_thread;
static _Atomic int g_running = 0;
static int g_started = 0;
static ANativeWindow *g_win = NULL;
static pthread_mutex_t g_lock = PTHREAD_MUTEX_INITIALIZER;
static uint8_t *g_last = NULL;
static int g_has_frame = 0;

static int xioctl(int fd, unsigned long req, void *arg)
{
    int r;
    do { r = ioctl(fd, req, arg); } while (r == -1 && errno == EINTR);
    return r;
}

static inline uint8_t clamp8(int v)
{
    return v < 0 ? 0 : (v > 255 ? 255 : (uint8_t)v);
}

static void nv12_to_portrait(const uint8_t *src, uint8_t *dst, unsigned pitch)
{
    const uint8_t *uv = src + pitch * CAM_H;
    for (int tile = 0; tile < CAM_W; tile += 32) {
      for (int row = CAM_H - 1; row >= 0; row--) {
        const uint8_t *yrow = src + row * pitch;
        const uint8_t *uvrow = uv + (row / 2) * pitch;
        for (int i = tile; i < tile + 32 && i < CAM_W; i += 2) {
            int u = uvrow[i] - 128;
            int v = uvrow[i + 1] - 128;
            for (int k = 0; k < 2; k++) {
                uint8_t *out = dst + ((i + k) * CAM_H + CAM_H - 1 - row) * 4;
                int c = yrow[i + k] - 16;
                int r = (298 * c + 409 * v + 128) >> 8;
                int g = (298 * c - 100 * u - 208 * v + 128) >> 8;
                int b = (298 * c + 516 * u + 128) >> 8;
                out[0] = clamp8(r);
                out[1] = clamp8(g);
                out[2] = clamp8(b);
                out[3] = 255;
            }
        }
      }
    }
}

static void *cam_thread(void *arg)
{
    (void)arg;
    int fd = open(CAM_DEV, O_RDWR | O_NONBLOCK);
    if (fd < 0) {
        LOGE("open %s: %s", CAM_DEV, strerror(errno));
        return NULL;
    }

    struct v4l2_format fmt;
    memset(&fmt, 0, sizeof(fmt));
    fmt.type = V4L2_BUF_TYPE_VIDEO_CAPTURE;
    fmt.fmt.pix.width = CAM_W;
    fmt.fmt.pix.height = CAM_H;
    fmt.fmt.pix.pixelformat = V4L2_PIX_FMT_NV12;
    fmt.fmt.pix.field = V4L2_FIELD_NONE;
    if (xioctl(fd, VIDIOC_S_FMT, &fmt) < 0) {
        LOGE("S_FMT: %s", strerror(errno));
        close(fd);
        return NULL;
    }
    LOGI("S_FMT %ux%u pitch=%u", fmt.fmt.pix.width, fmt.fmt.pix.height, fmt.fmt.pix.bytesperline);
    unsigned pitch = fmt.fmt.pix.bytesperline ?: CAM_W;
    if (fmt.fmt.pix.width != CAM_W || fmt.fmt.pix.height != CAM_H ||
        fmt.fmt.pix.pixelformat != V4L2_PIX_FMT_NV12 || pitch < CAM_W) {
        LOGE("unsupported camera format");
        close(fd);
        return NULL;
    }

    struct v4l2_requestbuffers req;
    memset(&req, 0, sizeof(req));
    req.count = NBUF;
    req.type = V4L2_BUF_TYPE_VIDEO_CAPTURE;
    req.memory = V4L2_MEMORY_MMAP;
    if (xioctl(fd, VIDIOC_REQBUFS, &req) < 0) {
        LOGE("REQBUFS: %s", strerror(errno));
        close(fd);
        return NULL;
    }

    struct { void *p; size_t len; } bufs[NBUF];
    memset(bufs, 0, sizeof(bufs));
    unsigned n = req.count < NBUF ? req.count : NBUF;
    for (unsigned i = 0; i < n; i++) {
        struct v4l2_buffer b;
        memset(&b, 0, sizeof(b));
        b.type = V4L2_BUF_TYPE_VIDEO_CAPTURE;
        b.memory = V4L2_MEMORY_MMAP;
        b.index = i;
        if (xioctl(fd, VIDIOC_QUERYBUF, &b) < 0) {
            LOGE("QUERYBUF: %s", strerror(errno));
            close(fd);
            return NULL;
        }
        bufs[i].len = b.length;
        bufs[i].p = mmap(NULL, b.length, PROT_READ | PROT_WRITE, MAP_SHARED, fd, b.m.offset);
        if (bufs[i].p == MAP_FAILED) {
            LOGE("mmap: %s", strerror(errno));
            close(fd);
            return NULL;
        }
    }

    for (unsigned i = 0; i < n; i++) {
        struct v4l2_buffer b;
        memset(&b, 0, sizeof(b));
        b.type = V4L2_BUF_TYPE_VIDEO_CAPTURE;
        b.memory = V4L2_MEMORY_MMAP;
        b.index = i;
        if (xioctl(fd, VIDIOC_QBUF, &b) < 0) {
            LOGE("QBUF: %s", strerror(errno));
            close(fd);
            return NULL;
        }
    }

    enum v4l2_buf_type type = V4L2_BUF_TYPE_VIDEO_CAPTURE;
    if (xioctl(fd, VIDIOC_STREAMON, &type) < 0) {
        LOGE("STREAMON: %s", strerror(errno));
        close(fd);
        return NULL;
    }
    LOGI("streaming");
    if (g_win) ANativeWindow_setBuffersGeometry(g_win, CAM_H, CAM_W, WINDOW_FORMAT_RGBA_8888);

    uint8_t *rgba = malloc((size_t)CAM_W * CAM_H * 4);
    long frames = 0;
    while (rgba && g_running) {
        struct pollfd pfd = { .fd = fd, .events = POLLIN };
        int pr = poll(&pfd, 1, 300);
        if (pr <= 0) continue;

        struct v4l2_buffer b;
        memset(&b, 0, sizeof(b));
        b.type = V4L2_BUF_TYPE_VIDEO_CAPTURE;
        b.memory = V4L2_MEMORY_MMAP;
        if (xioctl(fd, VIDIOC_DQBUF, &b) < 0) {
            if (errno == EAGAIN) continue;
            LOGE("DQBUF: %s", strerror(errno));
            break;
        }

        if (b.index >= n || bufs[b.index].len < (size_t)pitch * CAM_H * 3 / 2) break;
        nv12_to_portrait(bufs[b.index].p, rgba, pitch);
        if (frames == 0) LOGI("first frame seq=%u", b.sequence);

        pthread_mutex_lock(&g_lock);
        memcpy(g_last, rgba, (size_t)CAM_W * CAM_H * 4);
        g_has_frame = 1;
        pthread_mutex_unlock(&g_lock);

        if (g_win && g_running) {
            ANativeWindow_Buffer wb;
            if (ANativeWindow_lock(g_win, &wb, NULL) == 0) {
                uint8_t *dst = (uint8_t *)wb.bits;
                int rows = CAM_W < wb.height ? CAM_W : wb.height;
                int cols = CAM_H < wb.width ? CAM_H : wb.width;
                for (int j = 0; j < rows; j++)
                    memcpy(dst + (size_t)j * wb.stride * 4, rgba + (size_t)j * CAM_H * 4,
                           (size_t)cols * 4);
                ANativeWindow_unlockAndPost(g_win);
            }
        }
        xioctl(fd, VIDIOC_QBUF, &b);
        frames++;
    }
    xioctl(fd, VIDIOC_STREAMOFF, &type);
    free(rgba);
    for (unsigned i = 0; i < n; i++)
        if (bufs[i].p && bufs[i].p != MAP_FAILED) munmap(bufs[i].p, bufs[i].len);
    close(fd);
    LOGI("stopped after %ld frames", frames);
    return NULL;
}

JNIEXPORT void JNICALL Java_com_snowcastle_snowcam_MainActivity_nativeStart(JNIEnv *env, jclass cls, jobject surface)
{
    (void)cls;
    if (g_started) return;
    g_win = ANativeWindow_fromSurface(env, surface);
    if (!g_win) {
        LOGE("ANativeWindow_fromSurface failed");
        return;
    }
    if (!g_last) g_last = malloc((size_t)CAM_W * CAM_H * 4);
    if (!g_last) {
        ANativeWindow_release(g_win);
        g_win = NULL;
        return;
    }
    g_has_frame = 0;
    g_running = 1;
    if (pthread_create(&g_thread, NULL, cam_thread, NULL) != 0) {
        LOGE("pthread_create failed");
        g_running = 0;
        ANativeWindow_release(g_win);
        g_win = NULL;
        return;
    }
    g_started = 1;
}

JNIEXPORT void JNICALL Java_com_snowcastle_snowcam_MainActivity_nativeStop(JNIEnv *env, jclass cls)
{
    (void)env; (void)cls;
    if (!g_started) return;
    g_running = 0;
    pthread_join(g_thread, NULL);
    g_started = 0;
    if (g_win) {
        ANativeWindow_release(g_win);
        g_win = NULL;
    }
}

JNIEXPORT jboolean JNICALL Java_com_snowcastle_snowcam_MainActivity_nativeGetFrame(JNIEnv *env, jclass cls, jobject bmp, jint w, jint h)
{
    (void)cls;
    if (!g_started || w != CAM_H || h != CAM_W) return JNI_FALSE;
    AndroidBitmapInfo info;
    if (AndroidBitmap_getInfo(env, bmp, &info) != 0) return JNI_FALSE;
    if (info.format != ANDROID_BITMAP_FORMAT_RGBA_8888) return JNI_FALSE;
    void *px = NULL;
    if (AndroidBitmap_lockPixels(env, bmp, &px) != 0) return JNI_FALSE;
    jboolean ok = JNI_FALSE;
    pthread_mutex_lock(&g_lock);
    if (g_has_frame && g_last) {
        for (int row = 0; row < CAM_W; row++)
            memcpy((uint8_t *)px + (size_t)row * info.stride, g_last + (size_t)row * CAM_H * 4,
                   (size_t)CAM_H * 4);
        ok = JNI_TRUE;
    }
    pthread_mutex_unlock(&g_lock);
    AndroidBitmap_unlockPixels(env, bmp);
    return ok;
}
