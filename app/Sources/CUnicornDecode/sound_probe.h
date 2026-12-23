/* A measurement, not a feature: what sound each quality of a stream
   carries. Once a launch, on a thread of its
   own, about ten seconds of each. Logs codec, rate, channels and bit rate; never an address. */
#include <pthread.h>
#include <stdatomic.h>
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>

typedef struct { char *path; AVDictionary *options; } SoundProbe;

static void *probe_sound(void *arg) {
    SoundProbe *job = arg;
    AVFormatContext *f = NULL;
    AVPacket *packet = av_packet_alloc();

    if (!packet || avformat_open_input(&f, job->path, NULL, &job->options) < 0 ||
        avformat_find_stream_info(f, NULL) < 0) {
        fprintf(stdout, "[sound] probe: the stream could not be opened\n");
        goto done;
    }

    /* Every quality's first sound, up to eight of them. */
    enum { MOST = 8 };
    int stream[MOST], height[MOST], count = 0;
    for (unsigned i = 0; i < f->nb_programs && count < MOST; i++) {
        const AVProgram *p = f->programs[i];
        int audio = -1, h = 0;
        for (unsigned k = 0; k < p->nb_stream_indexes; k++) {
            const AVCodecParameters *c = f->streams[p->stream_index[k]]->codecpar;
            if (c->codec_type == AVMEDIA_TYPE_AUDIO && audio < 0) audio = (int)p->stream_index[k];
            if (c->codec_type == AVMEDIA_TYPE_VIDEO && c->height > h) h = c->height;
        }
        if (audio < 0) continue;
        stream[count] = audio; height[count] = h; count++;
    }
    if (!count) {
        fprintf(stdout, "[sound] probe: one quality only, nothing to choose\n");
        goto done;
    }

    for (unsigned i = 0; i < f->nb_streams; i++) {
        f->streams[i]->discard = AVDISCARD_ALL;
        for (int n = 0; n < count; n++)
            if ((int)i == stream[n]) f->streams[i]->discard = AVDISCARD_DEFAULT;
    }

    long long bytes[MOST] = {0};
    double first[MOST], last[MOST] = {0};
    for (int n = 0; n < count; n++) first[n] = -1;
    for (int read = 0; read < 40000 && av_read_frame(f, packet) >= 0; read++) {
        int full = 0;
        for (int n = 0; n < count; n++) {
            if (packet->stream_index == stream[n] && packet->pts != AV_NOPTS_VALUE) {
                double unit = av_q2d(f->streams[stream[n]]->time_base);
                if (first[n] < 0) first[n] = packet->pts * unit;
                bytes[n] += packet->size;
                last[n] = (packet->pts + packet->duration) * unit;
            }
            if (first[n] >= 0 && last[n] - first[n] >= 10) full++;
        }
        av_packet_unref(packet);
        if (full == count) break;
    }

    for (int n = 0; n < count; n++) {
        const AVCodecParameters *c = f->streams[stream[n]]->codecpar;
        const char *profile = avcodec_profile_name(c->codec_id, c->profile);
        double seconds = last[n] - first[n];
        fprintf(stdout, "[sound] probe: quality %dp: %s %s %d Hz %d ch %.0f kbit/s (%.0f s)\n",
                height[n], avcodec_get_name(c->codec_id), profile ? profile : "",
                c->sample_rate, c->ch_layout.nb_channels,
                seconds > 0 ? bytes[n] * 8 / seconds / 1000 : 0, seconds);
    }

done:
    fflush(stdout); /* stdout: stderr's lines are written over in the log file */
    av_packet_free(&packet);
    avformat_close_input(&f);
    av_dict_free(&job->options);
    free(job->path);
    free(job);
    return NULL;
}

static void probe_sound_once(const char *path, const AVDictionary *options) {
    static atomic_flag done = ATOMIC_FLAG_INIT;
    if (atomic_flag_test_and_set(&done)) return;
    SoundProbe *job = calloc(1, sizeof(*job));
    if (!job) return;
    job->path = strdup(path);
    av_dict_copy(&job->options, options, 0);
    pthread_t thread;
    if (job->path && !pthread_create(&thread, NULL, probe_sound, job)) {
        pthread_detach(thread);
        return;
    }
    av_dict_free(&job->options);
    free(job->path);
    free(job);
}
