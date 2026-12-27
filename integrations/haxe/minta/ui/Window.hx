package minta.ui;

class Window extends Container {
	public function new(title:String, width:Int = 640, height:Int = 480) {
		super(@:privateAccess Native.frame(title.bytes, width, height));
	}
}
