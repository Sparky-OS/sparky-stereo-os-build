sparky-stereo-cooling
The Cooling page of System Settings, over CoolerControl's service (coolercontrold).

Copyright (C) 2026 Daniel Ramos (Capitain Jack), see copyright file.

This program is free software: you can redistribute it and/or modify it
under the GNU General Public License, version 3 or any later version.

What it does:
-------------
- A Cooling page in System Settings, under Connected Devices beside Graphics (the edition's other page for the computer's own components).
- What the computer has: every device, temperature and fan the service reports, under the names the service gives them, live (a reading a second): temperatures in °C, a fan's speed in RPM and its duty in percent.
- Each fan the service can drive: how it is driven, one of: as the board drives it (the service's default, its profile 0), at a fixed speed (the service's manual duty), or following a temperature the person picks, on a curve edited on a graph (a Graph profile of the service, one per fan, named after the fan). A change goes to the service at once and is the service's own: it is kept in /etc/coolercontrol as the service keeps everything, survives a restart of the session and of the computer, and the page keeps nothing of its own. The service's own limits for each fan (its least and greatest duty) hold the slider and the curve's points. A fan that follows a profile made in CoolerControl's own window is said, with the profile's name, and keeps it until the person picks another way here.
- Modes (the service's saved sets): listed with the one in use, applied, saved from the current settings under a name, removed.
- The states, each a sentence with its action: the service not running (Start the Service: systemd's StartUnit with interactive authorization, so polkit asks the administrator through the session's agent, action org.freedesktop.systemd1.manage-units); a session that is not the active local one (said, with no password form); no fan or sensor found (Check Again); a fan the board reports but does not let anyone drive; a device OpenLinkHub or LACT drives (shown, with the tool's name, no control: the hardware layer's one-owner rule); a change the service refused (its reason); the service's helper missing, busy or answering in an unknown form (Try Again).
- The keyboard alone does all of it: Tab reaches every control; a fan's way is chosen in its list (Space opens it, the arrows choose, Enter takes it); the fixed speed moves with the arrows and goes to the service once they rest for half a second; on the curve's graph Left and Right choose a point, Up and Down change its speed (Page Up and Page Down by ten) and Shift with Left and Right moves it along the temperatures, and the curve goes to the service once the keys rest. Every control has a name a screen reader says (the fan and its device for a fan's choice, speed and curve; the mode for its Apply and Remove).
- Ten languages (de, en, es, fr, ja, ko, pl, pt_BR, zh_CN, zh_TW); po/tools/translations.py is the table, po/tools/make-po.py writes the catalogues and, with --check, fails the build when a sentence of the sources is missing or a placeholder differs.

How it reaches the service:
---------------------------
The page asks the bus helper of coolercontrold (org.sparkylinux.sparkystereo.CoolerControl, method Connect, on the system bus) for a connection. The helper checks the caller with polkit (org.sparkylinux.sparkystereo.coolercontrol.sign-in: yes for the active local session), opens the service's root-only socket, writes the request that binds that connection to the caller's cooling grant, and hands the connection itself to the page as a file descriptor. The page speaks the service's own API on it (HTTP/1.1, one request at a time, src/coolingservice.cpp, src/httpresponse.cpp). The grant lasts 15 minutes; when it ends the service closes the connection (coolercontrold 5.2.0-5 and later), or answers 401 with x-cc-challenge: session, and the page asks for a new connection and repeats the request, once; an idle connection that closes is replaced at the next reading, and when no new one can be had the page says why (the service stopped, this session is not the active one). Nothing a person sees names an address, a port, a certificate or a password, and the page works with the service's HTTPS off. No call waits in the interface's thread: the bus calls and the socket are asynchronous.

The page reaches the cooling routes only (the service's list for a local grant); what administers the service (its password, tokens, plugins, overdrive, stress tests, detection) is not on the page.

Tests:
------
- tests/httpresponsetest.cpp and tests/ownerstest.cpp (ctest, at package build): the response reader (sized, chunked, empty, fed a byte at a time, two answers in one read, malformed heads) and the one-owner rule.
- The rows on a recorded machine are in the lane's rig (the page opened from System Settings in a Plasma session; a fixed speed read back from the fan's file; a curve the duty follows; a mode; each state).

Credits: CoolerControl, by Guy Boldon, Eren Simsek and the contributors (gitlab.com/coolercontrol/coolercontrol, GPL-3.0), whose service and programming interface the page speaks. Read for which routes a native client uses, no code copied: CCQt Upon, Findowry (github.com/Findowry/CCQtUpon, MIT). KDE's own pages were read for the patterns of a page over a system service.
