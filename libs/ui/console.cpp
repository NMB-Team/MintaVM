#if defined(_WIN32)
#include <windows.h>
#include <cstdio>
#endif
#define HL_NAME(n) ui_##n
#include <hl.h>

#if defined(_WIN32)
static void reattach_std() {
	freopen("CONIN$", "r", stdin);
	freopen("CONOUT$", "w", stdout);
	freopen("CONOUT$", "w", stderr);
}
#endif

HL_PRIM bool HL_NAME(ui_create_console)() {
#if defined(_WIN32)
	if (AllocConsole()) {
		reattach_std();
		return true;
	}
#endif
	return false;
}

HL_PRIM bool HL_NAME(ui_attach_console)(int pid) {
#if defined(_WIN32)
	if (AttachConsole(pid)) {
		reattach_std();
		return true;
	}
#endif
	return false;
}

HL_PRIM void HL_NAME(ui_close_console)() {
#if defined(_WIN32)
	FreeConsole();
#endif
}

DEFINE_PRIM(_BOOL, ui_create_console, _NO_ARG);
DEFINE_PRIM(_BOOL, ui_attach_console, _I32);
DEFINE_PRIM(_VOID, ui_close_console, _NO_ARG);
