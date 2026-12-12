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
