typedef Config = {
	version:Int,
	libs:Array<String>,
	defines:haxe.DynamicAccess<String>,
	files:Array<String>
}

enum abstract BuildTemplate(String) to String {
	final CMake = "cmake";
	final Make = "make";

	public static function parse(value:String):BuildTemplate {
		return switch value {
			case "cmake": CMake;
			case "make": Make;
			case _: throw 'Unsupported build template "$value"; use cmake or make';
		};
	}
}

final class Build {
	var output:String;
	var name:String;
	var sourcesDir:String;
	var targetDir:String;
	var dataPath:String;
	var config:Config;

	public function new(dataPath, output, config) {
		this.output = output;
		this.config = config;
		this.dataPath = dataPath;

		final path = new haxe.io.Path(output);
		this.name = path.file;
		this.sourcesDir = path.dir + "/";
		this.targetDir = this.sourcesDir;
	}

	private function log(message:String) {
		if (config.defines.get("hlgen.silent") == null)
			Sys.println(message);
	}

	public function generate() {
		var tpl = config.defines.get("hlgen.makefile");
		if (tpl != null) {
			if (tpl == "1") {
				tpl = CMake;
				config.defines["hlgen.makefile"] = tpl;
			}

			generateTemplates(BuildTemplate.parse(tpl));
		}

		log('Code generated in $output');
	}

	private function isDebugBuild():Bool {
		final configuration = config.defines.get("hlgen.build.configuration");
		if (configuration == null)
			return config.defines.exists("debug");
		return switch configuration.toLowerCase() {
			case "debug": true;
			case "release": false;
			default: throw 'Invalid hlgen.build.configuration "$configuration" (expected debug or release)';
		}
	}

	public function compile() {
		final tpl = config.defines.get("hlgen.makefile");
		if (tpl == null) {
			log('Set -D hlgen.makefile for automatic native compilation');
			return 0;
		}

		final tplParse = BuildTemplate.parse(tpl);

		return switch tplParse {
			case CMake:
				compileCmake();
			case Make:
				compileMake();
		};
	}

	private function compileCmake() {
		final configuration = isDebugBuild() ? "Debug" : "Release";
		final system = Sys.systemName();
		final isWindows = system == "Windows";
		final isMac = system == "Mac" || system == "MacOS";

		final requestedArch = config.defines.get("hlgen.build.architecture");
		final cmakeArch:String = switch requestedArch {
			case "x86_64", "x64":
				"x86_64";
			case "arm64", "aarch64":
				"arm64";
			case null:
				isWindows ? "x86_64" : "native";
			case unsupported:
				log('Unsupported hlgen.build.architecture=$unsupported for CMake');
				return 1;
		}

		final sourceDir = sys.FileSystem.absolutePath(targetDir).split("\\").join("/");

		var cmakeCommand = config.defines.get("hlgen.cmake.command");
		if (cmakeCommand == null || cmakeCommand.length == 0)
			cmakeCommand = "cmake";

		final configuredGenerator = config.defines.get("hlgen.cmake.generator");
		var generator = configuredGenerator;
		if (generator == null || generator.length == 0)
			generator = Sys.getEnv("CMAKE_GENERATOR");

		final isMultiConfig = (generator != null
			&& (StringTools.startsWith(generator, "Visual Studio") || generator == "Xcode" || generator == "Ninja Multi-Config"))
			|| (isWindows && (generator == null || generator.length == 0));
		final generatorName = switch generator {
			case null | "":
				"default";
			case g:
				~/[^A-Za-z0-9._-]+/g.replace(g.toLowerCase(), "-");
		};
		final toolchain = config.defines.get("hlgen.cmake.toolchain");

		final toolchainName = toolchain == null
			|| toolchain.length == 0 ? "native" : "toolchain-" + haxe.crypto.Sha1.encode(normalizePath(toolchain)).substr(0, 8);
		final buildDir = sourceDir + "/.cmake-build/" + cmakeArch + "/" + configuration.toLowerCase() + "/" + generatorName + "/" + toolchainName;

		final configureArgs = ["-S", sourceDir, "-B", buildDir, "-DHLC_ARCH=" + cmakeArch,];
		if (!isMultiConfig)
			configureArgs.push("-DCMAKE_BUILD_TYPE=" + configuration);
		if (configuredGenerator != null && configuredGenerator.length > 0) {
			configureArgs.push("-G");
			configureArgs.push(configuredGenerator);
		}
		var minta = Sys.getEnv("MINTA");
		if (minta == null || minta.length == 0)
			minta = Sys.getEnv("HASHLINK");

		if (minta != null && minta.length > 0) {
			final mintaPaths = [];
			for (path in minta.split(";")) {
				if (path.length == 0)
					continue;

				mintaPaths.push(sys.FileSystem.absolutePath(path).split("\\").join("/"));
			}

			configureArgs.push("-DMINTA=" + mintaPaths.join(";"));
		}

		final nativePath = config.defines.get("hlgen.cmake.nativePath");
		if (nativePath != null && nativePath.length > 0)
			configureArgs.push("-DHLC_NATIVE_PATH=" + [for (path in nativePath.split(";")) haxe.io.Path.normalize(sys.FileSystem.absolutePath(path))].join(";"));
		if (toolchain != null && toolchain.length > 0)
			configureArgs.push("-DCMAKE_TOOLCHAIN_FILE=" + toolchain);

		if (isWindows) {
			final visualStudioGenerator = generator == null || generator.length == 0 || StringTools.startsWith(generator, "Visual Studio");
			if (visualStudioGenerator) {
				configureArgs.push("-A");
				configureArgs.push(switch cmakeArch {
					case "arm64": "ARM64";
					case _: "x64";
				});
			}
		} else if (isMac) {
			switch cmakeArch {
				case "x86_64":
					configureArgs.push("-DCMAKE_OSX_ARCHITECTURES=x86_64");

				case "arm64":
					configureArgs.push("-DCMAKE_OSX_ARCHITECTURES=arm64");
				case _:
			}
		}
		final configureStamp = buildDir + "/.hlgen-configure";

		final configureKey = haxe.crypto.Sha1.encode(cmakeCommand + "\n" + (generator ?? "") + "\n" + (toolchain ?? "") + "\n" + configureArgs.join("\n"));
		final cachedKey = try sys.io.File.getContent(configureStamp) catch (e:Dynamic) null;
		final cmakeCacheExists = sys.FileSystem.exists(buildDir + "/CMakeCache.txt");
		final needsConfigure = !cmakeCacheExists || cachedKey != configureKey;
		if (needsConfigure) {
			log(cmakeCommand + " " + configureArgs.join(" "));
			final code = Sys.command(cmakeCommand, configureArgs);
			if (code != 0)
				return code;
			sys.io.File.saveContent(configureStamp, configureKey);
		} else
			log("CMake configuration unchanged, skipping configure");

		final buildArgs = ["--build", buildDir, "--parallel", "--target", "hlc_app",];
		if (isMultiConfig) {
			buildArgs.push("--config");
			buildArgs.push(configuration);
		}
		log(cmakeCommand + " " + buildArgs.join(" "));
		return Sys.command(cmakeCommand, buildArgs);
	}

	private function compileMake() {
		return Sys.command("make", ["-j", "-C", targetDir].concat(isDebugBuild() ? ["DEBUG=1"] : []));
	}

	private function isBinary(bytes:haxe.io.Bytes):Bool {
		var i = 0;
		if (bytes.length >= 3 && bytes.get(0) == 0xEF && bytes.get(1) == 0xBB && bytes.get(2) == 0xBF)
			i = 3;
		final len = bytes.length;
		while (i < len)
			if (bytes.get(i++) == 0)
				return true;

		return false;
	}

	private function generateTemplates(tpl:BuildTemplate) {
		final srcDir = dataPath + "templates/" + tpl;
		final jumboBuild = switch config.defines.get("hlgen.makefile.jumbo") {
			case "1": "true";
			case value: value;
		};

		var relDir = "";
		if (config.defines["hlgen.makefilepath"] != null) {
			targetDir = config.defines.get("hlgen.makefilepath");
			if (!StringTools.endsWith(targetDir, "/") && !StringTools.endsWith(targetDir, "\\"))
				targetDir += "/";

			final sourcesAbs = normalizePath(sourcesDir);
			final targetAbs = normalizePath(targetDir);

			if (sourcesAbs == targetAbs) {
				relDir = "";
			} else if (StringTools.startsWith(sourcesAbs, targetAbs + "/")) {
				relDir = sourcesAbs.substr(targetAbs.length + 1) + "/";
			} else {
				relDir = sourcesAbs + "/";
			}
		}

		if (isPathInside(targetDir, srcDir))
			throw 'Template $tpl contains $targetDir, can cause recursive generation';

		final fileSet = new Map<String, Bool>();
		for (f in config.files)
			fileSet.set(f, true);

		final allFiles = [for (f in fileSet.keys()) f];
		allFiles.sort(Reflect.compare);

		final cfiles = [
			for (f in allFiles)
				if (StringTools.endsWith(f, ".c")) {path: f}
		];

		final libraries = [
			for (l in config.libs)
				if (l != "std") {name: l}
		];

		function genRec(path:String) {
			final dir = srcDir + "/" + path;
			for (f in sys.FileSystem.readDirectory(dir)) {
				final parts = f.split(".");
				var isBin = parts.length >= 2 && parts[parts.length - 2] == "bin";
				var isOnce = parts.length >= 2 && parts[parts.length - 2] == "once";

				final srcPath = dir + "/" + f;
				final f = (isBin || isOnce) ? {parts.splice(parts.length - 2, 1); parts.join(".");} : f;
				final targetPath = targetDir + path + "/" + f.split("__file__").join(name);
				if (sys.FileSystem.isDirectory(srcPath)) {
					try sys.FileSystem.createDirectory(targetPath) catch (e:Dynamic) {};
					genRec(path + "/" + f);
					continue;
				}
				final bytes = sys.io.File.getBytes(srcPath);
				if (!isBin && isBinary(bytes))
					isBin = true;
				if (isOnce && sys.FileSystem.exists(targetPath))
					continue;
				if (isBin) {
					sys.io.File.copy(srcPath, targetPath);
					continue;
				}
				var content = bytes.toString();
				final tpl = new haxe.Template(content);

				final context = {
					name: this.name,

					libraries: libraries,
					relDir: relDir,
					cfiles: cfiles,

					jumboBuild: jumboBuild,
				};

				final macros = {
					makePath: (_, dir:String) -> return dir == "" ? "." : (StringTools.endsWith(dir, "/") || StringTools.endsWith(dir, "\\")) ? dir : dir
						+ "/",

				};
				content = tpl.execute(context, macros);
				final prevContent = try sys.io.File.getContent(targetPath) catch (e:Dynamic) null;
				if (prevContent != content)
					sys.io.File.saveContent(targetPath, content);
			}
		}
		genRec(".");
	}

	private static function normalizePath(path:String):String {
		var result = sys.FileSystem.absolutePath(path).split("\\").join("/");
		while (result.length > 1 && StringTools.endsWith(result, "/"))
			result = result.substr(0, result.length - 1);

		if (Sys.systemName() == "Windows")
			result = result.toLowerCase();
		return result;
	}

	private static function isPathInside(path:String, parent:String):Bool {
		final normalizedPath = normalizePath(path);
		final normalizedParent = normalizePath(parent);
		return normalizedPath == normalizedParent || StringTools.startsWith(normalizedPath, normalizedParent + "/");
	}
}

class Run {
	static function applyCliDefines(config:Config, args:Array<String>) {
		while (args.length > 0) {
			switch args.shift() {
				case '-D' | '--define':
					final pair = args.shift();
					final equalsPosition = pair.indexOf("=");
					if (equalsPosition == -1) {
						config.defines.set(pair, "1");
					} else {
						final name = pair.substr(0, equalsPosition);
						final value = pair.substr(equalsPosition + 1);
						config.defines.set(name, value);
					}
				case unknown:
					Sys.stderr().writeString('Warning: Unrecognised argument $unknown\n');
					Sys.stderr().flush();
			}
		}
	}

	static function main() {
		final args = Sys.args();
		final originalPath = args.pop();
		final haxelibPath = haxe.io.Path.addTrailingSlash(Sys.getCwd());
		Sys.setCwd(haxe.io.Path.normalize(originalPath));
		switch (args.shift()) {
			case "build":
				final output = args.shift();
				final path = new haxe.io.Path(output);
				path.file = "hlc";
				path.ext = "json";
				final config:Config = haxe.Json.parse(sys.io.File.getContent(path.toString()));
				applyCliDefines(config, args);
				final build = new Build(haxelibPath, output, config);
				build.generate();
				Sys.exit(build.compile());
			case "run":
				final output = args.shift();
				if (StringTools.endsWith(output, ".c"))
					return;
				Sys.exit(Sys.command("minta", [output]));
			case cmd:
				Sys.println("Unknown command " + cmd);
				Sys.exit(1);
		}
	}
}
