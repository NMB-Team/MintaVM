#!/usr/bin/env python3
import argparse
import json
import os
import platform
import re
import shutil
import subprocess
import sys
from pathlib import Path

MODULES = ("fmt", "ssl", "ui", "uv", "mysql", "sqlite", "nipa")


def legacy_compiler(env):
	version = env.get("VCTOOLSVERSION", "")
	tools = env.get("VCTOOLSINSTALLDIR")
	if not version.startswith("14.44.") or not tools or not env.get("VSINSTALLDIR") or env.get("VSCMD_ARG_TGT_ARCH", "").lower() != "x64":
		return None
	compiler = Path(tools) / "bin" / "Hostx64" / "x64" / "cl.exe"
	active = shutil.which("cl.exe", path=env.get("PATH", ""))
	return compiler if active and compiler.is_file() and Path(active).resolve() == compiler.resolve() else None


def activate_legacy_msvc():
	env = dict(os.environ)
	compiler = legacy_compiler(env)
	if compiler is None:
		installer = Path(env.get("PROGRAMFILES(X86)", r"C:\Program Files (x86)")) / "Microsoft Visual Studio" / "Installer"
		vswhere = installer / "vswhere.exe"
		if not vswhere.is_file():
			found = shutil.which("vswhere.exe")
			if not found:
				raise ValueError("Visual Studio Installer (vswhere.exe) was not found. Install MSVC v143 14.44 and the Windows SDK.")
			vswhere = Path(found)
		result = subprocess.run([str(vswhere), "-products", "*", "-prerelease", "-format", "json", "-utf8"], check=True, capture_output=True)
		instances = json.loads(result.stdout.decode("utf-8-sig"))
		# discard a previously activated developer prompt before switching toolsets
		clean = dict(env)
		if "__VSCMD_PREINIT_PATH" in clean:
			clean["PATH"] = clean["__VSCMD_PREINIT_PATH"]
		for key in list(clean):
			if key.startswith(("VSCMD_", "__VSCMD_", "VCTOOLS", "WINDOWSSDK", "UNIVERSALCRT", "UCRT", "FRAMEWORKDIR", "FRAMEWORKVERSION")) or key in (
				"VSINSTALLDIR", "VCINSTALLDIR", "VISUALSTUDIOVERSION", "DEVENVDIR", "VCTARGETSPATH", "EXTENSIONSDKDIR", "NETFXSDKDIR", "INCLUDE", "LIB", "LIBPATH", "WINDOWSLIBPATH", "VSCMD_VER"):
				clean.pop(key)
		for instance in instances:
			install = Path(instance["installationPath"])
			vcvars = install / "VC" / "Auxiliary" / "Build" / "vcvarsall.bat"
			toolsets = install / "VC" / "Tools" / "MSVC"
			if not vcvars.is_file() or not any((path / "bin" / "Hostx64" / "x64" / "cl.exe").is_file() for path in toolsets.glob("14.44.*")):
				continue
			result = subprocess.run([clean.get("COMSPEC", "cmd.exe"), "/d", "/u", "/c", "call", str(vcvars), "x64", "-vcvars_ver=14.44", ">nul", "&&", "set"], env=clean, capture_output=True)
			if result.returncode != 0:
				continue
			activated = {}
			for line in result.stdout.decode("utf-16le", errors="replace").lstrip("\ufeff").splitlines():
				key, separator, value = line.partition("=")
				if separator and key:
					activated[key.upper()] = value
			compiler = legacy_compiler(activated)
			if compiler is not None:
				env = activated
				break
		if compiler is None:
			raise ValueError("MSVC v143 14.44 x64 could not be activated. Install the matching toolset and Windows SDK in Visual Studio Installer.")

	# Visual Studio can supply CMake and Ninja even when they are not on PATH
	install = Path(env["VSINSTALLDIR"])
	cmake_tools = install / "Common7" / "IDE" / "CommonExtensions" / "Microsoft" / "CMake"
	for name, directory in (("cmake.exe", cmake_tools / "CMake" / "bin"), ("ninja.exe", cmake_tools / "Ninja")):
		if not shutil.which(name, path=env.get("PATH", "")) and (directory / name).is_file():
			env["PATH"] = str(directory) + os.pathsep + env["PATH"]
		if not shutil.which(name, path=env.get("PATH", "")):
			raise ValueError(f"{name} was not found. Install CMake and Ninja or the Visual Studio CMake tools.")
	os.environ.clear()
	os.environ.update(env)
	print(f"Using MSVC {env['VCTOOLSVERSION']} (x64): {compiler}", flush=True)
	return compiler


def refresh_legacy_cache(configure, build, compiler):
	cache = build / "CMakeCache.txt"
	if not cache.is_file() or "--fresh" in configure:
		return
	values = {}
	for line in cache.read_text(encoding="utf-8", errors="replace").splitlines():
		if not line.startswith(("#", "//")) and ":" in line and "=" in line:
			key, _, value = line.partition("=")
			values[key.split(":", 1)[0]] = value
	compilers = (values.get("CMAKE_C_COMPILER"), values.get("CMAKE_CXX_COMPILER"))
	if values.get("CMAKE_GENERATOR") != "Ninja" or any(not cached or Path(cached).resolve() != compiler.resolve() for cached in compilers):
		print("Refreshing legacy CMake cache for Ninja and MSVC 14.44", flush=True)
		configure.append("--fresh")


def resolve_modules(selection):
	requested = {name.strip().lower() for name in selection.split(",")}
	unknown = requested.difference((*MODULES, "core"))
	if unknown:
		valid = ", ".join(("core", *MODULES))
		raise ValueError(f"unknown module(s): {', '.join(repr(name) for name in sorted(unknown))}. Choose from {valid}")

	requested.discard("core")
	return requested


def installed_paths(manifest, output):
	if not manifest.is_file():
		return set()

	output = output.resolve()
	paths = (Path(line) for line in manifest.read_text(encoding="utf-8").splitlines() if line)
	paths = (path.parent.resolve() / path.name for path in paths)
	return {path for path in paths if output in path.parents}


def install_binaries(root, build, output, config):
	manifest = build / "install_manifest.txt"
	previous = installed_paths(manifest, output)

	subprocess.run(["cmake", "--install", str(build), "--config", config, "--prefix", str(output)], cwd=root, check=True)
	current = installed_paths(manifest, output)

	for obsolete in previous - current:
		obsolete.unlink(missing_ok=True)


def run_tests(root, build, config, selection):
	command = ["ctest", "--test-dir", str(build), "-C", config]
	if selection != "all":
		command.extend(["-R", selection])

	env = {**os.environ, "PATH": str(build / "bin") + os.pathsep + os.environ.get("PATH", "")}
	result = subprocess.run([*command, "--show-only=json-v1"], cwd=root, env=env, check=True, capture_output=True, text=True)
	if not json.loads(result.stdout)["tests"]:
		raise ValueError(f"no CTest tests match {selection!r}")

	subprocess.run([*command, "--output-on-failure"], cwd=root, env=env, check=True)


def main():
	parser = argparse.ArgumentParser(description="Build MintaVM and open the compiled binaries folder")
	parser.add_argument("--preset", help="CMake configure preset (auto-detected by default)")
	parser.add_argument("--jobs", type=int, help="maximum parallel build jobs (up to 8 by default)")
	parser.add_argument("--config", choices=("Release", "Debug", "RelWithDebInfo", "MinSizeRel"))
	parser.add_argument("--modules", help="comma-separated native libraries; use core for the VM and runtime alone")
	parser.add_argument("--test", nargs="?", const="all", metavar="REGEX", help="enable and run CTest, optionally matching test names")
	parser.add_argument("--no-open", action="store_true", help="do not open the binaries folder")
	parser.add_argument("cmake_args", nargs=argparse.REMAINDER, help="extra CMake options after --")
	args = parser.parse_args()
	config = args.config or ("Debug" if args.preset and args.preset.endswith("-debug") else "Release")

	root = Path(__file__).resolve().parent.parent
	system = platform.system()
	if system not in ("Windows", "Linux", "Darwin"):
		parser.error("this launcher supports Windows, Linux, and macOS")
	if args.jobs is not None and args.jobs < 1:
		parser.error("--jobs must be positive")

	arm64 = platform.machine().lower() in ("arm64", "aarch64")
	if system == "Windows":
		host = "windows-arm64" if arm64 else "windows-x64"
	elif system == "Darwin":
		host = "macos-arm64" if arm64 else "macos-x64"
	else:
		host = "linux"

	preset_config = "debug" if config == "Debug" else "release"
	preset = args.preset or host + "-" + preset_config
	if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.-]*", preset):
		parser.error("preset names must contain only letters, digits, dots, underscores, or hyphens")

	legacy_compiler_path = None
	if preset.startswith("windows-legacy-x64-"):
		if system != "Windows":
			parser.error("the Windows legacy preset requires a Windows development host")
		legacy_compiler_path = activate_legacy_msvc()

	modules = resolve_modules(args.modules) if args.modules is not None else None
	profile = preset
	if args.config and not preset.endswith("-" + config.lower()):
		profile += "-" + config.lower()
	if modules is not None:
		profile += "-" + ("-".join(sorted(modules)) or "core")

	build = root / "build" / "launcher" / profile
	output = root / "build" / "bin" / profile
	configure = [
		"cmake", "--preset", preset, "-B", str(build),
		f"-DCMAKE_BUILD_TYPE={config}", "-DFLAT_INSTALL_TREE=ON", "-DBUILD_TESTING=OFF",
	]
	extra = args.cmake_args
	configure.extend(extra[1:] if extra[:1] == ["--"] else extra)
	if modules is not None:
		configure.extend(f"-DWITH_{name.upper()}={'ON' if name in modules else 'OFF'}" for name in MODULES)
	if args.test is not None:
		configure.append("-DBUILD_TESTING=ON")

	if legacy_compiler_path is not None:
		refresh_legacy_cache(configure, build, legacy_compiler_path)
		configure.extend(f"-DCMAKE_{language}_COMPILER={legacy_compiler_path.as_posix()}" for language in ("C", "CXX"))

	subprocess.run(configure, cwd=root, check=True)
	jobs = args.jobs or min(8, os.cpu_count() or 1)
	subprocess.run(["cmake", "--build", str(build), "--config", config, "--parallel", str(jobs)], cwd=root, check=True)
	if args.test is not None:
		run_tests(root, build, config, args.test)

	install_binaries(root, build, output, config)
	print(f"Binaries: {output}", flush=True)

	github_output = os.environ.get("GITHUB_OUTPUT")
	if github_output:
		with open(github_output, "a", encoding="utf-8", newline="\n") as stream:
			stream.write(f"build-dir={build.as_posix()}\ninstall-dir={output.as_posix()}\n")

	if not args.no_open:
		if system == "Windows":
			os.startfile(output)
		elif system == "Darwin":
			subprocess.run(["open", str(output)], check=True)
		elif shutil.which("xdg-open") and (os.environ.get("DISPLAY") or os.environ.get("WAYLAND_DISPLAY")):
			subprocess.run(["xdg-open", str(output)], check=True)


if __name__ == "__main__":
	try:
		main()
	except subprocess.CalledProcessError as error:
		if error.stdout:
			print(error.stdout, file=sys.stderr, end="")
		if error.stderr:
			print(error.stderr, file=sys.stderr, end="")
		sys.exit(error.returncode)
	except (OSError, ValueError) as error:
		sys.exit(f"error: {error}")
