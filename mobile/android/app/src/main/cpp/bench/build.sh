#!/usr/bin/env bash
# Builds engine_bench for this machine (host) or a phone (android, arm64 dotprod), into ./out.
#   ./build.sh host && out/engine_bench_host game_fens.txt 14 4
#   ./build.sh android && adb push out/engine_bench_android game_fens.txt /data/local/tmp/ &&
#     adb shell 'cd /data/local/tmp && ./engine_bench_android game_fens.txt 14 4'
set -euo pipefail
cd "$(dirname "$0")"; mkdir -p out
NNUE=out/nn-61e7af4bb97d.nnue  # same net and hash as ../CMakeLists.txt
[ -f $NNUE ] || curl -fsSL -o $NNUE https://tests.stockfishchess.org/api/nn/nn-61e7af4bb97d.nnue
echo "61e7af4bb97d51eeeb25d322916f86513b5cd3a827ce189c98c6e31946f99e5b  $NNUE" | sha256sum -c --quiet
mapfile -t SF < <(find ../stockfish/src -name "*.cpp")  # same set as CMake GLOB_RECURSE
SRC=(engine_bench.cpp "${SF[@]}" out/nnue.o)
FLAGS=(-std=c++17 -O3 -flto -fno-exceptions -funroll-loops -DNDEBUG -DUSE_PTHREADS -DUNIVERSAL_BINARY -DIS_64BIT -DUSE_POPCNT -pthread)
case "${1:-host}" in
  host)    g++ -std=c++17 -O3 -c "-Wa,-I,$PWD/out" -o out/nnue.o ../nnue_data.cpp  # no LTO, or .incbin runs at link time
           g++ "${FLAGS[@]}" -mpopcnt -o out/engine_bench_host "${SRC[@]}" ;;
  android) NDK=${NDK:-$(ls -d ~/Android/ndk/* | sort -V | tail -1)}
           CXX="$NDK"/toolchains/llvm/prebuilt/linux-x86_64/bin/aarch64-linux-android29-clang++
           "$CXX" -std=c++17 -O3 -c "-Wa,-I,$PWD/out" -o out/nnue.o ../nnue_data.cpp
           "$CXX" "${FLAGS[@]}" \
             -DUSE_NEON=8 -march=armv8.2-a+dotprod -DUSE_NEON_DOTPROD -static-libstdc++ -o out/engine_bench_android "${SRC[@]}" ;;
esac
