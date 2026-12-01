//
//  bridge_test.cpp
//  VanChess Stockfish Bridge Linux Verification Test
//
//  Tests Stockfish exclusively through the pure-C API in StockfishBridge.h.
//  Uses C stdio (printf/fprintf) for test reporting since std::cout is
//  redirected to the Stockfish callback streambuf.
//

#include "../../../VanChess/Engine/StockfishBridge.h"

#include <chrono>
#include <condition_variable>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <deque>
#include <mutex>
#include <set>
#include <sstream>
#include <string>
#include <thread>
#include <vector>

namespace {

struct Harness {
    std::mutex              mutex;
    std::condition_variable cv;
    std::deque<std::string> lines;

    static void onLine(const char* line, void* ctx) {
        if (line == nullptr || ctx == nullptr) {
            return;
        }
        auto* self = static_cast<Harness*>(ctx);
        {
            std::lock_guard<std::mutex> lock(self->mutex);
            self->lines.emplace_back(line);
        }
        self->cv.notify_all();
    }

    // Drains lines until a line starting with `prefix` is observed, or fails on timeout.
    std::vector<std::string> waitForPrefix(const std::string& prefix, int timeoutMs = 15000) {
        std::vector<std::string> collected;
        auto                     deadline =
          std::chrono::steady_clock::now() + std::chrono::milliseconds(timeoutMs);

        std::unique_lock<std::mutex> lock(mutex);
        while (true) {
            while (!lines.empty()) {
                std::string line = std::move(lines.front());
                lines.pop_front();
                bool match = line.rfind(prefix, 0) == 0;
                collected.push_back(std::move(line));
                if (match) {
                    return collected;
                }
            }
            if (cv.wait_until(lock, deadline) == std::cv_status::timeout) {
                fprintf(stderr, "FAIL: Timed out after %d ms waiting for prefix '%s'\n",
                        timeoutMs, prefix.c_str());
                fprintf(stderr, "Collected %zu lines before timeout:\n", collected.size());
                for (const auto& l : collected) {
                    fprintf(stderr, "  > %s\n", l.c_str());
                }
                std::exit(1);
            }
        }
    }
};

void require(bool cond, const char* msg) {
    if (!cond) {
        fprintf(stderr, "FAIL: Assertion failed: %s\n", msg);
        std::exit(1);
    }
}

std::string parseBestMove(const std::string& line) {
    std::istringstream iss(line);
    std::string        tag, move;
    iss >> tag >> move;
    if (tag != "bestmove") {
        return "";
    }
    return move;
}

bool isValidUCIMoveSyntax(const std::string& m) {
    if (m.size() != 4 && m.size() != 5) {
        return false;
    }
    if (m[0] < 'a' || m[0] > 'h' || m[2] < 'a' || m[2] > 'h') {
        return false;
    }
    if (m[1] < '1' || m[1] > '8' || m[3] < '1' || m[3] > '8') {
        return false;
    }
    if (m.size() == 5) {
        char p = m[4];
        if (p != 'q' && p != 'r' && p != 'b' && p != 'n') {
            return false;
        }
    }
    return true;
}

bool anyLineContains(const std::vector<std::string>& lines, const std::string& needle) {
    for (const auto& l : lines) {
        if (l.find(needle) != std::string::npos) {
            return true;
        }
    }
    return false;
}

}  // namespace

int main() {
    Harness harness;

    printf("=== VanChess Stockfish C Bridge Test ===\n");

    // 1. Start engine & UCI handshake
    require(vc_stockfish_is_running() == 0, "Engine should not be running before start");
    vc_stockfish_start(&Harness::onLine, &harness);
    require(vc_stockfish_is_running() == 1, "Engine should be running after start");

    vc_stockfish_send("uci");
    auto uciLines = harness.waitForPrefix("uciok", 10000);
    require(anyLineContains(uciLines, "id name Stockfish"), "Expected 'id name Stockfish'");
    require(anyLineContains(uciLines, "option name UCI_LimitStrength"), "Expected UCI_LimitStrength option");
    require(anyLineContains(uciLines, "option name UCI_Elo"), "Expected UCI_Elo option");
    require(anyLineContains(uciLines, "option name Skill Level"), "Expected Skill Level option");
    require(anyLineContains(uciLines, "uciok"), "Expected uciok");
    printf("[PASS] 1. UCI handshake & option discovery (%zu lines)\n", uciLines.size());

    // 2. Configure options & isready
    vc_stockfish_send("setoption name Threads value 1");
    vc_stockfish_send("setoption name Hash value 16");
    vc_stockfish_send("isready");
    auto readyLines = harness.waitForPrefix("readyok", 10000);
    require(anyLineContains(readyLines, "readyok"), "Expected readyok");
    printf("[PASS] 2. setoption (Threads=1, Hash=16) & isready -> readyok\n");

    // 3. ucinewgame + position startpos moves e2e4 + go depth 10
    vc_stockfish_send("ucinewgame");
    vc_stockfish_send("isready");
    harness.waitForPrefix("readyok", 10000);

    vc_stockfish_send("position startpos moves e2e4");
    vc_stockfish_send("go depth 10");
    auto depthLines = harness.waitForPrefix("bestmove ", 15000);
    require(anyLineContains(depthLines, "info depth 10"), "Expected 'info depth 10' line");
    std::string bmAfterE4 = parseBestMove(depthLines.back());
    const std::set<std::string> legalRepliesToE4 = {
      "a7a6", "a7a5", "b7b6", "b7b5", "c7c6", "c7c5", "d7d6", "d7d5", "e7e6", "e7e5",
      "f7f6", "f7f5", "g7g6", "g7g5", "h7h6", "h7h5", "b8a6", "b8c6", "g8f6", "g8h6"};
    require(legalRepliesToE4.count(bmAfterE4) == 1,
            "bestmove after 1. e4 must be a legal Black response");
    printf("[PASS] 3. position startpos moves e2e4 + go depth 10 -> bestmove %s\n",
           bmAfterE4.c_str());

    // 4. go movetime 200
    auto t0 = std::chrono::steady_clock::now();
    vc_stockfish_send("position startpos moves e2e4 e7e5 g1f3 b8c6");
    vc_stockfish_send("go movetime 200");
    auto movetimeLines = harness.waitForPrefix("bestmove ", 5000);
    auto elapsedMs = std::chrono::duration_cast<std::chrono::milliseconds>(
                       std::chrono::steady_clock::now() - t0)
                       .count();
    require(anyLineContains(movetimeLines, "info depth "), "Expected info depth during movetime");
    std::string bmMovetime = parseBestMove(movetimeLines.back());
    require(isValidUCIMoveSyntax(bmMovetime), "Expected valid UCI bestmove from go movetime 200");
    require(elapsedMs < 3000, "go movetime 200 should complete well under 3s");
    printf("[PASS] 4. go movetime 200 -> bestmove %s (elapsed %lld ms)\n",
           bmMovetime.c_str(), static_cast<long long>(elapsedMs));

    // 5. UCI_LimitStrength / UCI_Elo and Skill Level
    vc_stockfish_send("setoption name UCI_LimitStrength value true");
    vc_stockfish_send("setoption name UCI_Elo value 1350");
    vc_stockfish_send("isready");
    harness.waitForPrefix("readyok", 10000);
    vc_stockfish_send("position startpos");
    vc_stockfish_send("go depth 6");
    auto eloLines = harness.waitForPrefix("bestmove ", 10000);
    std::string bmElo = parseBestMove(eloLines.back());
    require(isValidUCIMoveSyntax(bmElo), "Expected valid bestmove with UCI_LimitStrength/UCI_Elo");

    vc_stockfish_send("setoption name UCI_LimitStrength value false");
    vc_stockfish_send("setoption name Skill Level value 5");
    vc_stockfish_send("isready");
    harness.waitForPrefix("readyok", 10000);
    vc_stockfish_send("position startpos");
    vc_stockfish_send("go depth 6");
    auto skillLines = harness.waitForPrefix("bestmove ", 10000);
    std::string bmSkill = parseBestMove(skillLines.back());
    require(isValidUCIMoveSyntax(bmSkill), "Expected valid bestmove with Skill Level 5");

    // Restore full strength
    vc_stockfish_send("setoption name UCI_LimitStrength value false");
    vc_stockfish_send("setoption name Skill Level value 20");
    vc_stockfish_send("isready");
    harness.waitForPrefix("readyok", 10000);
    printf("[PASS] 5. Strength limiting: UCI_Elo=1350 -> %s, Skill Level=5 -> %s\n",
           bmElo.c_str(), bmSkill.c_str());

    // 6. Mate-in-1 position (back-rank mate: 1. Rd8#)
    vc_stockfish_send("ucinewgame");
    vc_stockfish_send("isready");
    harness.waitForPrefix("readyok", 10000);
    vc_stockfish_send("position fen 6k1/5ppp/8/8/8/8/5PPP/3R2K1 w - - 0 1");
    vc_stockfish_send("go depth 6");
    auto mateLines = harness.waitForPrefix("bestmove ", 10000);
    std::string bmMate = parseBestMove(mateLines.back());
    require(bmMate == "d1d8", "Expected mating move d1d8 for back-rank mate-in-1");
    require(anyLineContains(mateLines, "score mate 1"), "Expected 'score mate 1' in info output");
    printf("[PASS] 6. Mate-in-1 position -> bestmove %s with 'score mate 1'\n", bmMate.c_str());

    // 7. MultiPV analysis
    vc_stockfish_send("setoption name MultiPV value 3");
    vc_stockfish_send("isready");
    harness.waitForPrefix("readyok", 10000);
    vc_stockfish_send("position startpos");
    vc_stockfish_send("go depth 8");
    auto mpvLines = harness.waitForPrefix("bestmove ", 15000);
    require(anyLineContains(mpvLines, "multipv 1"), "Expected multipv 1");
    require(anyLineContains(mpvLines, "multipv 2"), "Expected multipv 2");
    require(anyLineContains(mpvLines, "multipv 3"), "Expected multipv 3");
    vc_stockfish_send("setoption name MultiPV value 1");
    vc_stockfish_send("isready");
    harness.waitForPrefix("readyok", 10000);
    printf("[PASS] 7. MultiPV=3 analysis returned multipv 1, 2, 3 and %s\n",
           mpvLines.back().c_str());

    // 8. go infinite + stop
    vc_stockfish_send("position startpos");
    vc_stockfish_send("go infinite");
    auto infInfo = harness.waitForPrefix("info depth ", 5000);
    require(!infInfo.empty(), "Expected info depth line during go infinite");
    vc_stockfish_send("stop");
    auto stopLines = harness.waitForPrefix("bestmove ", 5000);
    std::string bmStop = parseBestMove(stopLines.back());
    require(isValidUCIMoveSyntax(bmStop), "Expected valid bestmove after stop");
    printf("[PASS] 8. go infinite + stop -> bestmove %s\n", bmStop.c_str());

    // 9. Clean shutdown via quit
    vc_stockfish_send("quit");
    bool stopped = false;
    for (int i = 0; i < 100; ++i) {
        if (vc_stockfish_is_running() == 0) {
            stopped = true;
            break;
        }
        std::this_thread::sleep_for(std::chrono::milliseconds(20));
    }
    require(stopped, "Engine should stop cleanly after 'quit'");
    printf("[PASS] 9. Clean shutdown via quit (vc_stockfish_is_running() == 0)\n");

    printf("=== ALL STOCKFISH BRIDGE TESTS PASSED ===\n");
    return 0;
}
