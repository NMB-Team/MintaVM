class FloatNegation {
	@:noInline static function neg64(value:Float):Float {
		return -value;
	}

	@:noInline static function neg32(value:hl.F32):hl.F32 {
		return -value;
	}

	static function main() {
		var bytes = new hl.Bytes(8);
		for (high in [0, 0x80000000, 0x3ff00000, 0xbff00000, 0x7ff00000, 0xfff00000, 0x7ff81234, 0xfff81234]) {
			var low = (high & 0x00080000) != 0 ? 0x55667788 : 0;
			bytes.setI32(0, low);
			bytes.setI32(4, high);
			bytes.setF64(0, neg64(bytes.getF64(0)));
			if (bytes.getI32(0) != low || bytes.getI32(4) != (high ^ 0x80000000))
				throw 'f64 sign mismatch for ${StringTools.hex(high, 8)}';
		}
		for (bits in [0, 0x80000000, 0x3f800000, 0xbf800000, 0x7f800000, 0xff800000, 0x7fc01234, 0xffc01234]) {
			bytes.setI32(0, bits);
			bytes.setF32(0, neg32(bytes.getF32(0)));
			if (bytes.getI32(0) != (bits ^ 0x80000000))
				throw 'f32 sign mismatch for ${StringTools.hex(bits, 8)}';
		}
		Sys.println("Float negation preserves all bits except sign (f32/f64)");
	}
}
