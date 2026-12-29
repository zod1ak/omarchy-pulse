import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

ApplicationWindow {
    id: win
    title: "Pulse"
    width: 940; height: 660
    minimumWidth: 620; minimumHeight: 480
    visible: true
    property bool desktop: false
    property bool paused: false
    readonly property color ink: desktop ? theme.background : "#090b09"
    readonly property color paper: desktop ? theme.foreground : "#f1f3eb"
    readonly property color acid: desktop ? theme.accent : "#c0ff00"
    readonly property color ice: desktop ? theme.accent : "#54eeff"
    readonly property color hot: desktop ? theme.accent : "#ff7152"
    readonly property color accentInk: desktop ? theme.accentForeground : ink
    readonly property color dim: Qt.tint(ink,Qt.alpha(paper,0.68))
    readonly property color track: Qt.tint(ink,Qt.alpha(paper,0.15))
    readonly property var d: backend.data
    readonly property var tasks: backend.processes
    readonly property var rows: tasks.rows
    readonly property var detail: tasks.detail
    readonly property bool rtl: Qt.application.layoutDirection === Qt.RightToLeft
    readonly property bool narrow: width<780
    readonly property bool keys: !search.activeFocus && !help.visible && !info.visible
    readonly property int pad: narrow ? 9 : 15
    color: ink
    Material.theme: desktop && theme.light ? Material.Light : Material.Dark
    Material.accent: acid
    Material.background: ink
    Material.foreground: paper
    function num(n: real): string {
        return n.toLocaleString(Qt.locale(translator.language),"f",1)
    }
    function inspect(index: int) {
        if (!rows[index]) return
        tasks.select(rows[index].id)
        info.open()
    }
    function move(step: int) {
        list.currentIndex = Math.max(0,Math.min(list.count-1,list.currentIndex+step))
        list.positionViewAtIndex(list.currentIndex,ListView.Contain)
    }
    Timer {
        running: win.visible && !win.paused && win.visibility !== Window.Minimized
        interval: 1000; repeat: true
        onTriggered: backend.sample()
        onRunningChanged: {
            if (!running) backend.reset()
            else backend.sample()
        }
    }
    Shortcut { sequence: "Space"; enabled: win.keys; onActivated: win.paused = !win.paused }
    Shortcut { sequence: "T"; enabled: win.keys; onActivated: win.desktop = !win.desktop }
    Shortcut { sequence: "Q"; enabled: win.keys; onActivated: Qt.quit() }
    Shortcut { sequence: "?"; enabled: !search.activeFocus && !info.visible; onActivated: help.visible ? help.close() : help.open() }
    Shortcut { sequence: "/"; enabled: win.keys; onActivated: search.forceActiveFocus() }
    Shortcut { sequence: "Ctrl+F"; enabled: !info.visible && !help.visible; onActivated: search.forceActiveFocus() }
    Shortcut { sequence: "Down"; enabled: win.keys; onActivated: win.move(1) }
    Shortcut { sequence: "Up"; enabled: win.keys; onActivated: win.move(-1) }
    Shortcut { sequence: "Return"; enabled: win.keys; onActivated: win.inspect(list.currentIndex) }
    Shortcut { sequence: "Escape"; enabled: win.keys && search.text.length>0; onActivated: search.clear() }

    component Mono: Text {
        color: win.paper
        font.family: "monospace"
        font.pixelSize: 12
        textFormat: Text.PlainText
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }
    component Key: Mono {
        id: key
        signal pressed()
        padding: 4
        color: hover.containsMouse ? win.acid : win.paper
        MouseArea {
            id: hover
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: key.pressed()
        }
    }
    component Barcode: Row {
        spacing: 2
        Repeater {
            model: [2,1,5,1,2,4,1,3,1,1,6,2,1,3,5,1,1,2,3,1,4,2,2]
            Rectangle {
                required property int modelData
                width: modelData; height: 19; color: win.ink
            }
        }
    }
    component Metric: ColumnLayout {
        id: meter
        required property int kind
        required property string label
        required property int value
        required property color tint
        required property string note
        required property string caption
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.margins: win.pad
        spacing: 6
        RowLayout {
            Layout.fillWidth: true
            Mono { text: "0"+(meter.kind+1); color: meter.tint; font.bold: true }
            Mono { text: meter.label; font.bold: true; font.pixelSize: 14 }
            Mono {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignRight
                text: meter.caption; color: win.dim
                font.pixelSize: win.narrow ? 10 : 12
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            Mono {
                text: meter.value<0 ? "—" : meter.value.toString().padStart(2,"0")+"%"
                font.family: "sans-serif"; font.weight: Font.Black
                font.pixelSize: win.narrow ? 28 : 36
                font.letterSpacing: -1.6
                Layout.preferredHeight: 39
            }
            Row {
                id: graph
                Layout.fillWidth: true; Layout.preferredHeight: 30
                spacing: meter.kind===0 ? 3 : 2
                clip: true
                Repeater {
                    id: segments
                    model: meter.kind===0 ? win.d.cores.length : 32
                    Rectangle {
                        id: segment
                        required property int index
                        readonly property int load: meter.kind===0 ? win.d.cores[index] ?? 0 : meter.value
                        width: Math.max(1,(graph.width+graph.spacing)/segments.count-graph.spacing)
                        height: graph.height; color: win.track
                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: meter.kind===0 ? Math.max(0,Math.ceil(parent.height*segment.load/100))
                                : segment.index<Math.round(segment.load*0.32) ? parent.height : 0
                            color: meter.tint
                        }
                        HoverHandler { id: pointer }
                        ToolTip.visible: pointer.hovered && meter.kind===0
                        ToolTip.text: "CPU "+index+" / "+(load<0 ? "—" : load+"%")
                    }
                }
            }
        }
        Mono { Layout.fillWidth: true; text: meter.note; color: meter.tint; font.pixelSize: win.narrow ? 11 : 12 }
    }
    component Field: Mono {
        id: field
        required property string column
        required property string label
        required property string value
        required property bool header
        required property bool picked
        property bool numeric: true
        property color tint: win.paper
        readonly property bool sorted: win.tasks.sortKey===column
        Layout.fillHeight: true
        horizontalAlignment: numeric ? Text.AlignRight : Text.AlignLeft
        font.bold: header || picked
        font.pixelSize: header ? 11 : 12
        text: header ? label+(sorted ? (win.tasks.ascending ? " ↑" : " ↓") : "") : value
        color: picked ? win.accentInk : header ? (sorted || tap.containsMouse ? win.acid : win.dim) : tint
        MouseArea {
            id: tap
            anchors.fill: parent
            enabled: field.header
            hoverEnabled: enabled
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                win.tasks.sortBy(field.column)
                list.positionViewAtBeginning()
                list.currentIndex=0
                root.forceActiveFocus()
            }
        }
    }
    component ProcessLine: Rectangle {
        id: line
        property bool header: false
        property bool picked: false
        property var entry: ({})
        color: picked ? win.acid : header ? win.track : win.ink
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: win.pad; anchors.rightMargin: win.pad+6
            spacing: win.narrow ? 10 : 20
            Field {
                header: line.header; picked: line.picked
                column: "pid"; label: "PID"; value: String(line.entry.pid ?? "")
                Layout.preferredWidth: 56; numeric: false; tint: win.dim
            }
            Field {
                header: line.header; picked: line.picked
                column: "name"; label: qsTr("PROCESS"); value: line.entry.name ?? ""
                numeric: false; Layout.fillWidth: true
            }
            Field {
                header: line.header; picked: line.picked
                column: "user"; label: qsTr("USER"); value: line.entry.user ?? ""
                Layout.preferredWidth: win.narrow ? 85 : 130; numeric: false; tint: win.dim
            }
            Field {
                header: line.header; picked: line.picked
                column: "threads"; label: qsTr("THREADS"); value: String(line.entry.threads ?? "")
                Layout.preferredWidth: 76
            }
            Field {
                header: line.header; picked: line.picked
                column: "cpu"; label: "CPU %"; value: line.entry.cpu>=0 ? win.num(line.entry.cpu) : "—"
                Layout.preferredWidth: 70; tint: line.entry.cpu>0 ? win.acid : win.dim
            }
            Field {
                header: line.header; picked: line.picked
                column: "rss"; label: "RSS MiB"; value: win.num(line.entry.rss ?? 0)
                Layout.preferredWidth: 85; tint: win.ice
            }
            Field {
                visible: !win.narrow
                header: line.header; picked: line.picked
                Layout.preferredWidth: 90
                column: "ticks"; label: qsTr("CPU TIME"); value: line.entry.runtime ?? ""
                tint: win.dim
            }
        }
    }
    ColumnLayout {
        id: root
        anchors.fill: parent
        focus: true
        LayoutMirroring.enabled: win.rtl
        LayoutMirroring.childrenInherit: true
        spacing: 0
        Rectangle {
            Layout.fillWidth: true; Layout.preferredHeight: 46
            color: win.paper
            RowLayout {
                anchors.fill: parent
                anchors.rightMargin: win.pad
                spacing: 14
                Rectangle {
                    color: win.acid
                    Layout.preferredWidth: 163; Layout.fillHeight: true
                    Row {
                        anchors.centerIn: parent
                        spacing: 10
                        Row {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2
                            Repeater {
                                model: [9,20,30,13,22,8]
                                Rectangle {
                                    required property int modelData
                                    width: 4; height: modelData
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: win.accentInk
                                }
                            }
                        }
                        Mono {
                            text: "PULSE"; color: win.accentInk
                            font.family: "sans-serif"; font.weight: Font.Black
                            font.pixelSize: 32; font.letterSpacing: -1.8
                        }
                    }
                }
                Row {
                    spacing: 4
                    Repeater {
                        model: 4
                        Rectangle { width: 4; height: 22; rotation: 23; color: win.ink }
                    }
                }
                Mono { text: "SYS / 01"; color: win.ink; font.bold: true; visible: !win.narrow }
                Item { Layout.fillWidth: true }
                Barcode {}
                Mono { text: win.paused ? qsTr("Ⅱ PAUSED") : qsTr("● LIVE"); color: win.ink; font.bold: true }
                Mono { text: win.d.clock; font.pixelSize: 15; color: win.ink; font.bold: true }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: false
            spacing: 0
            Metric {
                objectName: "cpu"; kind: 0; label: "CPU"; tint: win.acid; value: win.d.cpu
                caption: (win.d.model || "—").replace("Intel Core ","")
                note: (win.d.temp ? win.d.temp+"°C" : "—°C")+"  /  "+qsTr("Threads: %1").arg(win.d.cores.length)
            }
            Rectangle { Layout.fillHeight: true; implicitWidth: 1; color: win.track }
            Metric {
                kind: 1; label: "GPU"; tint: win.ice; value: win.d.gpu
                caption: value<0 ? qsTr("Unavailable") : win.d.card
                note: value<0 ? "nvidia-smi: —" : win.d.gpuTemp+"°C / VRAM "+win.num(win.d.vram)+" / "+win.num(win.d.capacity)+" GiB"
            }
            Rectangle { Layout.fillHeight: true; implicitWidth: 1; color: win.track }
            Metric {
                kind: 2; label: "RAM"; tint: win.hot; value: win.d.ram
                caption: value<0 ? qsTr("Unavailable") : qsTr("Available: %1 GiB").arg(win.num(win.d.total-win.d.used))
                note: value<0 ? "/proc/meminfo: —" : win.num(win.d.used)+" / "+win.num(win.d.total)+" GiB"
            }
        }
        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: win.paper }
        RowLayout {
            Layout.fillWidth: true; Layout.preferredHeight: 44
            Layout.leftMargin: win.pad; Layout.rightMargin: win.pad
            spacing: 10
            Mono { text: "04"; color: win.acid; font.bold: true }
            Mono { text: qsTr("PROCESSES"); font.family: "sans-serif"; font.weight: Font.Black; font.pixelSize: 17 }
            Mono {
                text: search.text ? list.count+"/"+win.tasks.total : String(win.tasks.total)
                color: win.accentInk; leftPadding: 6; rightPadding: 6; font.bold: true
                Rectangle { anchors.fill: parent; color: win.acid; z: -1 }
            }
            Item { Layout.fillWidth: true }
            Rectangle {
                Layout.preferredWidth: win.narrow ? 220 : 285; Layout.preferredHeight: 27
                color: win.ink; border.color: search.activeFocus ? win.acid : win.dim
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 7; anchors.rightMargin: 5
                    Mono { text: "[/]"; color: win.acid }
                    TextInput {
                        id: search
                        objectName: "search"
                        Layout.fillWidth: true; Layout.fillHeight: true
                        font.family: "monospace"; font.pixelSize: 12
                        color: win.paper; selectionColor: win.acid; selectedTextColor: win.accentInk
                        clip: true; verticalAlignment: TextInput.AlignVCenter
                        Mono { anchors.fill: parent; visible: !search.text; color: win.dim; text: qsTr("Name, PID, user") }
                        onTextChanged: {
                            win.tasks.search(text)
                            list.currentIndex=0
                            list.positionViewAtBeginning()
                        }
                        Keys.onEscapePressed: { clear(); root.forceActiveFocus() }
                        onAccepted: { root.forceActiveFocus(); win.inspect(0) }
                    }
                    Key { text: "×"; visible: search.text.length>0; onPressed: { search.clear(); root.forceActiveFocus() } }
                }
            }
        }
        ProcessLine { header: true; Layout.fillWidth: true; Layout.preferredHeight: 25 }
        ListView {
            id: list
            objectName: "list"
            Layout.fillWidth: true; Layout.fillHeight: true
            Layout.preferredHeight: 360
            clip: true
            model: win.rows.length
            keyNavigationEnabled: false
            highlightMoveDuration: 0
            ScrollBar.vertical: ScrollBar { width: 7 }
            delegate: ProcessLine {
                id: row
                required property int index
                width: list.width; height: 24
                entry: win.rows[index] ?? ({})
                picked: ListView.isCurrentItem
                color: picked ? win.acid : hit.containsMouse ? win.track : index%2 ? Qt.tint(win.ink,Qt.alpha(win.paper,0.035)) : win.ink
                MouseArea {
                    id: hit
                    anchors.fill: parent; hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.forceActiveFocus()
                        list.currentIndex=row.index
                        win.inspect(row.index)
                    }
                }
            }
            Mono {
                anchors.centerIn: parent
                visible: !list.count
                text: win.tasks.total ? qsTr("No matching processes") : qsTr("Unavailable")
                color: win.dim
            }
        }
        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: win.track }
        RowLayout {
            Layout.fillWidth: true; Layout.preferredHeight: 35
            Layout.leftMargin: win.pad-4; Layout.rightMargin: win.pad-4
            spacing: 10
            Key { text: win.paused ? qsTr("[SPACE] Resume") : qsTr("[SPACE] Pause"); onPressed: win.paused = !win.paused }
            Key { text: qsTr("[ENTER] Details"); onPressed: win.inspect(list.currentIndex) }
            Key { text: qsTr("[T] Palette"); onPressed: win.desktop = !win.desktop }
            Item { Layout.fillWidth: true }
            Key { text: qsTr("[?] Keys"); onPressed: help.open() }
            Key { text: qsTr("[Q] Quit"); onPressed: Qt.quit() }
        }
    }
    component Panel: Popup {
        anchors.centerIn: Overlay.overlay
        modal: true; focus: true; padding: 20
        background: Rectangle { color: win.ink; border.color: win.acid; border.width: 1; radius: theme.radius }
    }
    Panel {
        id: info
        objectName: "info"
        width: 418
        contentItem: ColumnLayout {
            LayoutMirroring.enabled: win.rtl
            LayoutMirroring.childrenInherit: true
            spacing: 10
            RowLayout {
                Mono { text: win.detail.name ?? qsTr("Process ended"); color: win.acid; font.pixelSize: 19; font.bold: true; Layout.fillWidth: true }
                Key { text: qsTr("[ESC] Close"); onPressed: info.close() }
            }
            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: win.track }
            Repeater {
                model: win.detail.id ? [
                    ["PID / PPID", win.detail.pid+" / "+win.detail.ppid],
                    [qsTr("USER"),win.detail.user],
                    [qsTr("State"),win.detail.state],
                    [qsTr("THREADS"),win.detail.threads],
                    ["CPU",win.detail.cpu>=0 ? win.num(win.detail.cpu)+"%" : "—"],
                    ["RSS / VIRT",win.num(win.detail.rss)+" / "+win.num(win.detail.vm)+" MiB"],
                    ["NICE",win.detail.nice],
                    [qsTr("CPU TIME"),win.detail.runtime],
                    [qsTr("Elapsed"),win.detail.age]
                ] : []
                RowLayout {
                    required property var modelData
                    Mono { text: parent.modelData[0]; color: win.dim; Layout.fillWidth: true }
                    Mono { text: String(parent.modelData[1]); font.bold: true }
                }
            }
        }
    }
    Panel {
        id: help
        objectName: "help"
        contentItem: Column {
            spacing: 12
            Mono { text: "PULSE / "+qsTr("[?] Keys"); color: win.acid }
            Mono { text: qsTr("[SPACE] Pause")+" / "+qsTr("[SPACE] Resume") }
            Mono { text: qsTr("[/] Search by name, PID or user") }
            Mono { text: "↑ ↓   "+qsTr("[ENTER] Details") }
            Mono { text: qsTr("Click a column to sort. CPU: 100% = one thread.") }
            Mono { text: qsTr("[T] Palette")+"   ACID ↔ OMARCHY" }
            Mono { text: qsTr("[Q] Quit") }
            Key { text: qsTr("[ESC] Close"); color: win.acid; onPressed: help.close() }
        }
    }
}
