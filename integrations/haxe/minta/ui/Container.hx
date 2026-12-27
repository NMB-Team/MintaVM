package minta.ui;

import minta.ui.Native.WindowHandle;

class Container extends Widget {
	function new(handle:WindowHandle) {
		super(handle);
	}

	public function panel(horizontal:Bool = false, expand:Bool = true):Container {
		return new Container(@:privateAccess Native.widget(handle, 0, "".bytes, expand, horizontal, null));
	}

	public function label(text:String):Widget {
		return new Widget(@:privateAccess Native.widget(handle, 1, text.bytes, false, false, null));
	}

	public function button(text:String, onClick:Void->Void):Widget {
		return new Widget(@:privateAccess Native.widget(handle, 2, text.bytes, false, false, onClick));
	}

	public function textInput(text:String = "", ?onChange:Void->Void, multiline:Bool = false):Widget {
		return new Widget(@:privateAccess Native.widget(handle, multiline ? 6 : 3, text.bytes, multiline, false, onChange));
	}

	public function checkBox(text:String, ?onChange:Void->Void):CheckBox {
		return new CheckBox(@:privateAccess Native.widget(handle, 4, text.bytes, false, false, onChange));
	}

	public function listBox(items:Array<String>, ?onSelection:Void->Void):ListBox {
		var list = new ListBox(@:privateAccess Native.widget(handle, 5, "".bytes, true, false, onSelection));
		list.setItems(items);
		return list;
	}
}
