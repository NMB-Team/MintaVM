#!/usr/bin/env python3
import argparse
from pathlib import Path

import pefile

# known post-Windows 7 imports; dynamic resolution and delay imports are reported separately
BLOCKED_DLLS = {"d3d12.dll", "dcomp.dll", "xinput1_4.dll", "api-ms-win-core-synch-l1-2-0.dll"}
BLOCKED_SYMBOLS = {
	"CreateFile2", "GetCurrentThreadStackLimits", "GetSystemTimePreciseAsFileTime",
	"WaitOnAddress", "WakeByAddressAll", "WakeByAddressSingle", "GetOverlappedResultEx",
	"GetThreadDescription", "SetThreadDescription", "GetTempPath2W", "GetTempPath2A",
	"GetDpiForWindow", "GetDpiForSystem", "GetSystemMetricsForDpi", "AdjustWindowRectExForDpi",
	"CreateDXGIFactory2", "GetPointerInfo", "GetPointerType", "GetPointerPenInfo",
}
EXTENSIONS = {".exe", ".dll", ".hdll", ".bael"}


def audit(root):
	files = sorted(path for path in root.rglob("*") if path.is_file() and path.suffix.lower() in EXTENSIONS)
	if not files:
		raise ValueError(f"no native binaries found in {root}")
	issues = []
	for path in files:
		name = path.relative_to(root).as_posix()
		with pefile.PE(str(path), fast_load=True) as image:
			header = image.OPTIONAL_HEADER
			subsystem = (header.MajorSubsystemVersion, header.MinorSubsystemVersion)
			print(f"\n{name}: machine=0x{image.FILE_HEADER.Machine:04x}, subsystem={subsystem[0]}.{subsystem[1]}")
			if image.FILE_HEADER.Machine != 0x8664:
				issues.append(f"{name}: expected x64 PE")
			if path.suffix.lower() == ".exe" and subsystem > (6, 1):
				issues.append(f"{name}: executable subsystem requires a newer Windows version")
			image.parse_data_directories(directories=[pefile.DIRECTORY_ENTRY["IMAGE_DIRECTORY_ENTRY_IMPORT"], pefile.DIRECTORY_ENTRY["IMAGE_DIRECTORY_ENTRY_DELAY_IMPORT"]])
			for kind, directory in (("direct", "DIRECTORY_ENTRY_IMPORT"), ("delay", "DIRECTORY_ENTRY_DELAY_IMPORT")):
				for module in getattr(image, directory, []):
					dll = module.dll.decode("ascii", errors="replace").lower()
					print(f"  {kind} {dll}")
					if kind == "direct" and dll in BLOCKED_DLLS:
						issues.append(f"{name}: imports {dll}")
					for entry in module.imports:
						symbol = entry.name.decode("ascii", errors="replace") if entry.name else f"ordinal {entry.ordinal}"
						print(f"    {symbol}")
						if kind == "direct" and symbol in BLOCKED_SYMBOLS:
							issues.append(f"{name}: imports {dll}!{symbol}")
	for issue in issues:
		print(f"ERROR: {issue}")
	print(f"\nChecked {len(files)} binaries; {len(issues)} known compatibility issues.")
	return not issues


def main():
	parser = argparse.ArgumentParser(description="Audit x64 PE binaries for known Windows 7 compatibility blockers")
	parser.add_argument("root", type=Path)
	args = parser.parse_args()
	return 0 if audit(args.root) else 1


if __name__ == "__main__":
	raise SystemExit(main())
