<div align=center>

# MintaVM

[![Build Status](https://github.com/NMB-Team/MintaVM/workflows/Build/badge.svg "GitHub Actions")](https://github.com/NMB-Team/MintaVM/actions?query=workflow%3ABuild)
</div>

### MintaVM is a virtual machine for Haxe

> [!NOTE]
> Darwin/macOS builds and tests are temporarily disabled in the GitHub Actions workflow. macOS release artifacts are temporarily unavailable.

## Repository structure

See [Project structure](docs/project-structure.md) for source ownership, build modules, and compatibility paths.

## Quick build

Run `build.bat` on Windows or `bash build.sh` on Linux and macOS (Python 3 required).
The launcher configures CMake, builds, collects an installation, and opens the
binaries folder. Release is the default; repeated runs compile only changed sources.

```sh
python tools/build.py --config Debug --no-open
python tools/build.py --modules core --no-open
python tools/build.py --modules fmt,uv,mysql --jobs 8 --no-open
python tools/build.py --modules core --test --no-open
python tools/build.py --test "jit_|updater_" --no-open
```

`--modules` selects optional `fmt`, `ssl`, `ui`, `uv`, `mysql`, `sqlite`, and `nipa`
libraries. Every selection includes the VM/runtime; `core` disables the optional
libraries. Omitting `--modules` keeps CMake defaults and cached library settings.
Selections have separate build and output folders.

`--test` enables and runs all available CTest tests. An optional expression
matches test names, such as `--test jit` or `--test updater`. Tests require Haxe;
libuv sample tests are included only when `uv` is enabled.

Use `--preset` to choose a CMake target, such as `windows-mingw-release`,
`linux-debug`, or `macos-arm64-release`. Run `cmake --list-presets` for the full
list. `--config` also supports `RelWithDebInfo` and `MinSizeRel`.
`--jobs N` controls parallelism (up to eight jobs by default). Extra CMake
options go after `--`, for example `-- -DWITH_SYSTEM_PCRE2=ON`.

Builds live in `build/launcher/<profile>` and collected binaries in
`build/bin/<profile>`, with public headers under `include/`. Installation removes
obsolete files from that profile's previous install manifest. Use `--no-open`
for terminal and CI runs; headless Linux prints the output path without opening
an explorer. The existing compiler and dependency requirements below still apply.

GitHub Actions uses the same launcher and reads its `build-dir` and `install-dir`
step outputs to verify the installation and create release archives.

## Building on Linux/OSX

MintaVM and generated HLC applications require C23 mode. CMake builds require CMake 3.21 or newer. Make builds detect `-std=c23` or the older `-std=c2x` spelling and fail if neither supports `nullptr`.

MintaVM is distributed with some graphics libraries allowing to develop various applications, you can manually disable the libraries you want to compile in Makefile.
Here's the dependencies that you install in order to compile all the libraries:

* fmt: libpng-dev libturbojpeg-dev libvorbis-dev
* ssl: libmbedtls-dev
* uv: libuv1-dev
* sqlite: libsqlite3-dev
* updater HTTPS: libcurl4-openssl-dev

To install all dependencies on the latest **Ubuntu**, for example:

`sudo apt-get install cmake libpng-dev libturbojpeg-dev libvorbis-dev libmbedtls-dev libuv1-dev libsqlite3-dev libcurl4-openssl-dev`

For 16.04, see [this note](https://hashlink.haxe.org).

To install all dependencies on the latest **Fedora**, for example:

`sudo dnf install cmake libpng-devel turbojpeg-devel libvorbis-devel mbedtls-devel libuv-devel sqlite-devel libcurl-devel`

**And on OSX:**

`brew bundle` to install the dependencies listed in [Brewfile](Brewfile).

Once the system dependencies are installed, run `make`. The first build uses
CMake to download the pinned zlib-ng and minizip-ng sources into `third_party/`.

To be able to use minta binary with the debugger you can then call:

`sudo make codesign_osx`

To install minta binaries on your system you can then call:

`make install`

## Haxe compiler integration

The Haxelib package is `minta`. Haxe still invokes `haxelib run hashlink`
for native compilation and running bytecode, so register this checkout under
both names:

```sh
haxelib dev minta /path/to/minta/integrations/haxe
haxelib dev hashlink /path/to/minta/integrations/haxe
```

Set `MINTA` to the runtime installation directory. The compiler target, bytecode
extension, and native ABI retain their `hl` names.

## Native library compatibility

Existing `.hdll` extensions keep their standard `hl_*` API and native type ABI.
On Windows, `libhl.dll` forwards its exports to `libminta.dll`; it contains no
separate VM or GC. Unix builds install the legacy `libhl` library names as
symbolic links to `libminta`. Existing extensions can keep linking against `hl`. The legacy `hl` command
also runs MintaVM; `minta` is the primary command.

## Building on Windows

Use CMake to build MintaVM with MSVC. Bael is installed separately.

```sh
cmake -S . -B build -A x64
cmake --build build --config Release --parallel
```

CMake downloads the pinned zlib-ng and minizip-ng sources automatically.

MSVC builds use `/std:clatest` and require a toolset with C23 `typeof` support; the existing MintaVM headers provide MSVC's `nullptr` compatibility definition.

When compiling generated HLC code manually, pass `-std=c23` (`-std=c2x` on older GCC/Clang versions) or `/std:clatest` with MSVC. For example, from a directory containing generated `hello.c`:

```sh
cc -std=c23 -I. -I/usr/local/include hello.c -L/usr/local/lib -lminta -lm -o hello
```

See the native library directories under `libs/` for library-specific build information.

## Bael

Bael is an optional component and is not included with MintaVM.

Install it with:

```sh
minta bael install
```

Update it independently:

```sh
minta bael update
```

Reinstall the latest verified release, replacing all Bael-managed files:

```sh
minta bael reinstall
```

Check the installed version:

```sh
minta bael status
```

Remove it:

```sh
minta bael remove
```

Bael uses `.bael-manifest`; `minta update` owns `.minta-manifest` and manages MintaVM only. Removal preserves modified files and retains the Bael manifest until they are restored or moved.

Build Bael from source independently in the [Bael repository](https://github.com/NMB-Team/Bael).

## Self-update

Run `minta update` to check the latest MintaVM release. It verifies every managed installation file by size and SHA-256, repairs missing or modified official files, and installs newer releases. Files not managed by MintaVM are preserved. `minta update --check` reports changes without installing them; `minta update --force` reinstalls managed files.

The installation is located from the running `minta` executable, regardless of the current directory. System-wide Linux installations may require running with sufficient permissions; the updater does not invoke `sudo`.

Linux ARM64 releases include a native `minta` updater command. The VM/JIT remains unavailable on ARM64.

The updater uses the latest release archives offered for manual download: ZIP on Windows and tar.gz on Linux. A per-platform manifest records the managed files. The updater verifies the manifest and archive against their GitHub release asset SHA-256 digests, then verifies extracted files before changing the installation.

## Command-line logos

`minta --ulogo` shows the plain fallback logo and MintaVM version, then exits.
The default banner uses the plain fallback when terminal colors are unavailable.

## Debugging

You can debug Haxe/MintaVM applications by using the [Visual Studio Code Debugger](https://marketplace.visualstudio.com/items?itemName=HaxeFoundation.haxe-hl)

## Documentation

Read the [Documentation](https://github.com/HaxeFoundation/hashlink/wiki) in the upstream runtime wiki.

## Optional lazy JIT

On Windows x64, `minta --lazy-jit program.hl` emits stable first-call stubs during
initialization and compiles each function when invoked. `--eager-jit` restores
the default eager compilation. Embedders can pass `HL_MODULE_LAZY_JIT` to
`hl_module_init`.

Compilation is serialized across lazy modules. Each stub publishes its cached
target atomically after relocation, instruction-cache synchronization, and
Windows unwind registration. Existing closures, object methods, and native
callbacks keep the same stable entry address. Bytecode stays resident until
module teardown. Compiled functions retain their source mappings for exception
stacks and profiling.

Debugging, hot reload, and code dumps use eager compilation. Other platforms
also fall back to eager compilation. Lazy mode trades lower startup compilation
work for first-call latency, an indirect dispatch on subsequent calls, and a
separate executable allocation per compiled function. Applications that execute
most functions during startup may benefit less or become slower.
