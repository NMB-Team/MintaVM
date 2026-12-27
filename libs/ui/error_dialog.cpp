#include "error_dialog.h"
#include <wx/wx.h>
#include <wx/clipbrd.h>
#include <wx/file.h>
#include <wx/filedlg.h>
#include <wx/collpane.h>
#include <wx/process.h>

int ui_show_report(wxWindow* parent, const wxString& title, const wxString& message, const wxString& details, bool recoverable, long monitoredPid) {
	wxDialog dialog(parent, wxID_ANY, title, wxDefaultPosition, wxDefaultSize, wxDEFAULT_DIALOG_STYLE | wxRESIZE_BORDER | wxSTAY_ON_TOP);
#ifdef __WXMSW__
	if (wxSystemSettings::GetAppearance().IsDark())
		dialog.SetBackgroundColour(wxSystemSettings::GetColour(wxSYS_COLOUR_WINDOW).ChangeLightness(107));
#endif

	auto* layout = new wxBoxSizer(wxVERTICAL);
	auto* heading = new wxStaticText(&dialog, wxID_ANY, title);
	wxFont font = heading->GetFont();
	font.SetWeight(wxFONTWEIGHT_BOLD);
	font.SetPointSize(font.GetPointSize() + 2);
	heading->SetFont(font);
	layout->Add(heading, 0, wxEXPAND | wxALL, dialog.FromDIP(12));
	auto* summary = new wxTextCtrl(&dialog, wxID_ANY, message, wxDefaultPosition, dialog.FromDIP(wxSize(560, 82)), wxTE_READONLY | wxTE_MULTILINE | wxBORDER_NONE);
	layout->Add(summary, 0, wxEXPAND | wxLEFT | wxRIGHT | wxBOTTOM, dialog.FromDIP(12));
	if (!details.empty()) {
		auto* trace = new wxCollapsiblePane(&dialog, wxID_ANY, "Details");
		auto* pane = trace->GetPane();
		auto* paneLayout = new wxBoxSizer(wxVERTICAL);
		auto* text = new wxTextCtrl(pane, wxID_ANY, details, wxDefaultPosition, dialog.FromDIP(wxSize(560, 210)), wxTE_MULTILINE | wxTE_READONLY | wxTE_DONTWRAP);
		text->SetFont(wxFontInfo(text->GetFont().GetPointSize()).Family(wxFONTFAMILY_TELETYPE));
		paneLayout->Add(text, 1, wxEXPAND);
		pane->SetSizer(paneLayout);
		layout->Add(trace, 1, wxEXPAND | wxLEFT | wxRIGHT | wxBOTTOM, dialog.FromDIP(12));
		trace->Bind(wxEVT_COLLAPSIBLEPANE_CHANGED, [&](wxCollapsiblePaneEvent&) {
			dialog.Layout();
			dialog.Fit();
		});
	}
	auto* actions = new wxBoxSizer(wxHORIZONTAL);
	auto* copy = new wxButton(&dialog, wxID_COPY, "Copy report");
	auto* save = new wxButton(&dialog, wxID_SAVE, "Save report...");
	actions->Add(copy, 0, wxRIGHT, dialog.FromDIP(6));
	actions->Add(save, 0, wxRIGHT, dialog.FromDIP(6));
	layout->Add(actions, 0, wxEXPAND | wxLEFT | wxRIGHT | wxBOTTOM, dialog.FromDIP(12));
	const wxString report = title + "\n\n" + message + "\n\n" + details + "\n";
	copy->Bind(wxEVT_BUTTON, [&](wxCommandEvent&) {
		if (wxTheClipboard->Open()) {
			wxTheClipboard->SetData(new wxTextDataObject(report));
			wxTheClipboard->Close();
		}
	});
	save->Bind(wxEVT_BUTTON, [&](wxCommandEvent&) {
		wxFileDialog file(&dialog, "Save diagnostic report", wxEmptyString, "minta-report.txt", "Text files (*.txt)|*.txt", wxFD_SAVE | wxFD_OVERWRITE_PROMPT);
		if (file.ShowModal() == wxID_OK) {
			wxFile output(file.GetPath(), wxFile::write);
			if (!output.IsOpened() || !output.Write(report, wxConvUTF8))
				wxMessageBox("Could not save the report.", title, wxOK | wxICON_ERROR, &dialog);
		}
	});
	auto* choices = new wxBoxSizer(wxHORIZONTAL);
	choices->AddStretchSpacer();
	if (recoverable) {
		auto* ignore = new wxButton(&dialog, wxID_ANY, "Ignore all");
		auto* exit = new wxButton(&dialog, wxID_EXIT, "Exit");
		ignore->Bind(wxEVT_BUTTON, [&](wxCommandEvent&) { dialog.EndModal(2); });
		exit->Bind(wxEVT_BUTTON, [&](wxCommandEvent&) { dialog.EndModal(3); });
		choices->Add(ignore, 0, wxRIGHT, dialog.FromDIP(6));
		choices->Add(exit, 0, wxRIGHT, dialog.FromDIP(6));
	}
	auto* close = new wxButton(&dialog, wxID_OK, recoverable ? "Continue" : "Dismiss");
	close->SetDefault();
	close->Bind(wxEVT_BUTTON, [&](wxCommandEvent&) { dialog.EndModal(1); });
	choices->Add(close, 0);
	layout->Add(choices, 0, wxEXPAND | wxALL, dialog.FromDIP(12));
	dialog.SetSizerAndFit(layout);
	dialog.SetMinSize(dialog.GetSize());
	dialog.CentreOnParent();
	wxTimer monitor(&dialog);
	if (monitoredPid > 0) {
		dialog.Bind(wxEVT_TIMER, [&](wxTimerEvent&) {
			if (!wxProcess::Exists(monitoredPid)) dialog.EndModal(1);
		}, monitor.GetId());
		monitor.Start(1000);
	}
	int result = dialog.ShowModal();
	monitor.Stop();
	return result >= 1 && result <= 3 ? result : 1;
}
