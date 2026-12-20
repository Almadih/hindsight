// Whole-game throughput: 1 engine Threads=1 vs 1 engine Threads=N vs N engines Threads=1 in parallel.
// Built from the same sources as the app's engine (engine_ffi.cpp is included to reuse its Worker).
// Usage: engine_bench <fens.txt> [depth=14] [n=4] [rounds=2]   (build: see build.sh)
#include "../engine_ffi.cpp"

#include <atomic>
#include <chrono>
#include <cstdio>
#include <fstream>
#include <thread>

static double run(const std::vector<std::string>& fens, int depth, int engines, int threads) {
    std::vector<Worker*> ws;
    for (int i = 0; i < engines; ++i) {
        ws.push_back(static_cast<Worker*>(sf_create(16)));
        if (threads != 1) set_option(ws.back()->engine, "Threads", std::to_string(threads));
    }
    std::atomic<size_t> next{0};
    std::atomic<int>    failed{0};
    auto t0 = std::chrono::steady_clock::now();
    std::vector<std::thread> pool;
    for (auto* w : ws)
        pool.emplace_back([&, w] {
            SfResult r;
            for (size_t i; (i = next++) < fens.size();)
                if (sf_search(w, fens[i].c_str(), depth, 0, 0, 1, nullptr, &r) < 1) ++failed;
        });
    for (auto& t : pool) t.join();
    double s = std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();
    for (auto* w : ws) sf_destroy(w);
    if (failed) std::printf("  !! %d positions returned no line\n", failed.load());
    return s;
}

int main(int argc, char** argv) {
    if (argc < 2) { std::fprintf(stderr, "usage: %s <fens.txt> [depth] [n] [rounds]\n", argv[0]); return 1; }
    std::vector<std::string> fens;
    std::ifstream in(argv[1]);
    for (std::string l; std::getline(in, l);) if (!l.empty()) fens.push_back(l);
    int depth  = argc > 2 ? std::atoi(argv[2]) : 14;
    int n      = argc > 3 ? std::atoi(argv[3]) : 4;
    int rounds = argc > 4 ? std::atoi(argv[4]) : 2;
    std::printf("%zu positions, depth %d, MultiPV 1, N=%d, %u cores\n", fens.size(), depth, n,
                std::thread::hardware_concurrency());

    struct Mode { const char* name; int engines, threads; };
    std::vector<Mode> modes = {{"1 engine,  Threads=1", 1, 1}, {"1 engine,  Threads=N", 1, n},
                               {"N engines, Threads=1", n, 1}};
    for (int r = 1; r <= rounds; ++r) {
        // Reverse the order on even rounds so warm-up/thermal throttling doesn't favour one mode.
        for (size_t k = 0; k < modes.size(); ++k) {
            const Mode& m = modes[r % 2 ? k : modes.size() - 1 - k];
            double s = run(fens, depth, m.engines, m.threads);
            std::printf("round %d  %s  %7.1fs  %5.2f pos/s\n", r, m.name, s, fens.size() / s);
            std::fflush(stdout);
            std::this_thread::sleep_for(std::chrono::seconds(5));
        }
    }
}
