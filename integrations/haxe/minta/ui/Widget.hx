package minta.ui;

import minta.ui.Native.WindowHandle;

@:allow(minta.ui)
class Widget {
	var handle:WindowHandle;
	public var alive(get, never):Bool;
	public var text(get, set):String;

	function new(handle:WindowHandle) {
		if( handle == null ) throw "Native UI is unavailable or the parent widget has been destroyed";
		this.handle = handle;
	}

	function get_alive():Bool {
		return handle != null && Native.alive(handle);
	}

	function get_text():String {
		var value = Native.getText(handle);
		return value == null ? null : @:privateAccess String.fromUTF8(value);
	}

	function set_text(value:String):String {
		@:privateAccess Native.setText(handle, value.bytes);
		return value;
	}

	public function show(visible:Bool = true):Void {
		Native.show(handle, visible);
	}

	public function setEnabled(enabled:Bool):Void {
		Native.enable(handle, enabled);
	}

	public function destroy():Void {
		if( handle != null ) Native.destroy(handle);
		handle = null;
	}
}
