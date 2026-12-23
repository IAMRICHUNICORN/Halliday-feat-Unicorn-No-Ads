#include "unicorn_decode.h"
#include <libavformat/avformat.h>
#include <libavcodec/avcodec.h>
#include <libavutil/opt.h>
#include <libavutil/pixdesc.h>
#include <libswscale/swscale.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <math.h>
#include "sound_probe.h"

struct UVRDecoder {
    AVFormatContext *fmt;
    AVCodecContext *codec;
    AVFrame *frame;
    AVPacket *packet;
    struct SwsContext *sws;
    CVPixelBufferPoolRef pool;

    int stream;
    int eof;
    int pending;
    int width;
    int height;

    OSType pixelType;

    int heights[16]; /* a master playlist's qualities */
    int nheights;

    double origin;
    double fps;
    double nextPTS;
};

int uvr_is_playlist(const UVRDecoder *d) {
    return d && d->fmt && d->fmt->iformat && !strcmp(d->fmt->iformat->name, "hls");
}

int uvr_quality(const UVRDecoder *d, int index) {
    return d && index >= 0 && index < d->nheights ? d->heights[index] : 0;
}

int uvr_width(const UVRDecoder *d) { return d && d->codec ? d->codec->width : 0; }
int uvr_height(const UVRDecoder *d) { return d && d->codec ? d->codec->height : 0; }

double uvr_duration(const UVRDecoder *d) {
    if (!d || !d->fmt || d->fmt->duration <= 0) return 0; /* AV_NOPTS_VALUE is negative */
    return (double)d->fmt->duration / AV_TIME_BASE;
}

int uvr_has_sound(const UVRDecoder *d) {
    if (!d || !d->fmt) return 0;
    for (unsigned i = 0; i < d->fmt->nb_streams; i++)
        if (d->fmt->streams[i]->codecpar->codec_type == AVMEDIA_TYPE_AUDIO) return 1;
    return 0;
}

const char *uvr_sound_codec(const UVRDecoder *d) {
    if (d && d->fmt)
        for (unsigned i = 0; i < d->fmt->nb_streams; i++)
            if (d->fmt->streams[i]->codecpar->codec_type == AVMEDIA_TYPE_AUDIO)
                return avcodec_get_name(d->fmt->streams[i]->codecpar->codec_id);
    return "none";
}

void uvr_close(UVRDecoder *d) {
    if (!d) return;

    if (d->pool)
        CVPixelBufferPoolRelease(d->pool);

    sws_freeContext(d->sws);
    av_packet_free(&d->packet);
    av_frame_free(&d->frame);
    avcodec_free_context(&d->codec);
    avformat_close_input(&d->fmt);

    free(d);
}

/* Why the last open on this thread failed: the reason, never the address. */
static _Thread_local char last_error[AV_ERROR_MAX_STRING_SIZE];

const char *uvr_error(void) { return last_error; }

/* A master playlist names one playlist per quality. FFmpeg would probe every one of them
   before it starts, so the largest picture's is picked here. 0 when `path` isn't a master. */
static int largest_variant(const char *path, const AVDictionary *options,
                           int max_height, char *out, size_t size,
                           int *heights, int *nheights) {
    AVDictionary *copy = NULL;
    AVIOContext *io = NULL;
    av_dict_copy(&copy, options, 0);
    int r = avio_open2(&io, path, AVIO_FLAG_READ, NULL, &copy);
    av_dict_free(&copy);
    if (r < 0) return 0;

    static const int room = 1 << 17;
    char *text = av_mallocz(room);
    int length = 0;
    while (text && length < room - 1) {
        int n = avio_read(io, (unsigned char *)text + length, room - 1 - length);
        if (n <= 0) break;
        length += n;
    }

    /* Relative names are relative to where a redirect led. */
    uint8_t *location = NULL;
    av_opt_get(io, "location", AV_OPT_SEARCH_CHILDREN, &location);
    const char *base = location && *location ? (const char *)location : path;

    int64_t best = 0, pixels = 0;
    int height = 0;
    char chosen[4096] = {0};
    char *save = NULL;
    for (char *line = text ? strtok_r(text, "\r\n", &save) : NULL; line;
         line = strtok_r(NULL, "\r\n", &save)) {
        if (!strncmp(line, "#EXT-X-STREAM-INF:", 18)) {
            int w = 0, h = 0;
            const char *at = strstr(line, "RESOLUTION=");
            pixels = at && sscanf(at + 11, "%dx%d", &w, &h) == 2
                ? (int64_t)w * h : 0;
            height = pixels ? h : 0;
            int known = !height;
            for (int i = 0; i < *nheights; i++)
                if (heights[i] == height) known = 1;
            if (!known && *nheights < 16) heights[(*nheights)++] = height;
        } else if (line[0] != '#') {
            if (pixels > best && (max_height <= 0 || height <= max_height) &&
                strlen(line) < sizeof(chosen)) {
                best = pixels;
                strcpy(chosen, line);
            }
            pixels = 0;
        }
    }

    int written = 0;
    const char *host = strstr(base, "://");
    if (*chosen && host) {
        host += 3;
        size_t end = strcspn(base, "?#");
        size_t root = (size_t)(host - base) + strcspn(host, "/?#");
        if (!strncmp(chosen, "http://", 7) || !strncmp(chosen, "https://", 8)) {
            written = snprintf(out, size, "%s", chosen);
        } else if (chosen[0] == '/' && chosen[1] == '/') {
            written = snprintf(out, size, "%.*s%s", (int)(host - base - 2), base, chosen);
        } else if (chosen[0] == '/') {
            written = snprintf(out, size, "%.*s%s", (int)root, base, chosen);
        } else if (!strstr(chosen, "://")) {
            while (end > root && base[end - 1] != '/') end--;
            written = snprintf(out, size, "%.*s%s%s", (int)end, base,
                               end > root ? "" : "/", chosen);
        }
    }

    av_free(location);
    av_free(text);
    avio_closep(&io);
    return written > 0 && (size_t)written < size;
}

UVRDecoder *uvr_open(const char *path, int force) {
    return uvr_open_web(path, force, NULL, NULL, NULL, 0);
}

UVRDecoder *uvr_open_web(
    const char *path, int force, const char *user_agent,
    const char *headers, const char *cookies, int max_height
) {
    UVRDecoder *d = calloc(1, sizeof(*d));

    if (!d) return NULL;

    AVDictionary *options = NULL;
    char variant[8192];
    last_error[0] = 0;

    if (!strncmp(path, "http://", 7) || !strncmp(path, "https://", 8)) {
        /* Nothing the server answers may make FFmpeg read a local file. */
        av_dict_set(&options, "protocol_whitelist", "http,https,tcp,tls,crypto", 0);
        av_dict_set(&options, "tls_verify", "1", 0);
        av_dict_set(&options, "rw_timeout", "15000000", 0);
        /* A dropped file is taken up again. Never a playlist: one sent without its length
           ends like a dropped connection, and FFmpeg would fetch it again for ever. */
        if (!strstr(path, ".m3u8")) {
            av_dict_set(&options, "reconnect", "1", 0);
            av_dict_set(&options, "reconnect_delay_max", "4", 0);
        }
        if (user_agent && *user_agent)
            av_dict_set(&options, "user_agent", user_agent, 0);
        if (headers && *headers)
            av_dict_set(&options, "headers", headers, 0);
        /* FFmpeg sends each only to its own domain, after redirects too. */
        if (cookies && *cookies)
            av_dict_set(&options, "cookies", cookies, 0);
        if (strstr(path, ".m3u8"))
            probe_sound_once(path, options);
        if (strstr(path, ".m3u8") &&
            largest_variant(path, options, max_height, variant, sizeof(variant),
                            d->heights, &d->nheights))
            path = variant;
    }

    int opened = avformat_open_input(&d->fmt, path, NULL, &options);
    av_dict_free(&options);

    if (opened >= 0)
        opened = avformat_find_stream_info(d->fmt, NULL);

    if (opened < 0) {
        av_strerror(opened, last_error, sizeof(last_error));
        fprintf(stderr, "[libav] %s\n", last_error);
        goto fail;
    }

    d->stream = av_find_best_stream(
        d->fmt, AVMEDIA_TYPE_VIDEO,
        -1, -1, NULL, 0
    );

    if (d->stream < 0) goto fail;

    /* A playlist offers one stream per quality: take the largest picture and discard the
       rest, so they are not downloaded. */
    if (uvr_is_playlist(d)) {
        int64_t best = 0;
        for (unsigned i = 0; i < d->fmt->nb_streams; i++) {
            const AVCodecParameters *p = d->fmt->streams[i]->codecpar;
            int64_t pixels = (int64_t)p->width * p->height;
            if (p->codec_type == AVMEDIA_TYPE_VIDEO && pixels > best) {
                best = pixels;
                d->stream = (int)i;
            }
        }
        for (unsigned i = 0; i < d->fmt->nb_streams; i++)
            if ((int)i != d->stream)
                d->fmt->streams[i]->discard = AVDISCARD_ALL;
    }

    AVStream *st = d->fmt->streams[d->stream];

    enum AVCodecID id = st->codecpar->codec_id;

    int needsSoftware =
        id == AV_CODEC_ID_AV1 ||
        (id == AV_CODEC_ID_H264 &&
         (st->codecpar->width > 4096 ||
          st->codecpar->height > 4096));

    if (!force && !needsSoftware) {
        uvr_close(d);
        return NULL;
    }

    const AVCodec *decoder = NULL;

    if (id == AV_CODEC_ID_AV1)
        decoder = avcodec_find_decoder_by_name("libdav1d");

    if (!decoder)
        decoder = avcodec_find_decoder(id);

    if (!decoder) goto fail;

    d->codec = avcodec_alloc_context3(decoder);

    if (!d->codec) goto fail;

    if (avcodec_parameters_to_context(
        d->codec, st->codecpar
    ) < 0) goto fail;

    d->codec->thread_count = 6;
    d->codec->pkt_timebase = st->time_base;

    if (avcodec_open2(d->codec, decoder, NULL) < 0)
        goto fail;

    d->frame = av_frame_alloc();
    d->packet = av_packet_alloc();

    if (!d->frame || !d->packet)
        goto fail;

    AVRational rate = av_guess_frame_rate(
        d->fmt, st, NULL
    );

    d->fps = av_q2d(rate);

    if (!isfinite(d->fps) || d->fps <= 0)
        d->fps = 60.0;

    d->origin =
        d->fmt->start_time != AV_NOPTS_VALUE
        ? (double)d->fmt->start_time / AV_TIME_BASE
        : st->start_time != AV_NOPTS_VALUE
          ? st->start_time * av_q2d(st->time_base)
          : 0.0;

    fprintf(stderr,
        "[libav] opened %s %dx%d %.3f fps\n",
        decoder->name,
        d->codec->width,
        d->codec->height,
        d->fps
    );

    return d;

fail:
    fprintf(stderr, "[libav] open failed\n");
    uvr_close(d);
    return NULL;
}

int uvr_seek(UVRDecoder *d, double seconds) {
    if (!d || !isfinite(seconds))
        return -1;

    AVStream *st = d->fmt->streams[d->stream];

    int64_t timestamp = llround(
        (seconds + d->origin) /
        av_q2d(st->time_base)
    );

    int r = av_seek_frame(
        d->fmt, d->stream,
        timestamp, AVSEEK_FLAG_BACKWARD
    );

    if (r >= 0) {
        avcodec_flush_buffers(d->codec);

        av_packet_unref(d->packet);
        av_frame_unref(d->frame);

        d->pending = 0;
        d->eof = 0;
        d->nextPTS = seconds;
    }

    return r;
}

static int prepare_pool(
    UVRDecoder *d, int w, int h, OSType type
) {
    if (d->pool && d->width == w &&
        d->height == h && d->pixelType == type)
        return 0;

    if (d->pool) {
        CVPixelBufferPoolRelease(d->pool);
        d->pool = NULL;
    }

    CFMutableDictionaryRef attrs =
        CFDictionaryCreateMutable(
            NULL, 0,
            &kCFTypeDictionaryKeyCallBacks,
            &kCFTypeDictionaryValueCallBacks
        );

    if (!attrs) return -1;

    int32_t pixel = (int32_t)type;

    CFNumberRef wn = CFNumberCreate(
        NULL, kCFNumberIntType, &w
    );

    CFNumberRef hn = CFNumberCreate(
        NULL, kCFNumberIntType, &h
    );

    CFNumberRef pn = CFNumberCreate(
        NULL, kCFNumberSInt32Type, &pixel
    );

    CFDictionaryRef surface = CFDictionaryCreate(
        NULL, NULL, NULL, 0,
        &kCFTypeDictionaryKeyCallBacks,
        &kCFTypeDictionaryValueCallBacks
    );

    CFDictionarySetValue(
        attrs, kCVPixelBufferWidthKey, wn
    );

    CFDictionarySetValue(
        attrs, kCVPixelBufferHeightKey, hn
    );

    CFDictionarySetValue(
        attrs, kCVPixelBufferPixelFormatTypeKey, pn
    );

    CFDictionarySetValue(
        attrs,
        kCVPixelBufferMetalCompatibilityKey,
        kCFBooleanTrue
    );

    CFDictionarySetValue(
        attrs,
        kCVPixelBufferIOSurfacePropertiesKey,
        surface
    );

    CVReturn r = CVPixelBufferPoolCreate(
        NULL, NULL, attrs, &d->pool
    );

    CFRelease(wn);
    CFRelease(hn);
    CFRelease(pn);
    CFRelease(surface);
    CFRelease(attrs);

    if (r != kCVReturnSuccess)
        return -1;

    d->width = w;
    d->height = h;
    d->pixelType = type;

    return 0;
}

static CVPixelBufferRef convert_frame(
    UVRDecoder *d
) {
    AVFrame *f = d->frame;

    const AVPixFmtDescriptor *desc =
        av_pix_fmt_desc_get(f->format);

    int tenBit =
        desc && desc->comp[0].depth > 8;

    int full = f->color_range == AVCOL_RANGE_JPEG;

    OSType type = tenBit
        ? (full
           ? kCVPixelFormatType_420YpCbCr10BiPlanarFullRange
           : kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange)
        : (full
           ? kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
           : kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange);

    enum AVPixelFormat output = tenBit
        ? AV_PIX_FMT_P010LE
        : AV_PIX_FMT_NV12;

    if (prepare_pool(d, f->width, f->height, type) < 0)
        return NULL;

    d->sws = sws_getCachedContext(
        d->sws,
        f->width, f->height, f->format,
        f->width, f->height, output,
        SWS_FAST_BILINEAR,
        NULL, NULL, NULL
    );

    if (!d->sws) return NULL;

    CVPixelBufferRef pb = NULL;

    if (CVPixelBufferPoolCreatePixelBuffer(
        NULL, d->pool, &pb
    ) != kCVReturnSuccess)
        return NULL;

    if (CVPixelBufferLockBaseAddress(pb, 0)
        != kCVReturnSuccess) {
        CVPixelBufferRelease(pb);
        return NULL;
    }

    uint8_t *dst[4] = {
        CVPixelBufferGetBaseAddressOfPlane(pb, 0),
        CVPixelBufferGetBaseAddressOfPlane(pb, 1),
        NULL, NULL
    };

    int stride[4] = {
        (int)CVPixelBufferGetBytesPerRowOfPlane(pb, 0),
        (int)CVPixelBufferGetBytesPerRowOfPlane(pb, 1),
        0, 0
    };

    int r = sws_scale(
        d->sws,
        (const uint8_t *const *)f->data,
        f->linesize, 0, f->height,
        dst, stride
    );

    CVPixelBufferUnlockBaseAddress(pb, 0);

    if (r <= 0) {
        CVPixelBufferRelease(pb);
        return NULL;
    }

    CVBufferSetAttachment(
        pb,
        kCVImageBufferYCbCrMatrixKey,
        f->colorspace == AVCOL_SPC_BT2020_NCL
        ? kCVImageBufferYCbCrMatrix_ITU_R_2020
        : kCVImageBufferYCbCrMatrix_ITU_R_709_2,
        kCVAttachmentMode_ShouldPropagate
    );

    return pb;
}

CVPixelBufferRef uvr_next(
    UVRDecoder *d, double *pts
) {
    if (!d) return NULL;

    for (;;) {
        int r = avcodec_receive_frame(
            d->codec, d->frame
        );

        if (r == 0) {
            AVStream *st =
                d->fmt->streams[d->stream];

            int64_t ts =
                d->frame->best_effort_timestamp;

            *pts = ts != AV_NOPTS_VALUE
                ? ts * av_q2d(st->time_base)
                    - d->origin
                : d->nextPTS;

            d->nextPTS = *pts + 1.0 / d->fps;

            CVPixelBufferRef pb = convert_frame(d);

            av_frame_unref(d->frame);

            return pb;
        }

        if (r == AVERROR_EOF)
            return NULL;

        if (r != AVERROR(EAGAIN)) {
            fprintf(stderr,
                "[libav] receive error %d\n", r);
            return NULL;
        }

        if (!d->pending && !d->eof) {
            for (;;) {
                r = av_read_frame(
                    d->fmt, d->packet
                );

                if (r < 0) {
                    d->eof = 1;
                    break;
                }

                if (d->packet->stream_index ==
                    d->stream) {
                    d->pending = 1;
                    break;
                }

                av_packet_unref(d->packet);
            }
        }

        r = avcodec_send_packet(
            d->codec,
            d->pending ? d->packet : NULL
        );

        if (r == AVERROR(EAGAIN))
            continue;

        if (d->pending) {
            av_packet_unref(d->packet);
            d->pending = 0;
        }

        if (r < 0)
            return NULL;
    }
}
