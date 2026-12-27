#include "error_dialog.h"
#include <wx/wx.h>

class WatchdogApp : public wxApp {
	long pid = 0;
	wxString timeout;
public:
	bool OnInit() override {
		if (argc != 3 || !wxString(argv[1]).ToLong(&pid) || pid <= 0)
			return false;
		timeout = argv[2];

#ifdef __WXMSW__
		SetAppearance(Appearance::System);
#endif
		SetAppDisplayName("MintaVM Diagnostics");
		return true;
	}

	int OnRun() override {
		// the monitored process may have recovered while the reporter starts
		wxString message = wxString::Format("Application process %ld stopped responding for ", pid) + timeout + " seconds.";
		ui_show_report(nullptr, "Application not responding", message,
			"The watchdog detected a missing heartbeat. The application may have recovered since this report was generated. No thread was interrupted and no process was terminated.", false, pid);
		return 0;
	}
};

wxIMPLEMENT_APP(WatchdogApp);
