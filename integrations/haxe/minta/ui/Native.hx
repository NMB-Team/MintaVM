package minta.ui;

#if !hl
#error "minta.ui requires the native Haxe target"
#end

typedef WindowHandle = hl.Abstract<"ui_window">;

@:noCompletion
class Native {
	@:hlNative("?ui", "ui_available") public static function available():Bool return false;
	@:hlNative("?ui", "ui_loop") public static function loop(blocking:Bool):Int return 2;
	@:hlNative("?ui", "ui_stop_loop") public static function stopLoop():Void {}
	@:hlNative("?ui", "ui_frame_new") public static function frame(title:hl.Bytes, width:Int, height:Int):WindowHandle return null;
	@:hlNative("?ui", "ui_widget_new") public static function widget(parent:WindowHandle, kind:Int, text:hl.Bytes, expand:Bool, horizontal:Bool, callback:Void->Void):WindowHandle return null;
	@:hlNative("?ui", "ui_win_alive") public static function alive(handle:WindowHandle):Bool return false;
	@:hlNative("?ui", "ui_win_show") public static function show(handle:WindowHandle, show:Bool):Void {}
	@:hlNative("?ui", "ui_win_destroy") public static function destroy(handle:WindowHandle):Void {}
	@:hlNative("?ui", "ui_win_set_text") public static function setText(handle:WindowHandle, text:hl.Bytes):Void {}
	@:hlNative("?ui", "ui_win_get_text") public static function getText(handle:WindowHandle):hl.Bytes return null;
	@:hlNative("?ui", "ui_win_set_enable") public static function enable(handle:WindowHandle, enabled:Bool):Void {}
	@:hlNative("?ui", "ui_checkbox_get") public static function getChecked(handle:WindowHandle):Bool return false;
	@:hlNative("?ui", "ui_checkbox_set") public static function setChecked(handle:WindowHandle, checked:Bool):Void {}
	@:hlNative("?ui", "ui_list_set_items") public static function setItems(handle:WindowHandle, labels:hl.NativeArray<hl.Bytes>):Void {}
	@:hlNative("?ui", "ui_list_selection") public static function selection(handle:WindowHandle):Int return -1;
	@:hlNative("?ui", "ui_list_select") public static function select(handle:WindowHandle, index:Int):Void {}
	@:hlNative("?ui", "ui_error_report") public static function report(title:hl.Bytes, message:hl.Bytes, details:hl.Bytes):Int return 0;
	@:hlNative("?ui", "ui_watchdog_start") public static function startWatchdog(timeout:Float):hl.UI.SentinelHandle return null;
	@:hlNative("?ui", "ui_watchdog_stop") public static function stopWatchdog(handle:hl.UI.SentinelHandle):Void {}
	@:hlNative("?ui", "ui_sentinel_tick") public static function tick(handle:hl.UI.SentinelHandle):Void {}
	@:hlNative("?ui", "ui_sentinel_pause") public static function pause(handle:hl.UI.SentinelHandle, value:Bool):Void {}
	@:hlNative("?ui", "ui_sentinel_is_paused") public static function paused(handle:hl.UI.SentinelHandle):Bool return true;
}
