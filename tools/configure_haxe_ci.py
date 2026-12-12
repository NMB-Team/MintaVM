import argparse
import pathlib
import re


def main():
	parser = argparse.ArgumentParser(description="Use MintaVM's CMake builds in the upstream Haxe test runner")
	parser.add_argument("tests", type=pathlib.Path)
	args = parser.parse_args()

	runner = args.tests / "runci" / "targets" / "Hl.hx"
	source = runner.read_text(encoding="utf-8")
	start = source.index("\tstatic function buildAndRunHlc(")
	end = source.index("\n\tstatic function buildAndRun(", start)

	source = source[:start] + '''\tstatic function buildAndRunHlc(dir:String, filename:String, ?run) {
		if (run == null) run = runCommand;

		// haxe builds the executable while generating CMake output
		final executable = '$dir/$filename.exe';
		if (systemName == "Windows") {
			final debugOutput = '$dir/x64/Debug';
			final output = FileSystem.exists('$debugOutput/$filename.exe') ? debugOutput : '$dir/x64/Release';
			for (file in FileSystem.readDirectory(output)) {
				if (!FileSystem.isDirectory('$output/$file'))
					sys.io.File.copy('$output/$file', '$dir/$file');
			}
		} else {
			final path = '$dir/$filename';
			FileSystem.rename(FileSystem.isDirectory(path) ? '$path.out' : path, executable);
		}
		run(executable, []);
	}
''' + source[end:]
	source = re.sub(r"hlgen\.makefile=(?:ci|vs\d+)", "hlgen.makefile=cmake", source)
	runner.write_text(source, encoding="utf-8", newline="\n")

	sys_hxml = args.tests / "sys" / "compile-hlc.hxml"
	source = sys_hxml.read_text(encoding="utf-8")
	source = re.sub(r"hlgen\.makefile=(?:ci|vs\d+)", "hlgen.makefile=cmake", source)
	sys_hxml.write_text(source, encoding="utf-8", newline="\n")


if __name__ == "__main__":
	main()
