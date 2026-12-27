#include <chrono>
#include <cmath>
#include <cstdio>
#include <cerrno>
#include <iterator>
#include <cstdlib>
#include <filesystem>
#include <memory>
#include <mutex>
#include <thread>
#include <string>
#if defined(_WIN32)
#include <windows.h>
#else
#include <dlfcn.h>
#include <spawn.h>
#include <sys/wait.h>
#include <unistd.h>
extern char** environ;
#endif
#define HL_NAME(n) ui_##n
#include <hl.h>
#include "ui_internal.h"

using Clock = std::chrono::steady_clock;
std::atomic<int> ui_modal_depth{0};

struct WatchState {
	std::mutex mutex;
	Clock::time_point heartbeat = Clock::now();
	std::chrono::duration<double> timeout;
	bool paused = false;
	bool expired = false;
	bool reported = false;
	std::atomic<bool> stopped{false};
};

struct WatchOwner {
	void (*finalize)(WatchOwner*);
	std::shared_ptr<WatchState>* state;
};

struct Sentinel {
	WatchOwner* owner;
	vclosure* callback;
};

static void finalize_owner(WatchOwner* owner) {
	if (!owner->state)
		return;
	(*owner->state)->stopped.store(true);
	delete owner->state;
	owner->state = nullptr;
}

static std::filesystem::path reporter_path() {
#if defined(_WIN32)
	HMODULE module = nullptr;
	if (!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT, reinterpret_cast<LPCWSTR>(&reporter_path), &module))
		return {};
	wchar_t path[32768];
	DWORD length = GetModuleFileNameW(module, path, static_cast<DWORD>(std::size(path)));
	if (!length || length >= std::size(path))
		return {};
	return std::filesystem::path(path).parent_path() / L"minta-ui-watchdog.exe";
#else
	Dl_info info{};
	if (!dladdr(reinterpret_cast<const void*>(&reporter_path), &info) || !info.dli_fname)
		return {};
	return std::filesystem::absolute(info.dli_fname).parent_path() / "minta-ui-watchdog";
#endif
}

// the worker never calls into the VM and never interrupts a Haxe thread
static void monitor(std::shared_ptr<WatchState> state, std::filesystem::path reporter, bool debugging) {
#if defined(_WIN32)
	HANDLE child = nullptr;
#else
	pid_t child = 0;
#endif
	while (!state->stopped.load()) {
		std::this_thread::sleep_for(std::chrono::milliseconds(50));
#if defined(_WIN32)
		if (child && WaitForSingleObject(child, 0) != WAIT_TIMEOUT) {
			CloseHandle(child);
			child = nullptr;
		}
#else
		if (child) {
			pid_t result = waitpid(child, nullptr, WNOHANG);
			if (result == child || (result < 0 && errno == ECHILD)) child = 0;
		}
#endif
		bool overdue = false;
		{
			std::lock_guard lock(state->mutex);
			if (state->paused || ui_modal_depth.load() || debugging
#if defined(_WIN32)
				|| IsDebuggerPresent()
#endif
			) {
				state->heartbeat = Clock::now();
				state->expired = false;
				state->reported = false;
				continue;
			}
			overdue = Clock::now() - state->heartbeat >= state->timeout;
			if (!overdue) {
				state->reported = false;
				continue;
			}
			if (state->reported)
				continue;
			state->expired = true;
			state->reported = true;
		}
		fprintf(stderr, "MintaVM watchdog: no heartbeat for %.3g seconds\n", state->timeout.count());
		fflush(stderr);
		if (child || reporter.empty() || state->stopped.load() || getenv("AI_AGENT"))
			continue;
		try {
#if defined(_WIN32)
			std::wstring path = reporter.wstring();
			std::wstring argv = L"\"" + path + L"\" " + std::to_wstring(GetCurrentProcessId()) + L" " + std::to_wstring(state->timeout.count());
			STARTUPINFOW start{};
			start.cb = sizeof(start);
			PROCESS_INFORMATION proc{};
			if (CreateProcessW(path.c_str(), argv.data(), nullptr, nullptr, FALSE, 0, nullptr, nullptr, &start, &proc)) {
				CloseHandle(proc.hThread);
				child = proc.hProcess;
			}
#else
#if !defined(__APPLE__)
			if (!getenv("DISPLAY") && !getenv("WAYLAND_DISPLAY"))
				continue;
#endif
			std::string path = reporter.string();
			std::string pid = std::to_string(getpid());
			std::string timeout = std::to_string(state->timeout.count());
			char* argv[] = {path.data(), pid.data(), timeout.data(), nullptr};
			pid_t process;
			if (posix_spawn(&process, path.c_str(), nullptr, nullptr, argv, environ) == 0)
				child = process;
#endif
		} catch (...) {
			// a failed GUI launch must not affect the monitored application
		}
	}
#if defined(_WIN32)
	if (child)
		CloseHandle(child);
#else
	// reap a running reporter without touching the application or its VM
	if (child)
		while (waitpid(child, nullptr, 0) < 0 && errno == EINTR) {}
#endif
}

HL_PRIM Sentinel* HL_NAME(ui_start_sentinel)(double timeout, vclosure* callback) {
	if (!std::isfinite(timeout) || timeout <= 0)
		return nullptr;
	Sentinel* sentinel = static_cast<Sentinel*>(hl_gc_alloc_raw(sizeof(Sentinel)));
	sentinel->callback = callback;
	sentinel->owner = nullptr;
	WatchOwner* owner = static_cast<WatchOwner*>(hl_gc_alloc_finalizer(sizeof(WatchOwner)));
	owner->finalize = finalize_owner;
	owner->state = nullptr;
	// the allocation of the owner may have made the sentinel visible to concurrent marking
	hl_gc_write_barrier(&sentinel->owner);
	sentinel->owner = owner;
	try {
		auto state = std::make_shared<WatchState>();
		state->timeout = std::chrono::duration<double>(timeout);
		owner->state = new std::shared_ptr<WatchState>(state);
		std::thread(monitor, state, reporter_path(), hl_detect_debugger()).detach();
	} catch (...) {
		finalize_owner(owner);
		return nullptr;
	}
	return sentinel;
}

HL_PRIM Sentinel* HL_NAME(ui_watchdog_start)(double timeout) {
	return HL_NAME(ui_start_sentinel)(timeout, nullptr);
}

static WatchState* get_state(Sentinel* s) {
	if (!s || !s->owner || !s->owner->state)
		return nullptr;
	auto* state = s->owner->state->get();
	return state->stopped.load() ? nullptr : state;
}

HL_PRIM void HL_NAME(ui_sentinel_tick)(Sentinel* s) {
	auto* state = get_state(s);
	if (!state)
		return;
	bool expired;
	{
		std::lock_guard lock(state->mutex);
		expired = state->expired;
		state->heartbeat = Clock::now();
		state->expired = false;
		state->reported = false;
	}
	// legacy callbacks run only when the caller reaches this safe point
	if (expired && s->callback)
		hl_dyn_call(s->callback, nullptr, 0);
}

HL_PRIM void HL_NAME(ui_sentinel_pause)(Sentinel* s, bool pause) {
	auto* state = get_state(s);
	if (!state)
		return;
	std::lock_guard lock(state->mutex);
	state->paused = pause;
	state->heartbeat = Clock::now();
	state->expired = false;
	state->reported = false;
}

HL_PRIM bool HL_NAME(ui_sentinel_is_paused)(Sentinel* s) {
	auto* state = get_state(s);
	if (!state)
		return true;
	std::lock_guard lock(state->mutex);
	return state->paused;
}

HL_PRIM void HL_NAME(ui_watchdog_stop)(Sentinel* s) {
	if (auto* state = get_state(s))
		state->stopped.store(true);
}

#define _SENTINEL _ABSTRACT(ui_sentinel)
DEFINE_PRIM(_SENTINEL, ui_start_sentinel, _F64 _FUN(_VOID,_NO_ARG));
DEFINE_PRIM(_SENTINEL, ui_watchdog_start, _F64);
DEFINE_PRIM(_VOID, ui_sentinel_tick, _SENTINEL);
DEFINE_PRIM(_VOID, ui_sentinel_pause, _SENTINEL _BOOL);
DEFINE_PRIM(_BOOL, ui_sentinel_is_paused, _SENTINEL);
DEFINE_PRIM(_VOID, ui_watchdog_stop, _SENTINEL);
