#pragma once

#include <wx/string.h>
class wxWindow;

// 0 unavailable, 1 continue/dismiss, 2 ignore further errors, 3 exit
int ui_show_report(wxWindow* parent, const wxString& title, const wxString& message, const wxString& details, bool recoverable, long monitoredPid = 0);
