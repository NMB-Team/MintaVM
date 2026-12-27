package minta.ui;

class Watchdog {
	var handle:hl.UI.SentinelHandle;
	public var paused(get, set):Bool;

	public function new(timeout:Float = 30) {
		handle = try Native.startWatchdog(timeout) catch( _ : Dynamic ) null;
		if( handle == null ) throw "Watchdog is unavailable or timeout is invalid";
	}

	public function tick():Void {
		if( handle != null ) Native.tick(handle);
	}

	function get_paused():Bool {
		return handle == null || Native.paused(handle);
	}

	function set_paused(value:Bool):Bool {
		if( handle != null ) Native.pause(handle, value);
		return value;
	}

	public function stop():Void {
		if( handle != null ) Native.stopWatchdog(handle);
		handle = null;
	}
}
