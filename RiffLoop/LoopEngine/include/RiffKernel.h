#pragma once
#include <stdbool.h>
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif

enum { RL_SLOTS = 8 };
typedef struct RLKernel RLKernel;

typedef struct {
    const float *pcm;
    int64_t frames, period, start, end, offset, fadeIn, fadeOut;
    float gain, pan;
} RLVoice;

typedef struct {
    double bpm;
    int64_t length;
    int beats, crossfade;
    float volume, clickVolume;
    bool click, monitor, limiter, accent;
    int count;
    RLVoice tracks[RL_SLOTS];
} RLMix;

typedef struct {
    int state; // 0 stopped, 1 playing, 2 paused, 3 counting, 4 recording, 5 overdub, 6 waiting
    int64_t cursor, length, recorded;
    int beat, remaining, cycles;
    int64_t offset;
    bool finished;
    float input, left, right;
    float peaks[RL_SLOTS];
    uint64_t revision, token, released;
    uint32_t dropouts;
} RLReadout;

RLKernel *rl_create(double rate);
void rl_destroy(RLKernel *k);

// Control thread only. Keep buffers alive until a later revision has rendered.
bool rl_mix(RLKernel *, const RLMix *mix, uint64_t revision, bool adoptTake);
bool rl_play(RLKernel *);
bool rl_pause(RLKernel *);
bool rl_stop(RLKernel *);
bool rl_begin(RLKernel *, float *pcm, int64_t capacity, int latency, int count, bool quantize, int cycles, uint64_t token);
bool rl_finish(RLKernel *);
bool rl_cancel(RLKernel *);
void rl_inputRate(RLKernel *, double rate);
RLReadout rl_read(RLKernel *);

// Realtime threads. Single producer (mic), single consumer (render).
void rl_input(RLKernel *, const float *left, const float *right, int frames);
void rl_render(RLKernel *, float *left, float *right, int frames);

#ifdef __cplusplus
}
#endif
