#include "include/RiffKernel.h"
#include <algorithm>
#include <atomic>
#include <cmath>

namespace {
using I = int64_t;
struct Pair {
    float l, r;
    void add(Pair p) { l += p.l; r += p.r; }
    Pair scale(float g) const { return {l*g, r*g}; }
    float peak() const { return std::max(std::abs(l), std::abs(r)); }
};
enum Operation { Mix, Play, Pause, Stop, Begin, Finish, Cancel };
struct Command {
    Operation op;
    RLMix mix;
    uint64_t serial;
    bool adopt, quantize;
    float *pcm;
    I capacity;
    int latency, count, cycles;
};
constexpr unsigned depth = 128, ringSize = 32768;
static_assert(std::atomic<unsigned>::is_always_lock_free, "Realtime queue requires lock-free integers");
I modulo(I x, I n) { I a = x % n; return a < 0 ? a+n : a; }
void peak(float &value, float sample) { value = std::max(value, std::abs(sample)); }
float limit(float x) {
    // Smooth knee above -1.4 dBFS, asymptotic ceiling at full scale.
    float over = std::abs(x) - .85f;
    return over <= 0 ? x : std::copysign(.85f + over / (1 + over / .15f), x);
}
Pair stereo(const float *p, I i) { return {p[2*i], p[2*i+1]}; }

Pair voice(const RLVoice &v, I time, int seam) {
    if (!v.pcm || v.period <= 0 || !v.gain) return {};
    I phase = modulo(time - v.offset, v.period);
    I duration = std::min(v.period, v.end - v.start);
    if (phase >= duration) return {};
    I tail = duration - 1 - phase;
    Pair x = stereo(v.pcm, v.start + phase);
    float gain = v.gain;
    if (phase < v.fadeIn) gain *= float(phase) / v.fadeIn;
    if (tail < v.fadeOut) gain *= float(tail) / v.fadeOut;
    I n = std::min<I>(duration / 2, seam);
    if (n && std::min(phase, tail) < n) {
        I edge = std::min(phase, tail);
        float w = 1 - float(edge) / n;
        if (duration < v.period || v.fadeIn || v.fadeOut) {
            // At a gap, crossfade against silence.
            gain *= 1 - w;
        } else {
            // Symmetric overlap around the join. Opposing samples meet at
            // their mean, without shortening the period by the fade length.
            Pair opposite = stereo(v.pcm, v.start + tail);
            x = x.scale(1 - .5f*w);
            x.add(opposite.scale(.5f*w));
        }
    }
    return {x.l*gain*(1-std::max(0.f,v.pan)), x.r*gain*(1+std::min(0.f,v.pan))};
}
}

struct RLKernel {
    const double rate;
    double step = 1, position = 0;
    Pair previous{};
    Pair mic[ringSize]{};
    std::atomic<unsigned> inputWrite{0}, inputRead{0}, overruns{0};
    Command queue[depth]{};
    std::atomic<unsigned> head{0}, tail{0};
    // Triple-buffer mailbox. The high bit in the middle slot marks a new snapshot.
    RLReadout slots[3]{};
    unsigned producer = 2, consumer = 0;
    std::atomic<unsigned> middle{1};

    RLMix mix{};
    RLReadout s{};
    Command take{};
    RLVoice pending{};
    I countdown = 0, target = 0, origin = 0, ticks = 0, beatOrigin = 0, lastBeat = -1;
    int previousState = 0;
    bool alignMic = false;
    int clickAge = 0;
    unsigned noise = 32;
    float intensity = 0;
    uint32_t underruns = 0;
    int peakHold[3]{};
    explicit RLKernel(double r) : rate(r) {}
    bool post(const Command &cmd) {
        unsigned w = head.load(std::memory_order_relaxed);
        if (w - tail.load(std::memory_order_acquire) >= depth) return false;
        queue[w % depth] = cmd;
        head.store(w+1, std::memory_order_release);
        return true;
    }
    double beatLength() const { return rate * 60 / std::max(1.,mix.bpm); }
    bool capturing() const { return s.state == 4 || s.state == 5; }
    void releaseTake() {
        s.released = s.token;
        s.finished = false;
        s.recorded = 0;
        pending = {};
        take = {};
        s.length = mix.length;
    }
    void start() {
        s.state = s.length ? 5 : 4;
        origin = s.length ? s.cursor - take.latency : 0;
        if (!s.length) {
            s.cursor = ticks = 0;
            lastBeat = -1;
        }
        s.remaining = 0;
        target = s.length && take.cycles ? s.length * take.cycles : take.capacity;
    }
    void finalize() {
        if (!capturing() || s.recorded == 0) return;
        if (!s.length) {
            s.length = s.recorded;
            // Keep the click continuous when a free first take closes
            // between beats. Stop re-anchors the next play to beat one.
            beatOrigin = ticks;
            s.cursor = 0;
        }
        s.cycles = int((s.recorded + s.length - 1) / s.length);
        const I period = s.cycles * s.length;
        s.offset = modulo(origin, period);
        pending = {take.pcm, s.recorded, period, 0, s.recorded, s.offset, 0, 0, .8f, 0};
        s.finished = true;
        s.state = 1;
    }
    void cancel() {
        if (!take.pcm) return;
        s.state = previousState;
        if (!s.state || !mix.length) s.cursor = 0;
        s.remaining = 0;
        releaseTake();
    }
    void apply(const Command &c) {
        switch(c.op) {
        case Mix:
            mix = c.mix;
            s.revision = c.serial;
            if (c.adopt) releaseTake();
            if (!take.pcm) s.length = mix.length;
            if (!s.length && !take.pcm) s.cursor = s.state = 0;
            break;
        case Begin: {
            if (take.pcm) break;
            previousState = s.state;
            take = c;
            alignMic = true;
            s.token = c.serial;
            s.recorded = 0;
            if (s.length && (c.capacity % s.length || c.cycles * s.length > c.capacity ||
                             c.capacity / s.length > 16)) {
                cancel();
                break;
            }
            countdown = I(std::llround(c.count * beatLength()));
            if (s.length && c.quantize) countdown += modulo(-s.cursor-countdown, s.length);
            if (countdown) {
                s.state = 3;
                if (!s.length) ticks = 0;
                lastBeat = -1;
            } else {
                if (!s.length) { ticks = 0; lastBeat = -1; }
                start();
            }
            break;
        }
        case Finish:
            if (s.state == 3 || (capturing() && !s.recorded)) cancel();
            else if (capturing() && take.quantize && s.length) {
                target = ((s.recorded + s.length - 1) / s.length) * s.length;
                if (target == s.recorded) finalize();
            } else finalize();
            break;
        case Cancel: cancel(); break;
        case Play:
            if (!capturing() && s.state != 3 && s.length) s.state = 1;
            break;
        case Pause:
        case Stop:
            if (s.state == 3 || (capturing() && !s.recorded)) cancel();
            finalize();
            s.state = c.op == Stop || !s.length ? 0 : 2;
            if (c.op == Stop) s.cursor = beatOrigin = 0;
            lastBeat = -1;
            intensity = 0;
            break;
        }
    }

    float click() {
        const bool active = mix.click || s.state == 3;
        const double beatFrames = beatLength();
        const I clock = s.length ? s.cursor + beatOrigin : ticks;
        const I beat = I(std::floor(double(clock) / beatFrames));
        s.beat = int(beat % std::max(1,mix.beats));
        if (s.state == 3) s.remaining = int(std::ceil(countdown / beatFrames));
        if (!active || (s.length && s.state != 1 && s.state != 5 && s.state != 3)) {
            intensity = 0; lastBeat = -1; return 0;
        }
        if (beat != lastBeat) {
            lastBeat = beat;
            clickAge = 0;
            intensity = mix.clickVolume * (mix.accent && !s.beat ? 1.f : .55f);
        }
        if (!intensity) return 0;
        int n = int(rate / 100);
        if (clickAge >= n) { intensity = 0; return 0; }
        // Short noise transient, no tonal material or recorded click assets.
        noise = 1664525u * noise + 1013904223u;
        float w = 1.f - float(clickAge++) / n;
        return intensity * w*w * (float(noise >> 8) * (2.f / 16777216) - 1.f);
    }

    Pair process(Pair input) {
        Pair sum{};
        bool running = s.state == 1 || s.state == 5 || (s.state == 3 && s.length);
        if (running) {
            for (int j = 0; j < mix.count; ++j) {
                Pair x = voice(mix.tracks[j], s.cursor, mix.crossfade);
                peak(s.peaks[j], x.peak());
                sum.add(x);
            }
            if (s.finished) sum.add(voice(pending, s.cursor, mix.crossfade));
        }
        if (mix.monitor) sum.add(input);
        float transient = click();
        sum.add({transient,transient});
        sum = sum.scale(mix.volume);
        peak(s.input, input.peak());
        peak(s.left, sum.l);
        peak(s.right, sum.r);
        if (mix.limiter) sum = {limit(sum.l), limit(sum.r)};
        if (running || s.state == 4) ++s.cursor;
        ++ticks;
        if (capturing()) {
            take.pcm[2*s.recorded] = input.l;
            take.pcm[2*s.recorded+1] = input.r;
            if (++s.recorded == target) finalize();
        } else if (s.state == 3 && --countdown == 0) {
            start();
        }
        return sum;
    }
};

RLKernel *rl_create(double rate) { return new RLKernel(rate); }
void rl_destroy(RLKernel *k) { delete k; }
bool rl_mix(RLKernel *k, const RLMix *mix, uint64_t revision, bool adopt) {
    if (mix->count < 0 || mix->count > RL_SLOTS) return false;
    if (mix->length < 0 || mix->length > 33554432 || !std::isfinite(mix->bpm)) return false;
    for (int i = 0; i < mix->count; ++i) {
        const auto &v = mix->tracks[i];
        if (!v.pcm || v.start < 0 || v.start >= v.end || v.end > v.frames ||
            v.period <= 0 || v.offset < -16*33554432 || v.offset > 16*33554432) return false;
    }
    Command c{};
    c.op = Mix; c.mix = *mix; c.serial = revision; c.adopt = adopt;
    return k->post(c);
}
static bool operation(RLKernel *k, Operation op) {
    Command c{}; c.op = op; return k->post(c);
}
bool rl_play(RLKernel *k) { return operation(k, Play); }
bool rl_stop(RLKernel *k) { return operation(k, Stop); }
bool rl_pause(RLKernel *k) { return operation(k, Pause); }
bool rl_cancel(RLKernel *k) { return operation(k, Cancel); }
bool rl_finish(RLKernel *k) { return operation(k, Finish); }
bool rl_begin(RLKernel *k, float *pcm, I capacity, int latency, int count, bool quantize, int cycles, uint64_t token) {
    if (!pcm || capacity < 1 || capacity > 33554432 || cycles < 0 || cycles > 16 ||
        count < 0 || count > 256) return false;
    Command c{};
    c.op = Begin; c.pcm = pcm; c.capacity = capacity; c.latency = latency;
    c.count = count; c.quantize = quantize; c.cycles = cycles; c.serial = token;
    return k->post(c);
}
RLReadout rl_read(RLKernel *k) {
    if (k->middle.load(std::memory_order_acquire) & 4)
        k->consumer = k->middle.exchange(k->consumer, std::memory_order_acq_rel) & 3;
    return k->slots[k->consumer];
}
void rl_inputRate(RLKernel *k, double rate) { k->step = rate/k->rate; }
void rl_input(RLKernel *k, const float *left, const float *right, int frames) {
    unsigned w = k->inputWrite.load(std::memory_order_relaxed);
    unsigned r = k->inputRead.load(std::memory_order_acquire);
    bool overrun = false;
    for (int i = 0; i < frames; ++i) {
        Pair x{left[i],right[i]};
        while (k->position <= 0) {
            Pair y = x.scale(float(1+k->position));
            y.add(k->previous.scale(float(-k->position)));
            if (w-r < ringSize) k->mic[w++ % ringSize] = y;
            else overrun = true;
            k->position += k->step;
        }
        k->previous = x;
        k->position -= 1;
    }
    if (overrun) k->overruns.fetch_add(1,std::memory_order_relaxed);
    k->inputWrite.store(w, std::memory_order_release);
}

void rl_render(RLKernel *k, float *left, float *right, int frames) {
    unsigned h = k->head.load(std::memory_order_acquire);
    unsigned t = k->tail.load(std::memory_order_relaxed);
    while (t != h) k->apply(k->queue[t++ % depth]);
    k->tail.store(t, std::memory_order_release);
    auto &s = k->s;
    // Decay peaks on the audio clock so short transients are visible to
    // a slower UI reader. Retain overload indication for 250 ms.
    const float fall = float(1.0 / (1 + frames * 10 / k->rate));
    auto decay = [&](float &value, int channel) {
        if ((k->peakHold[channel] = std::max(0,k->peakHold[channel]-frames)) == 0) {
            value = std::min(value,1.f) * fall;
            if (value < 0.0001f) value = 0;
        }
    };
    decay(s.left,0); decay(s.right,1); decay(s.input,2);
    for (auto &level : s.peaks) level = level < .0001f ? 0 : level * fall;
    unsigned w = k->inputWrite.load(std::memory_order_acquire);
    unsigned r = k->inputRead.load(std::memory_order_relaxed);
    // Downstream time stretching changes pull rates while not recording.
    // Drop stale input before monitoring/recording resumes.
    if (w-r > unsigned(frames)+(k->alignMic ? 0u : 2048u)) r = w-frames;
    k->alignMic = false;
    if (k->capturing() && w-r < unsigned(frames)) ++k->underruns;
    for (int i = 0; i < frames; ++i) {
        Pair input = w != r ? k->mic[r++ % ringSize] : Pair{};
        Pair out = k->process(input);
        left[i] = out.l; right[i] = out.r;
    }
    if (s.left >= 1 && !k->peakHold[0]) k->peakHold[0] = int(k->rate * .25);
    if (s.right >= 1 && !k->peakHold[1]) k->peakHold[1] = int(k->rate * .25);
    if (s.input >= 1 && !k->peakHold[2]) k->peakHold[2] = int(k->rate * .25);
    k->inputRead.store(r, std::memory_order_release);
    s.dropouts = k->underruns + k->overruns.load(std::memory_order_relaxed);
    k->slots[k->producer] = s;
    k->producer = k->middle.exchange(k->producer | 4, std::memory_order_acq_rel) & 3;
}
