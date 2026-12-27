#include <wx/wx.h>
#include <wx/clipbrd.h>
#include <wx/dirdlg.h>
#include <wx/evtloop.h>
#include <wx/filedlg.h>
#include <deque>
#include <thread>
#include <unordered_map>
#define HL_NAME(n) ui_##n
#include <hl.h>
#include "error_dialog.h"
#include "ui_internal.h"

class UiApp : public wxApp {
public:
	bool OnInit() override {
#ifdef __WXMSW__
		SetAppearance(Appearance::System);
#endif
		SetExitOnFrameDelete(false);
		SetAppDisplayName("MintaVM");
		return true;
	}
};

struct WindowRef {
	uint64_t id;
	vclosure* callback;
};

struct Widget {
	WindowRef* ref;
	wxWindow* window;
	wxBoxSizer* layout = nullptr;
	wxBoxSizer* buttons = nullptr;
	wxTextCtrl* log = nullptr;
};

static std::thread::id ui_thread;
static std::atomic<bool> ui_thread_set{false};
static bool initialized = false;
static bool initialization_failed = false;
static bool stop_requested = false;
static uint64_t next_id = 1;
static std::unordered_map<uint64_t, Widget*> widgets;
static std::deque<uint64_t> callbacks;

struct Blocking {
	Blocking() { hl_blocking(true); }
	~Blocking() { hl_blocking(false); }
};

struct Modal {
	Modal() { ui_modal_depth.fetch_add(1); hl_blocking(true); }
	~Modal() { hl_blocking(false); ui_modal_depth.fetch_sub(1); }
};

static bool on_ui_thread() {
	return ui_thread_set.load() && ui_thread == std::this_thread::get_id();
}

static bool ensure_ui() {
	if (!ui_thread_set.load()) {
		// the first VM thread owns the toolkit, even if a worker imports ui first
		const auto* threads = hl_gc_threads_info();
		if (!hl_get_thread() || !threads || !threads->global_lock)
			return false;
		bool mainThread;
		{
			Blocking blocked;
			hl_mutex_acquire(threads->global_lock);
			mainThread = threads->count && threads->threads[0] == hl_get_thread();
			hl_mutex_release(threads->global_lock);
		}
		if (!mainThread)
			return false;
		ui_thread = std::this_thread::get_id();
		ui_thread_set.store(true);
	}
	if (!on_ui_thread() || initialization_failed)
		return false;
	if (initialized)
		return true;
#if defined(__WXGTK__)
	if (!getenv("DISPLAY") && !getenv("WAYLAND_DISPLAY"))
		return false;
#endif
	Blocking blocked;
	int argc = 1;
	char name[] = "minta";
	char* argv[] = {name, nullptr};
	wxApp::SetInstance(new UiApp());
	if (!wxEntryStart(argc, argv)) {
		initialization_failed = true;
		return false;
	}
	if (!wxTheApp->CallOnInit()) {
		wxEntryCleanup();
		initialization_failed = true;
		return false;
	}
	initialized = true;
	return true;
}

static wxString from_utf16(const uchar* text) {
	return text ? wxString::FromUTF8(hl_to_utf8(text)) : wxString();
}

static wxString from_utf8(const vbyte* text) {
	return text ? wxString::FromUTF8(reinterpret_cast<const char*>(text)) : wxString();
}

static vbyte* to_utf8(const wxString& text) {
	const auto bytes = text.utf8_str();
	return hl_copy_bytes(reinterpret_cast<const vbyte*>(bytes.data() ? bytes.data() : ""), static_cast<int>(bytes.length() + 1));
}

static Widget* get_widget(WindowRef* ref) {
	if (!ref || !on_ui_thread())
		return nullptr;
	auto it = widgets.find(ref->id);
	return it != widgets.end() && it->second->window ? it->second : nullptr;
}

// native parents own their children; roots survive until the native destroy event
// is processed on the VM thread, never from a GC finalizer or a GUI callback
static WindowRef* track(wxWindow* window, vclosure* callback = nullptr) {
	auto* ref = static_cast<WindowRef*>(hl_gc_alloc_raw(sizeof(WindowRef)));
	ref->id = next_id++;
	ref->callback = callback;
	auto* widget = new Widget{ref, window};
	hl_add_root(&widget->ref);
	widgets.emplace(ref->id, widget);
	window->Bind(wxEVT_DESTROY, [widget](wxWindowDestroyEvent& event) {
		if (event.GetEventObject() == widget->window)
			widget->window = nullptr;
		event.Skip();
	});
	return ref;
}

static void clean_destroyed() {
	for (auto it = widgets.begin(); it != widgets.end();) {
		auto* widget = it->second;
		if (widget->window) {
			++it;
			continue;
		}
		hl_remove_root(&widget->ref);
		delete widget;
		it = widgets.erase(it);
	}
}

static void queue_callback(uint64_t id) {
	callbacks.push_back(id);
}

static vclosure* next_callback() {
	while (!callbacks.empty()) {
		uint64_t id = callbacks.front();
		callbacks.pop_front();
		auto it = widgets.find(id);
		if (it != widgets.end() && it->second->window && it->second->ref->callback)
			return it->second->ref->callback;
	}
	return nullptr;
}

static bool pump(bool blocking) {
	Blocking blocked;
	wxGUIEventLoop loop;
	wxEventLoopActivator activate(&loop);
	wxTheApp->ProcessPendingEvents();
	// Dispatch() requires a running wx event loop on GTK; yield and timed dispatch
	// work for an externally driven VM loop without entering wxApp::MainLoop
	bool pending = loop.Pending();
	loop.YieldFor(wxEVT_CATEGORY_ALL);
	int result = pending ? 1 : -1;
	if (!pending && blocking && callbacks.empty())
		result = loop.DispatchTimeout(50);
	wxTheApp->ProcessPendingEvents();
	wxTheApp->ProcessIdle();
	return result > 0;
}

HL_PRIM void HL_NAME(ui_init)() {
	// never start the toolkit merely because a bytecode file imports hl.UI
}

HL_PRIM bool HL_NAME(ui_available)() {
	return ensure_ui();
}

HL_PRIM int HL_NAME(ui_dialog)(const uchar* title, const uchar* message, int flags) {
	if (!ensure_ui()) {
		uprintf(USTR("[DIALOG] [%s]"), title);
		uprintf(USTR(" %s\n"), message);
		return 0;
	}
	wxString caption = from_utf16(title);
	wxString body = from_utf16(message);
	Modal modal;
	return wxMessageBox(body, caption, (flags & 1 ? wxYES_NO : wxOK) | (flags & 2 ? wxICON_ERROR : wxICON_INFORMATION)) == wxYES;
}

HL_PRIM int HL_NAME(ui_error_report)(const vbyte* title, const vbyte* message, const vbyte* details) {
	if (!ensure_ui())
		return 0;
	wxString caption = from_utf8(title);
	wxString body = from_utf8(message);
	wxString trace = from_utf8(details);
	int result;
	{
		Modal modal;
		result = ui_show_report(nullptr, caption, body, trace, true);
	}
	clean_destroyed();
	return result;
}

HL_PRIM WindowRef* HL_NAME(ui_frame_new)(const uchar* title, int width, int height) {
	if (!ensure_ui() || width <= 0 || height <= 0)
		return nullptr;
	auto* frame = new wxFrame(nullptr, wxID_ANY, from_utf16(title));
	frame->SetClientSize(frame->FromDIP(wxSize(width, height)));
	auto* ref = track(frame);
	auto* widget = get_widget(ref);
	widget->layout = new wxBoxSizer(wxVERTICAL);
	frame->SetSizer(widget->layout);
	frame->Centre();
	stop_requested = false;
	return ref;
}

HL_PRIM WindowRef* HL_NAME(ui_winlog_new)(const uchar* title, int width, int height) {
	auto* ref = HL_NAME(ui_frame_new)(title, width, height);
	if (!ref)
		return nullptr;
	auto* widget = get_widget(ref);
	widget->log = new wxTextCtrl(widget->window, wxID_ANY, wxEmptyString, wxDefaultPosition, wxDefaultSize, wxTE_MULTILINE | wxTE_READONLY | wxTE_DONTWRAP);
	widget->layout->Add(widget->log, 1, wxALL | wxEXPAND, widget->window->FromDIP(6));
	widget->buttons = new wxBoxSizer(wxHORIZONTAL);
	widget->buttons->AddStretchSpacer();
	widget->layout->Add(widget->buttons, 0, wxALL | wxEXPAND, widget->window->FromDIP(6));
	widget->window->Show();
	return ref;
}

// kind: panel, label, button, text input, checkbox, list box, multiline text.
HL_PRIM WindowRef* HL_NAME(ui_widget_new)(WindowRef* parent, int kind, const uchar* label, bool expand, bool horizontal, vclosure* callback) {
	auto* p = get_widget(parent);
	if (!p || !p->layout)
		return nullptr;
	wxString text = from_utf16(label);
	wxWindow* child = nullptr;
	switch (kind) {
		case 0: child = new wxPanel(p->window); break;
		case 1: child = new wxStaticText(p->window, wxID_ANY, text); break;
		case 2: child = new wxButton(p->window, wxID_ANY, text); break;
		case 3: child = new wxTextCtrl(p->window, wxID_ANY, text); break;
		case 4: child = new wxCheckBox(p->window, wxID_ANY, text); break;
		case 5: child = new wxListBox(p->window, wxID_ANY); break;
		case 6: child = new wxTextCtrl(p->window, wxID_ANY, text, wxDefaultPosition, wxDefaultSize, wxTE_MULTILINE); break;
		default: return nullptr;
	}
	auto* ref = track(child, callback);
	if (kind == 0) {
		auto* widget = get_widget(ref);
		widget->layout = new wxBoxSizer(horizontal ? wxHORIZONTAL : wxVERTICAL);
		child->SetSizer(widget->layout);
	}
	if (callback) {
		uint64_t id = ref->id;
		auto invoke = [id](wxCommandEvent&) { queue_callback(id); };
		switch (kind) {
			case 2: child->Bind(wxEVT_BUTTON, invoke); break;
			case 3:
			case 6: child->Bind(wxEVT_TEXT, invoke); break;
			case 4: child->Bind(wxEVT_CHECKBOX, invoke); break;
			case 5: child->Bind(wxEVT_LISTBOX, invoke); break;
		}
	}
	wxBoxSizer* layout = kind == 2 && p->buttons ? p->buttons : p->layout;
	layout->Add(child, expand ? 1 : 0, wxEXPAND | wxALL, child->FromDIP(4));
	p->window->Layout();
	return ref;
}

HL_PRIM WindowRef* HL_NAME(ui_button_new)(WindowRef* parent, const uchar* label, vclosure* callback) {
	return HL_NAME(ui_widget_new)(parent, 2, label, false, false, callback);
}

HL_PRIM void HL_NAME(ui_winlog_set_text)(WindowRef* ref, const uchar* text, bool autoScroll) {
	auto* widget = get_widget(ref);
	if (!widget || !widget->log)
		return;
	widget->log->ChangeValue(from_utf16(text));
	if (autoScroll)
		widget->log->ShowPosition(widget->log->GetLastPosition());
}

HL_PRIM void HL_NAME(ui_win_set_text)(WindowRef* ref, const uchar* text) {
	auto* widget = get_widget(ref);
	if (!widget)
		return;
	wxString value = from_utf16(text);
	if (auto* field = dynamic_cast<wxTextCtrl*>(widget->window))
		field->ChangeValue(value);
	else if (auto* frame = dynamic_cast<wxFrame*>(widget->window))
		frame->SetTitle(value);
	else
		widget->window->SetLabel(value);
}

HL_PRIM vbyte* HL_NAME(ui_win_get_text)(WindowRef* ref) {
	auto* widget = get_widget(ref);
	if (!widget)
		return nullptr;
	if (auto* field = dynamic_cast<wxTextCtrl*>(widget->window))
		return to_utf8(field->GetValue());
	if (auto* frame = dynamic_cast<wxFrame*>(widget->window))
		return to_utf8(frame->GetTitle());
	return to_utf8(widget->window->GetLabel());
}

HL_PRIM void HL_NAME(ui_win_set_enable)(WindowRef* ref, bool enable) {
	if (auto* widget = get_widget(ref))
		widget->window->Enable(enable);
}

HL_PRIM void HL_NAME(ui_win_show)(WindowRef* ref, bool show) {
	if (auto* widget = get_widget(ref))
		widget->window->Show(show);
}

HL_PRIM bool HL_NAME(ui_win_alive)(WindowRef* ref) {
	return get_widget(ref) != nullptr;
}

HL_PRIM void HL_NAME(ui_win_destroy)(WindowRef* ref) {
	if (auto* widget = get_widget(ref)) {
		widget->window->Destroy();
		// top-level destruction is deferred by wxWidgets until idle processing
		pump(false);
		clean_destroyed();
	}
}

HL_PRIM bool HL_NAME(ui_checkbox_get)(WindowRef* ref) {
	if (auto* widget = get_widget(ref))
		if (auto* check = dynamic_cast<wxCheckBox*>(widget->window))
			return check->GetValue();
	return false;
}

HL_PRIM void HL_NAME(ui_checkbox_set)(WindowRef* ref, bool value) {
	if (auto* widget = get_widget(ref))
		if (auto* check = dynamic_cast<wxCheckBox*>(widget->window))
			check->SetValue(value);
}

HL_PRIM void HL_NAME(ui_list_set_items)(WindowRef* ref, varray* labels) {
	if (auto* widget = get_widget(ref))
		if (auto* list = dynamic_cast<wxListBox*>(widget->window)) {
			wxArrayString items;
			if (labels)
				for (int i = 0; i < labels->size; ++i)
					items.Add(from_utf16(hl_aptr(labels, const uchar*)[i]));
			list->Set(items);
		}
}

HL_PRIM int HL_NAME(ui_list_selection)(WindowRef* ref) {
	if (auto* widget = get_widget(ref))
		if (auto* list = dynamic_cast<wxListBox*>(widget->window))
			return list->GetSelection();
	return -1;
}

HL_PRIM void HL_NAME(ui_list_select)(WindowRef* ref, int value) {
	if (auto* widget = get_widget(ref))
		if (auto* list = dynamic_cast<wxListBox*>(widget->window)) {
			if (value >= -1 && value < static_cast<int>(list->GetCount()))
				list->SetSelection(value);
		}
}

HL_PRIM int HL_NAME(ui_loop)(bool blocking) {
	if (!ensure_ui())
		return 2;
	if (stop_requested || wxTopLevelWindows.empty()) {
		stop_requested = false;
		clean_destroyed();
		return 2;
	}
	bool handled = pump(blocking);
	clean_destroyed();
	// invoke Haxe outside the native toolkit stack and outside hl_blocking
	vclosure* callback = next_callback();
	if (callback)
		hl_dyn_call(callback, nullptr, 0);
	if (stop_requested || wxTopLevelWindows.empty()) {
		stop_requested = false;
		return 2;
	}
	return callback || handled ? 1 : 0;
}

HL_PRIM void HL_NAME(ui_stop_loop)() {
	if (on_ui_thread())
		stop_requested = true;
}

HL_PRIM vbyte* HL_NAME(ui_choose_file)(bool save, vdynamic* options) {
	if (!ensure_ui() || !options)
		return nullptr;
	auto* ref = static_cast<WindowRef*>(hl_dyn_getp(options, hl_hash_utf8("window"), &hlt_abstract));
	auto* widget = get_widget(ref);
	wxWindow* parent = widget ? widget->window : nullptr;
	wxString title = from_utf16(static_cast<const uchar*>(hl_dyn_getp(options, hl_hash_utf8("title"), &hlt_bytes)));
	wxString directory = from_utf16(static_cast<const uchar*>(hl_dyn_getp(options, hl_hash_utf8("directory"), &hlt_bytes)));
	wxString filename = from_utf16(static_cast<const uchar*>(hl_dyn_getp(options, hl_hash_utf8("fileName"), &hlt_bytes)));
	auto* filters = static_cast<varray*>(hl_dyn_getp(options, hl_hash_utf8("filters"), &hlt_array));
	wxString wildcard;
	if (filters) {
		for (int i = 0; i + 1 < filters->size; i += 2) {
			wxString name = from_utf16(hl_aptr(filters, const uchar*)[i]);
			wxString pattern = from_utf16(hl_aptr(filters, const uchar*)[i + 1]);
			name.Replace("|", " ");
			pattern.Replace("|", ";");
			if (!wildcard.empty())
				wildcard += "|";
			wildcard += name + "|" + pattern;
		}
	}
	if (wildcard.empty())
		wildcard = "All files (*.*)|*";
	int index = hl_dyn_geti(options, hl_hash_utf8("filterIndex"), &hlt_i32);
	bool folder = hl_dyn_geti(options, hl_hash_utf8("isFolder"), &hlt_bool) != 0;
	wxString path;
	{
		Modal modal;
		if (folder && !save) {
			if (title.empty())
				title = "Choose a folder";

			wxDirDialog dialog(parent, title, directory, wxDD_DEFAULT_STYLE | wxDD_DIR_MUST_EXIST);
			if (dialog.ShowModal() == wxID_OK)
				path = dialog.GetPath();
		} else {
			if (title.empty())
				title = save ? "Save file" : "Open file";

			wxFileDialog dialog(parent, title, directory, filename, wildcard,
				save ? (wxFD_SAVE | wxFD_OVERWRITE_PROMPT) : (wxFD_OPEN | wxFD_FILE_MUST_EXIST));
			if (index >= 0 && filters && index < filters->size / 2)
				dialog.SetFilterIndex(index);
			if (dialog.ShowModal() == wxID_OK)
				path = dialog.GetPath();
		}
	}
	clean_destroyed();
	if (path.empty())
		return nullptr;
	const auto bytes = path.utf8_str();
	return reinterpret_cast<vbyte*>(hl_to_utf16(bytes.data()));
}

HL_PRIM bool HL_NAME(ui_set_clipboard_text)(const vbyte* text) {
	if (!text || !ensure_ui() || !wxTheClipboard->Open())
		return false;
	bool ok = wxTheClipboard->SetData(new wxTextDataObject(from_utf8(text)));
	wxTheClipboard->Close();
	return ok;
}

HL_PRIM vbyte* HL_NAME(ui_get_clipboard_text)() {
	if (!ensure_ui() || !wxTheClipboard->Open())
		return nullptr;
	wxTextDataObject text;
	bool ok = wxTheClipboard->GetData(text);
	wxTheClipboard->Close();
	return ok ? to_utf8(text.GetText()) : nullptr;
}

#define _WIN _ABSTRACT(ui_window)
DEFINE_PRIM(_VOID, ui_init, _NO_ARG);
DEFINE_PRIM(_BOOL, ui_available, _NO_ARG);
DEFINE_PRIM(_I32, ui_dialog, _BYTES _BYTES _I32);
DEFINE_PRIM(_I32, ui_error_report, _BYTES _BYTES _BYTES);
DEFINE_PRIM(_WIN, ui_frame_new, _BYTES _I32 _I32);
DEFINE_PRIM(_WIN, ui_winlog_new, _BYTES _I32 _I32);
DEFINE_PRIM(_WIN, ui_widget_new, _WIN _I32 _BYTES _BOOL _BOOL _FUN(_VOID,_NO_ARG));
DEFINE_PRIM(_WIN, ui_button_new, _WIN _BYTES _FUN(_VOID,_NO_ARG));
DEFINE_PRIM(_VOID, ui_winlog_set_text, _WIN _BYTES _BOOL);
DEFINE_PRIM(_VOID, ui_win_set_text, _WIN _BYTES);
DEFINE_PRIM(_BYTES, ui_win_get_text, _WIN);
DEFINE_PRIM(_VOID, ui_win_set_enable, _WIN _BOOL);
DEFINE_PRIM(_VOID, ui_win_show, _WIN _BOOL);
DEFINE_PRIM(_BOOL, ui_win_alive, _WIN);
DEFINE_PRIM(_VOID, ui_win_destroy, _WIN);
DEFINE_PRIM(_BOOL, ui_checkbox_get, _WIN);
DEFINE_PRIM(_VOID, ui_checkbox_set, _WIN _BOOL);
DEFINE_PRIM(_VOID, ui_list_set_items, _WIN _ARR);
DEFINE_PRIM(_I32, ui_list_selection, _WIN);
DEFINE_PRIM(_VOID, ui_list_select, _WIN _I32);
DEFINE_PRIM(_I32 HL_CALLB, ui_loop, _BOOL);
DEFINE_PRIM(_VOID, ui_stop_loop, _NO_ARG);
DEFINE_PRIM(_BYTES, ui_choose_file, _BOOL _DYN);
DEFINE_PRIM(_BOOL, ui_set_clipboard_text, _BYTES);
DEFINE_PRIM(_BYTES, ui_get_clipboard_text, _NO_ARG);
