package minta.ui;

enum abstract ErrorAction(Int) from Int {
	var Unavailable = 0;
	var Continue = 1;
	var IgnoreAll = 2;
	var Exit = 3;
}

class App {
	public static function isAvailable():Bool {
		return try Native.available() catch( _ : Dynamic ) false;
	}

	public static function run():Void {
		if( !isAvailable() ) return;
		while( Native.loop(true) != 2 ) {}
	}

	public static function poll():Bool {
		return isAvailable() && Native.loop(false) != 2;
	}

	public static function stop():Void {
		if( isAvailable() ) Native.stopLoop();
	}

	public static function reportError(title:String, message:String, details:String = ""):ErrorAction {
		return try @:privateAccess Native.report(title.toUtf8(), message.toUtf8(), details.toUtf8()) catch( _ : Dynamic ) Unavailable;
	}
}
