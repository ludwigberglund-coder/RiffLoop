#include "RiffKernel.h"
#include <atomic>
#include <cassert>
#include <deque>
#include <memory>
#include <thread>
#include <cstdio>

int main() {
    auto k = rl_create(48000);
    RLMix mix{};
    mix.length = 97;
    mix.volume = .75;
    mix.count = 1;
    mix.bpm = 120;
    mix.beats = 4;
    mix.crossfade = 5;
    RLVoice &v = mix.tracks[0];
    v.frames = 97;
    v.end = v.period = 97;
    v.gain = 1;
    assert(!rl_mix(k,&mix,1,false)); // missing pointer
    float invalid[64]{};
    assert(!rl_begin(k,nullptr,97,0,0,false,1,1));
    rl_play(k);
    std::atomic<bool> done{false};
    std::thread input([&]{
        float l[128]{}, r[128]{};
        l[0] = 0.125;
        r[8] = 0.25;
        while (!done.load(std::memory_order_relaxed)) rl_input(k,l,r,128);
    });
    std::thread output([&]{
        float l[128]{}, r[128]{};
        while (!done.load(std::memory_order_relaxed)) rl_render(k,l,r,128);
    });
    using Audio = std::unique_ptr<float[]>;
    std::deque<std::pair<uint64_t,Audio>> clips;
    auto read = [&]{
        auto value = rl_read(k);
        while (!clips.empty() && clips.front().first < value.revision) clips.pop_front();
        return value;
    };
    Audio take;
    uint64_t serial = 0;
    for (uint64_t i=1; i<=40000; ++i) {
        auto buffer = std::make_unique<float[]>(194);
        buffer[i%194] = .25;
        v.pcm = buffer.get();
        clips.emplace_back(i,std::move(buffer));
        while (!rl_mix(k,&mix,i,false)) std::this_thread::yield();
        auto s = read();
        if (i==1) {
            assert(rl_begin(k,invalid,32,0,0,false,1,++serial));
            while (read().released < serial) std::this_thread::yield();
            continue;
        }
        if (s.released == serial && i % 64 == 0) {
            take = std::make_unique<float[]>(194);
            while (!rl_begin(k,take.get(),97,0,0,false,1,serial+1)) std::this_thread::yield();
            ++serial;
        } else if (s.finished && s.token == serial) {
            assert(s.recorded == 97);
            assert(take[0] >= 0);
            rl_cancel(k);
        }
    }
    while (read().revision != 40000) std::this_thread::yield();
    done.store(true);
    input.join();
    output.join();
    rl_destroy(k);
    printf("Concurrent handoff checks passed: 40,000 mix revisions, %llu takes.\n",
           static_cast<unsigned long long>(serial));
}
