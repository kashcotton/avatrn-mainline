// SPDX-License-Identifier: GPL-2.0-or-later

import QtQuick
import org.kde.plasma.private.mobileshell.quicksettingsplugin as QS
import org.kde.plasma.workspace.dbus as DBus

QS.QuickSetting {
    readonly property string mode: ambient.properties.Mode ?? "peek"

    text: "Ambient Display"
    icon: "clock"
    status: mode === "always" ? "Always on" : mode === "peek" ? "When picked up" : "Off"
    enabled: mode !== "off"

    property var ambient: DBus.Properties {
        busType: DBus.BusType.Session
        service: "org.avatrn.Ambient"
        path: "/org/avatrn/Ambient"
        iface: "org.avatrn.Ambient"
    }

    function toggle() {
        DBus.SessionBus.asyncCall({
            service: "org.avatrn.Ambient",
            path: "/org/avatrn/Ambient",
            iface: "org.avatrn.Ambient",
            member: "NextMode",
        });
    }
}
