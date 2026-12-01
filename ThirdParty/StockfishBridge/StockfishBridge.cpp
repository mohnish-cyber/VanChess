//
//  StockfishBridge.cpp
//  VanChess
//
//  In-process C/C++ bridge to official Stockfish 17.1.
//  Reproduces Stockfish's main() on a dedicated pthread with an 8 MB stack,
//  redirecting std::cin and std::cout streambufs without touching process FDs.
//

#include "../../VanChess/Engine/StockfishBridge.h"

#include <pthread.h>

#include <atomic>
#include <condition_variable>
#include <cstring>
#include <deque>
#include <iostream>
#include <mutex>
#include <streambuf>
#include <string>
#include <vector>

#include "bitboard.h"
#include "misc.h"
#include "position.h"
#include "tune.h"
#include "types.h"
#include "uci.h"

namespace {

using LineCallback = void (*)(const char* line, void* ctx);

constexpr size_t kStockfishStackSize = 8 * 1024 * 1024;  // 8 MB stack

// Thread-safe blocking line queue backed std::streambuf for std::cin.
class InputQueueStreambuf final : public std::streambuf {
   public:
    InputQueueStreambuf() {
        setg(nullptr, nullptr, nullptr);
    }

    void reset() {
        std::lock_guard<std::mutex> lock(mutex_);
        queue_.clear();
        currentLine_.clear();
        eof_ = false;
        setg(nullptr, nullptr, nullptr);
    }

    void pushCommand(const char* command) {
        if (command == nullptr) {
            return;
        }
        std::string line(command);
        while (!line.empty() && (line.back() == '\r' || line.back() == '\n')) {
            line.pop_back();
        }
        line.push_back('\n');

        {
            std::lock_guard<std::mutex> lock(mutex_);
            queue_.push_back(std::move(line));
        }
        cv_.notify_one();
    }

    void closeInput() {
        {
            std::lock_guard<std::mutex> lock(mutex_);
            eof_ = true;
        }
        cv_.notify_all();
    }

   protected:
    int_type underflow() override {
        if (gptr() < egptr()) {
            return traits_type::to_int_type(*gptr());
        }

        std::unique_lock<std::mutex> lock(mutex_);
        cv_.wait(lock, [this]() { return !queue_.empty() || eof_; });

        if (queue_.empty()) {
            return traits_type::eof();
        }

        currentLine_ = std::move(queue_.front());
        queue_.pop_front();
        lock.unlock();

        char* begin = &currentLine_[0];
        setg(begin, begin, begin + currentLine_.size());
        return traits_type::to_int_type(*gptr());
    }

   private:
    std::mutex              mutex_;
    std::condition_variable cv_;
    std::deque<std::string> queue_;
    std::string             currentLine_;
    bool                    eof_ = false;
};

// Thread-safe line-buffered std::streambuf for std::cout.
// Emits complete lines (delimited by '\n', stripping any trailing '\r') to
// the registered C callback without holding internal locks during callback execution.
class OutputLineStreambuf final : public std::streambuf {
   public:
    void setCallback(LineCallback cb, void* ctx) {
        std::lock_guard<std::mutex> lock(mutex_);
        callback_ = cb;
        ctx_      = ctx;
    }

    void resetBuffer() {
        std::lock_guard<std::mutex> lock(mutex_);
        buffer_.clear();
    }

   protected:
    int_type overflow(int_type ch) override {
        if (traits_type::eq_int_type(ch, traits_type::eof())) {
            return traits_type::not_eof(ch);
        }

        char c = traits_type::to_char_type(ch);
        if (c == '\n') {
            std::string  completedLine;
            LineCallback cb  = nullptr;
            void*        ctx = nullptr;
            {
                std::lock_guard<std::mutex> lock(mutex_);
                if (!buffer_.empty() && buffer_.back() == '\r') {
                    buffer_.pop_back();
                }
                completedLine.swap(buffer_);
                cb  = callback_;
                ctx = ctx_;
            }
            if (cb != nullptr) {
                cb(completedLine.c_str(), ctx);
            }
        } else {
            std::lock_guard<std::mutex> lock(mutex_);
            buffer_.push_back(c);
        }
        return ch;
    }

    std::streamsize xsputn(const char* s, std::streamsize count) override {
        if (s == nullptr || count <= 0) {
            return 0;
        }

        std::vector<std::string> completedLines;
        LineCallback             cb  = nullptr;
        void*                    ctx = nullptr;

        {
            std::lock_guard<std::mutex> lock(mutex_);
            cb  = callback_;
            ctx = ctx_;

            const char* start = s;
            const char* end   = s + count;
            while (start < end) {
                const char* nl = static_cast<const char*>(
                  std::memchr(start, '\n', static_cast<size_t>(end - start)));
                if (nl == nullptr) {
                    buffer_.append(start, static_cast<size_t>(end - start));
                    break;
                }
                buffer_.append(start, static_cast<size_t>(nl - start));
                if (!buffer_.empty() && buffer_.back() == '\r') {
                    buffer_.pop_back();
                }
                completedLines.push_back(std::move(buffer_));
                buffer_.clear();
                start = nl + 1;
            }
        }

        if (cb != nullptr) {
            for (const auto& line : completedLines) {
                cb(line.c_str(), ctx);
            }
        }
        return count;
    }

    int sync() override {
        // Lines are dispatched strictly on '\n' so partial multi-write lines
        // such as "bestmove e2e4" + " ponder e7e5\n" are never split.
        return 0;
    }

   private:
    std::mutex   mutex_;
    std::string  buffer_;
    LineCallback callback_ = nullptr;
    void*        ctx_      = nullptr;
};

struct BridgeState {
    std::mutex          lifecycleMutex;
    std::atomic<bool>   running{false};
    bool                threadCreated = false;
    pthread_t           thread{};
    std::once_flag      staticInitOnce;
    std::streambuf*     origCinBuf  = nullptr;
    std::streambuf*     origCoutBuf = nullptr;
    InputQueueStreambuf inputBuf;
    OutputLineStreambuf outputBuf;
};

BridgeState& bridge() {
    // Intentionally immortal singleton so std::cin/std::cout streambufs remain
    // valid throughout process lifetime even during static destruction.
    static BridgeState* instance = new BridgeState();
    return *instance;
}

void* stockfish_thread_main(void* /*arg*/) {
    BridgeState& state = bridge();

    std::call_once(state.staticInitOnce, []() {
        Stockfish::Bitboards::init();
        Stockfish::Position::init();
    });

    // Reproduce official Stockfish main.cpp sequence verbatim:
    std::cout << Stockfish::engine_info() << std::endl;

    char  progName[] = "stockfish";
    char* argv[]     = {progName, nullptr};
    int   argc       = 1;

    Stockfish::UCIEngine uci(argc, argv);

    Stockfish::Tune::init(uci.engine_options());

    uci.loop();

    {
        std::lock_guard<std::mutex> lock(state.lifecycleMutex);
        if (state.origCinBuf != nullptr) {
            std::cin.rdbuf(state.origCinBuf);
            state.origCinBuf = nullptr;
        }
        if (state.origCoutBuf != nullptr) {
            std::cout.rdbuf(state.origCoutBuf);
            state.origCoutBuf = nullptr;
        }
        state.running.store(false, std::memory_order_release);
    }

    return nullptr;
}

}  // namespace

extern "C" {

void vc_stockfish_start(void (*on_line)(const char* line, void* ctx), void* ctx) {
    BridgeState& state = bridge();
    std::lock_guard<std::mutex> lock(state.lifecycleMutex);

    if (state.running.load(std::memory_order_acquire)) {
        state.outputBuf.setCallback(on_line, ctx);
        return;
    }

    // If a previous thread exited (e.g. after "quit"), join it before restarting.
    if (state.threadCreated) {
        pthread_t oldThread = state.thread;
        state.threadCreated = false;
        pthread_join(oldThread, nullptr);
    }

    state.inputBuf.reset();
    state.outputBuf.resetBuffer();
    state.outputBuf.setCallback(on_line, ctx);

    state.origCinBuf  = std::cin.rdbuf(&state.inputBuf);
    state.origCoutBuf = std::cout.rdbuf(&state.outputBuf);
    std::cin.clear();
    std::cout.clear();

    pthread_attr_t attr;
    pthread_attr_init(&attr);
    pthread_attr_setstacksize(&attr, kStockfishStackSize);

    state.running.store(true, std::memory_order_release);
    int rc = pthread_create(&state.thread, &attr, &stockfish_thread_main, nullptr);
    pthread_attr_destroy(&attr);

    if (rc != 0) {
        std::cin.rdbuf(state.origCinBuf);
        std::cout.rdbuf(state.origCoutBuf);
        state.origCinBuf  = nullptr;
        state.origCoutBuf = nullptr;
        state.running.store(false, std::memory_order_release);
        return;
    }

    state.threadCreated = true;
}

void vc_stockfish_send(const char* command) {
    if (command == nullptr) {
        return;
    }
    BridgeState& state = bridge();
    state.inputBuf.pushCommand(command);
}

int vc_stockfish_is_running(void) {
    return bridge().running.load(std::memory_order_acquire) ? 1 : 0;
}

}  // extern "C"
