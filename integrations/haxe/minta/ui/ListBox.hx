package minta.ui;

class ListBox extends Widget {
	public var selection(get, set):Int;

	public function setItems(items:Array<String>):Void {
		var labels = new hl.NativeArray<hl.Bytes>(items.length);
		for( i in 0...items.length ) labels[i] = @:privateAccess items[i].bytes;
		Native.setItems(handle, labels);
	}

	function get_selection():Int {
		return Native.selection(handle);
	}

	function set_selection(value:Int):Int {
		Native.select(handle, value);
		return value;
	}
}
