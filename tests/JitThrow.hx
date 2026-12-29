class JitThrow {
	static function throwOnly(error:haxe.Exception):Void {
		throw error;
	}

	static function rethrow(error:haxe.Exception):Void {
		try {
			throwOnly(error);
		} catch (caught:haxe.Exception) {
			if (caught != error)
				throw new haxe.Exception("Changed exception");
			throw caught;
		}
	}

	@:noInline static function catchWithFloat(error:haxe.Exception, value:Float):Float {
		final result = value * 2;
		try {
			throwOnly(error);
		} catch (caught:haxe.Exception) {
			if (caught != error)
				throw caught;

			return result;
		}

		throw new haxe.Exception("Exception was swallowed");
	}

	@:noInline static function checkFloat(error:haxe.Exception, value:Float):Void {
		// keep the caller's xmm save area live during the unwind
		final scaled = value * 2;
		final caught = catchWithFloat(error, value);

		if (caught != scaled)
			throw new haxe.Exception("Changed float after catch");
	}

	static function main():Void {
		final error = new haxe.Exception("expected");
		try {
			rethrow(error);
			throw new haxe.Exception("Exception was swallowed");
		} catch (caught:haxe.Exception) {
			if (caught != error)
				throw caught;
		}

		checkFloat(error, 1.25);
	}
}
