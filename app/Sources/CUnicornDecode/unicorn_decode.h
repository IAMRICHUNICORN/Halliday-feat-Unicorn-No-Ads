#ifndef UNICORN_DECODE_H
#define UNICORN_DECODE_H

#include <CoreVideo/CoreVideo.h>

typedef struct UVRDecoder UVRDecoder;

UVRDecoder *uvr_open(const char *path, int force);

/* A web address, with what the page would send. `headers`: "Name: value\r\n" lines;
   `cookies`: Set-Cookie lines separated by "\n". Any may be NULL. */
UVRDecoder *uvr_open_web(const char *path, int force, const char *user_agent,
                         const char *headers, const char *cookies, int max_height);
void uvr_close(UVRDecoder *d);

/* Why the last uvr_open on the calling thread failed; empty when FFmpeg gave no reason. */
const char *uvr_error(void);
int uvr_seek(UVRDecoder *d, double seconds);

/* HLS: AVFoundation lists no tracks for it, so the picture's size comes from here. */
int uvr_is_playlist(const UVRDecoder *d);
int uvr_width(const UVRDecoder *d);
int uvr_height(const UVRDecoder *d);
/* A master playlist's picture heights, in its order; 0 past the last one. */
int uvr_quality(const UVRDecoder *d, int index);

/* The length in seconds (0 when the file doesn't say), and whether it has a sound track. */
double uvr_duration(const UVRDecoder *d);
int uvr_has_sound(const UVRDecoder *d);
/* The first sound track's codec, "none" without one. */
const char *uvr_sound_codec(const UVRDecoder *d);

/* The sound too, from the same download ("One download"). Call uvr_sound_open once, before the
   first uvr_next; 0: no sound here. All three are for the decoding thread. */
int uvr_sound_open(UVRDecoder *d);
/* Reads ahead until the sound reaches `until` seconds (pictures read on the way are kept). */
void uvr_sound_fill(UVRDecoder *d, double until);
/* The next piece of sound: interleaved stereo floats, at most `max` frames. 0: none yet. */
int uvr_sound_next(UVRDecoder *d, float *out, int max, double *pts, int *rate);

CVPixelBufferRef uvr_next(
    UVRDecoder *d,
    double *pts
) CF_RETURNS_RETAINED;

#endif
