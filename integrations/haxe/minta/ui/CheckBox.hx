package minta.ui;

class CheckBox extends Widget {
	public var checked(get, set):Bool;

	function get_checked():Bool {
		return Native.getChecked(handle);
	}

	function set_checked(value:Bool):Bool {
		Native.setChecked(handle, value);
		return value;
	}
}
