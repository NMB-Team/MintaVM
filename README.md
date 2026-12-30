# MintaVM

[![Build status](https://github.com/NMB-Team/MintaVM/actions/workflows/build.yml/badge.svg)](https://github.com/NMB-Team/MintaVM/actions/workflows/build.yml)

MintaVM runs Haxe programs on your machine. Give `minta` an `.hl` file and it compiles the bytecode for your CPU and runs the result. It also handles memory and loads any native extensions the program needs. A command-line tool can run with just the VM. For a desktop window and graphics, add [Bael](https://github.com/NMB-Team/Bael) when you need it.

## Run a Haxe program

Download the archive for your platform from [MintaVM Nightly Build](https://github.com/NMB-Team/MintaVM/releases/tag/latest). Keep the archive's directory layout when you extract it and add the directory containing `minta` to your path.

The nightly Windows x64 and Linux x64 packages include the VM. The Linux ARM64 package provides the updater, not the VM or JIT. macOS build presets are available in the source tree, but CI builds and release packages for macOS are currently unavailable.

With [Haxe](https://haxe.org/download/) installed, save this as `Main.hx`:

```haxe
class Main {
    static function main() {
        Sys.println("Hello from MintaVM!");
    }
}
```

Then run:

```sh
haxe -main Main -hl hello.hl
minta hello.hl
```

The `-hl` target and `.hl` extension stay the same. You don't need a compiler plugin, a graphics library, or a new project template for this example.

## Build the runtime

You'll need Python 3, CMake 3.21 or newer, and a C compiler with C23 support. On Windows, use an MSVC toolset with C23 `typeof` support. If you're compiling generated Haxe C code by hand, use `-std=c23` (or `-std=c2x` on older GCC or Clang) or `/std:clatest` on MSVC.

Start with the VM and runtime alone:

```sh
python3 tools/build.py --modules core --no-open
```

On Windows, run `build.bat --modules core --no-open` instead. On Linux and macOS, `bash build.sh` is a shortcut to the same launcher. The launcher prints the install directory under `build/bin/`. Build files live separately under `build/launcher/`, so you can keep a debug build beside a release build.

- Omit `--modules` to use the CMake defaults. Or pick the modules your app needs from `fmt`, `ssl`, `ui`, `uv`, `mysql`, `sqlite`, and `nipa`.
- Use `--test` to run CTest, or pass a filter such as `--test jit`. The Haxe tests require `haxe` on your path.
- Run `cmake --list-presets` to see the available presets. The [build workflow](.github/workflows/build.yml) shows how the release packages are built. See the [Brewfile](Brewfile) for macOS dependencies.

### Windows 7 SP1 x64 (legacy)

Windows 7 SP1 is available as a separate, opt-in build profile. Successful legacy CI builds publish `minta-latest-win7-x64.zip` alongside the ordinary files in the [nightly release](https://github.com/NMB-Team/MintaVM/releases/tag/latest). The archive is for manual installation and is not used by the normal updater. The VM, JIT, garbage collector, stack overflow recovery, native wxWidgets UI and watchdog have been tested on a physical Windows 7 SP1 x64 machine. The standard Windows build and nightly release remain unchanged.

Build on a supported Windows development host with Python 3, Haxe, a current CMake and Ninja, and the MSVC v143 14.44 x64 toolset installed through Visual Studio Installer. Visual Studio 2022 and Visual Studio 2026 can both be used as hosts with the matching toolset installed.

From a normal Command Prompt, run:

```bat
python tools/build.py --preset windows-legacy-x64-release --test all --no-open
```

The launcher uses `vswhere` to find an installed instance with MSVC 14.44, initializes its x64 environment, and uses Ninja. A matching developer environment is reused when already active. Visual Studio's bundled CMake and Ninja are used when the tools are not on `PATH`. The launcher refreshes an incompatible legacy configure cache automatically.

The install directory is `build/bin/windows-legacy-x64-release`. Copy it to a new directory on the fully updated Windows 7 SP1 machine. Keep any [matching legacy Bael build](https://github.com/NMB-Team/Bael#windows-7-sp1-x64-legacy) and native modules beside the runtime. Do not mix these binaries with the standard nightly installation. The regular runtime and Bael updater commands are not supported in this profile; update the legacy installation manually with matching builds.

### Native allocator

The CMake build selects the allocator for internal GC bookkeeping and
the backing blocks of `hl_malloc` at build time. Managed GC pages and
JIT executable memory continue to use their existing allocation paths.

- `-DMINTA_ALLOCATOR=auto` (default): mimalloc 3.7.3 on modern shared Linux/MSVC x64 or arm64, system allocator elsewhere, including Windows 7.
- `-DMINTA_ALLOCATOR=mimalloc`: explicitly select the bundled mimalloc source; Windows 7 is experimental in this mode.
- `-DMINTA_ALLOCATOR=system`: use the standard C allocator without downloading mimalloc.

For example, `python3 tools/build.py --modules core --no-open -- -DMINTA_ALLOCATOR=system`.
mimalloc is linked privately without replacing the process CRT allocator.

Make builds remain offline by default. To enable mimalloc on Linux
x64/arm64, provide the extracted, pinned mimalloc 3.7.3 source directory:
`make MINTA_ALLOCATOR=mimalloc MINTA_MIMALLOC_SOURCE=/path/to/mimalloc-3.7.3`.
Run `make clean` before changing the allocator.

## Use native code or add graphics

Public C headers are in [`include/`](include). Native extensions still use `.hdll` and the `hl_*` API. MintaVM provides compatibility library names for existing build scripts: Windows forwards `libhl.dll` to `libminta.dll`, and Unix installs `libhl` aliases.

For Haxe workflows that invoke the runtime through Haxelib, register the [compiler integration](integrations/haxe) under both names. The second entry is the name Haxe expects to call:

```sh
haxelib dev minta /path/to/MintaVM/integrations/haxe
haxelib dev hashlink /path/to/MintaVM/integrations/haxe
```

Point the `MINTA` environment variable at the runtime installation directory.

For a standard installation, if your app uses [Nipa](https://github.com/NMB-Team/Nipa) or needs Bael for graphics, run `minta bael install`. Use `minta bael status` to see what's installed and `minta bael update` to update it. Bael is maintained and updated separately from the VM. Use `minta bael reinstall` to replace its managed files or `minta bael remove` to uninstall it.

## Update the runtime

The commands below are for standard installations, not the Windows 7 legacy profile.

Use `minta update --check` to see what would change, then `minta update` to apply it. The updater works on the installation that contains the running executable, not your current project directory. It can repair missing or changed files from the runtime package and leaves files it doesn't manage alone.

## Concurrent garbage collection

Concurrent marking is available with the new write-barrier API.
It is opt-in while existing native extensions are migrated:
set `HL_GC_CONCURRENT=1` (or a positive number of marking workers) before
running `minta`. An unset value or `HL_GC_CONCURRENT=0` keeps stop-the-world
collection. HLC also requires generated code that defines
`HLC_WRITE_BARRIERS`.

Rebuild native extensions with the new runtime headers and put a write
barrier before overwriting GC pointers in heap memory.
Use `HL_GC_VERIFY=1` in a diagnostic run to check concurrent marking
coverage.

## Try lazy compilation on Windows x64

The VM normally compiles functions when the program starts. With `minta --lazy-jit hello.hl`, functions are compiled when first called. That can reduce startup work when much of the program is unused at launch, but it moves some cost to the first call. Compare both modes on your own workload. Debugging and hot reload still use eager compilation.

## Native desktop UI

The optional `ui` module uses wxWidgets on Windows, Linux and macOS. It does not initialize a GUI until the application asks for one. Build without the module using `--modules core`; no wxWidgets or GTK dependency is linked into the VM. Windows builds fetch the pinned wxWidgets 3.4.0 sources. On Linux install the distribution's wxGTK development package (e.g. `libwxgtk3.2-dev`); macOS requires wxWidgets 3.2 or newer. The Linux package requires the corresponding system wxGTK runtime.

Register the Haxe integration as `minta`, then compile this example with `haxe -lib minta -main Main -hl app.hl`:

```haxe
import minta.ui.App;
import minta.ui.Window;

class Main {
	static function main() {
		var window = new Window("Native application");
		var label = window.label("Hello from MintaVM");
		window.button("Change text", function() label.text = "Hello again");
		window.show();
		App.run();
	}
}
```

Create, update and destroy widgets on the main thread. Native parent windows own their children; destroying a window invalidates its child handles. The API also supports panels, text inputs, checkboxes and lists. Existing `hl.UI` dialogs, log windows, file selection and clipboard bindings remain available.

`minta.ui.Watchdog` watches heartbeats on a native worker, reports missed heartbeats through a separate `minta-ui-watchdog` process, and never injects code into a stalled thread. Call `tick()` regularly and pause it for intentional long waits; `stop()` ends monitoring. Keep the reporter executable next to `ui.hdll`. If the GUI cannot be opened, the timeout is still logged to stderr. Legacy sentinel callbacks run only when the caller reaches its next `tick()` after a timeout.

## License

See [LICENSE](LICENSE).
