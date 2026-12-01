#ifndef VANCHESS_STOCKFISH_BRIDGE_H
#define VANCHESS_STOCKFISH_BRIDGE_H

#ifdef __cplusplus
extern "C" {
#endif

/**
 * Starts the embedded Stockfish UCI engine on a dedicated background pthread
 * (with an 8 MB stack) and redirects Stockfish's C++ std::cin / std::cout
 * streambufs without altering process file descriptors.
 *
 * Idempotent: if the engine is already running, updates the line callback and
 * context atomically and returns immediately.
 *
 * @param on_line Callback invoked once for each complete newline-terminated
 *                line emitted by Stockfish (newline stripped). May be invoked
 *                from any Stockfish thread; must not block or call std::cout.
 * @param ctx     Opaque caller-owned context pointer forwarded to on_line.
 */
void vc_stockfish_start(void (*on_line)(const char *line, void *ctx), void *ctx);

/**
 * Enqueues a UCI command line to be read by Stockfish's UCI loop.
 * Thread-safe and non-blocking. A trailing newline is appended automatically
 * if not already present. Safe to call immediately after vc_stockfish_start.
 *
 * @param command NUL-terminated UCI command string (e.g. "uci", "go depth 12").
 */
void vc_stockfish_send(const char *command);

/**
 * Returns 1 if the Stockfish engine thread is currently running, 0 otherwise.
 * Thread-safe.
 */
int vc_stockfish_is_running(void);

#ifdef __cplusplus
}
#endif

#endif /* VANCHESS_STOCKFISH_BRIDGE_H */
