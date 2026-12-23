/* A measurement, not a feature: what sound the lowest and the highest quality of a stream
   carry (AVPlayer, the sound of a playlist, takes the lowest). Once a launch, on a thread of its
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

    /* The lowest and the highest bit rate's quality, and each one's first sound. */
    int stream[2] = {-1, -1}, height[2] = {0, 0};
    long long rate[2] = {0, 0};
    for (unsigned i = 0; i < f->nb_programs; i++) {
        const AVProgram *p = f->programs[i];
        const AVDictionaryEntry *e = av_dict_get(p->metadata, "variant_bitrate", NULL, 0);
        long long r = e ? atoll(e->value) : 0;
        int audio = -1, h = 0;
        for (unsigned k = 0; k < p->nb_stream_indexes; k++) {
            const AVCodecParameters *c = f->streams[p->stream_index[k]]->codecpar;
            if (c->codec_type == AVMEDIA_TYPE_AUDIO && audio < 0) audio = (int)p->stream_index[k];
            if (c->codec_type == AVMEDIA_TYPE_VIDEO && c->height > h) h = c->height;
        }
        if (audio < 0) continue;
        if (stream[0] < 0 || r < rate[0]) { stream[0] = audio; rate[0] = r; height[0] = h; }
        if (stream[1] < 0 || r >= rate[1]) { stream[1] = audio; rate[1] = r; height[1] = h; }
    }
    if (stream[0] < 0) {
        fprintf(stdout, "[sound] probe: one quality only, nothing to choose\n");
        goto done;
    }
    if (stream[0] == stream[1]) {
        fprintf(stdout, "[sound] probe: every quality shares one sound track\n");
        goto done;
    }

    for (unsigned i = 0; i < f->nb_streams; i++)
        f->streams[i]->discard = (int)i == stream[0] || (int)i == stream[1]
            ? AVDISCARD_DEFAULT : AVDISCARD_ALL;

    long long bytes[2] = {0, 0};
    double first[2] = {-1, -1}, last[2] = {0, 0};
    for (int read = 0; read < 20000 && av_read_frame(f, packet) >= 0; read++) {
        for (int n = 0; n < 2; n++) {
            if (packet->stream_index != stream[n] || packet->pts == AV_NOPTS_VALUE) continue;
            double unit = av_q2d(f->streams[stream[n]]->time_base);
            if (first[n] < 0) first[n] = packet->pts * unit;
            bytes[n] += packet->size;
            last[n] = (packet->pts + packet->duration) * unit;
        }
        av_packet_unref(packet);
        if (first[0] >= 0 && first[1] >= 0 && last[0] - first[0] >= 10 && last[1] - first[1] >= 10) break;
    }

    for (int n = 0; n < 2; n++) {
        const AVCodecParameters *c = f->streams[stream[n]]->codecpar;
        const char *profile = avcodec_profile_name(c->codec_id, c->profile);
        double seconds = last[n] - first[n];
        fprintf(stdout, "[sound] probe: %s quality (%dp): %s %s %d Hz %d ch %.0f kbit/s (%.0f s)\n",
                n ? "highest" : "lowest", height[n], avcodec_get_name(c->codec_id), profile ? profile : "",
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
