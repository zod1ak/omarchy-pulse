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
    readonly property color ink: desktop ? theme.background : "#10110e"
    readonly property color paper: desktop ? theme.foreground : "#efefe7"
    readonly property color acid: desktop ? theme.accent : "#c0ff32"
    readonly property color accentInk: desktop ? theme.accentForeground : ink
    readonly property color dim: Qt.tint(ink,Qt.alpha(paper,0.68))
    readonly property color track: Qt.tint(ink,Qt.alpha(paper,0.13))
    readonly property real u: Math.min(width/940,height/660)
    readonly property int pad: Math.round(24*u)
    readonly property var d: backend.data
    readonly property bool rtl: Qt.application.layoutDirection === Qt.RightToLeft
    color: ink
    Material.theme: desktop && theme.light ? Material.Light : Material.Dark
    Material.accent: acid
    Material.background: ink
    Material.foreground: paper
    function sizeText(a: real,b: real): string {
        const locale = Qt.locale(translator.language)
        return a.toLocaleString(locale,"f",1)+" / "+b.toLocaleString(locale,"f",1)+" GiB"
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
    Shortcut { sequence: "Space"; onActivated: win.paused = !win.paused }
    Shortcut { sequence: "T"; onActivated: win.desktop = !win.desktop }
    Shortcut { sequence: "Q"; onActivated: Qt.quit() }
    Shortcut { sequence: "?"; onActivated: help.visible ? help.close() : help.open() }

    component Mono: Text {
        color: win.paper
        font.family: "monospace"
        font.bold: true
        font.pixelSize: Math.max(12,Math.round(15*win.u))
        verticalAlignment: Text.AlignVCenter
    }
    component Meter: Row {
        id: meter
        required property int value
        required property real px
        Mono {
            text: meter.value < 0 ? "—" : meter.value.toString().padStart(2,"0")
            font.family: "sans-serif"; font.weight: Font.Black
            font.pixelSize: meter.px
            font.letterSpacing: -meter.px*0.07
            height: meter.px
        }
        Mono {
            text: "%"
            color: win.acid
            font.pixelSize: meter.px*0.39
            topPadding: meter.px*0.1
            leftPadding: meter.px*0.09
        }
    }
    component Tag: RowLayout {
        required property string number
        required property string label
        property string info
        id: tag
        spacing: 12*win.u
        Mono {
            text: tag.number
            color: win.accentInk
            padding: 4*win.u
            leftPadding: 8*win.u; rightPadding: leftPadding
            Rectangle { anchors.fill: parent; color: win.acid; z: -1 }
        }
        Mono { text: tag.label; font.pixelSize: 26*win.u }
        Mono {
            Layout.fillWidth: true
            text: tag.info; color: win.dim
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideRight
        }
    }
    component Tile: ColumnLayout {
        id: tile
        required property bool gpu
        readonly property int load: gpu ? win.d.gpu : win.d.ram
        Layout.fillWidth: true; Layout.fillHeight: true
        Layout.preferredWidth: 1
        Layout.margins: win.pad
        spacing: 0
        Tag {
            Layout.fillWidth: true
            number: tile.gpu ? "02" : "03"
            label: tile.gpu ? "GPU" : "RAM"
            info: tile.load<0 ? qsTr("Unavailable") : tile.gpu ? win.d.card
                : qsTr("Available: %1 GiB").arg((win.d.total-win.d.used).toLocaleString(Qt.locale(translator.language),"f",1))
        }
        RowLayout {
            Layout.fillWidth: true; Layout.fillHeight: true
            Meter { value: tile.load; px: 96*win.u }
            Item { Layout.fillWidth: true }
            Mono {
                visible: tile.gpu && tile.load>=0
                text: win.d.gpuTemp ? win.d.gpuTemp+"°C" : "—°C"
                font.pixelSize: 24*win.u
            }
        }
        Row {
            id: strip
            Layout.fillWidth: true
            Layout.preferredHeight: 30*win.u
            spacing: 3*win.u
            Repeater {
                model: 40
                Rectangle {
                    required property int index
                    width: (strip.width-39*strip.spacing)/40
                    height: strip.height
                    color: index < Math.round(tile.load*0.4) ? win.acid : win.track
                }
            }
        }
        Mono {
            topPadding: 12*win.u
            color: win.dim
            text: tile.load<0 ? (tile.gpu ? "nvidia-smi: —" : "/proc/meminfo: —")
                : tile.gpu ? "VRAM  "+win.sizeText(win.d.vram,win.d.capacity)
                           : "RAM   "+win.sizeText(win.d.used,win.d.total)
        }
    }
    component Key: Mono {
        id: key
        signal pressed()
        padding: 5
        color: hover.containsMouse ? win.acid : win.paper
        MouseArea {
            id: hover
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: key.pressed()
        }
    }
    ColumnLayout {
        anchors.fill: parent
        LayoutMirroring.enabled: win.rtl
        LayoutMirroring.childrenInherit: true
        spacing: 0
        Rectangle {
            Layout.fillWidth: true; Layout.preferredHeight: 100*win.u
            color: win.acid
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: win.pad; anchors.rightMargin: win.pad
                spacing: 16*win.u
                Item {
                    Layout.preferredWidth: 68*win.u
                    Layout.preferredHeight: 64*win.u
                    Row {
                        anchors.centerIn: parent
                        spacing: 4*win.u
                        Repeater {
                            model: [18,36,64,28,46,16]
                            Rectangle {
                                required property int modelData
                                color: win.accentInk
                                width: 8*win.u; height: modelData*win.u
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                    }
                }
                Mono {
                    text: "PULSE"
                    Layout.preferredHeight: 90*win.u
                    font.family: "sans-serif"; font.weight: Font.Black
                    font.pixelSize: 76*win.u; font.letterSpacing: -5*win.u
                    color: win.accentInk
                }
                Item { Layout.fillWidth: true }
                Column {
                    Mono {
                        anchors.right: parent.right
                        text: win.paused ? qsTr("Ⅱ PAUSED") : qsTr("● LIVE")
                        color: win.accentInk
                    }
                    Mono { text: win.d.clock; font.pixelSize: 30*win.u; color: win.accentInk }
                }
            }
        }
        RowLayout {
            Layout.fillHeight: true; Layout.fillWidth: true
            Layout.preferredHeight: 230
            Layout.margins: win.pad
            spacing: win.pad
            ColumnLayout {
                Layout.preferredWidth: 308*win.u
                Layout.fillHeight: true
                spacing: 0
                Tag {
                    number: "01"; label: "CPU"
                    Layout.fillWidth: true
                    info: win.d.temp ? win.d.temp+"°C" : "—°C"
                }
                Meter { objectName: "cpu"; value: win.d.cpu; px: 134*win.u; Layout.alignment: Qt.AlignVCenter }
                Mono { text: win.d.model || "—"; color: win.dim; Layout.fillWidth: true; elide: Text.ElideRight }
            }
            Row {
                id: bars
                Layout.fillWidth: true; Layout.fillHeight: true
                spacing: 7*win.u
                Repeater {
                    id: processors
                    model: win.d.cores
                    ColumnLayout {
                        id: core
                        required property int index
                        required property int modelData
                        width: (bars.width+bars.spacing)/processors.count-bars.spacing
                        height: bars.height
                        spacing: 6*win.u
                        Mono {
                            Layout.alignment: Qt.AlignHCenter
                            text: core.modelData<0 ? "–" : core.modelData
                            color: win.acid
                        }
                        Column {
                            id: stack
                            Layout.fillHeight: true; Layout.fillWidth: true
                            spacing: 3*win.u
                            Repeater {
                                model: 20
                                Rectangle {
                                    required property int index
                                    width: stack.width; height: (stack.height-19*stack.spacing)/20
                                    color: 20-index<=Math.ceil(core.modelData/5) ? win.acid : win.track
                                }
                            }
                        }
                        Mono {
                            Layout.alignment: Qt.AlignHCenter
                            text: core.index.toString().padStart(2,"0")
                            color: win.dim
                        }
                    }
                }
            }
        }
        Rectangle { Layout.fillWidth: true; implicitHeight: 2; color: win.paper }
        RowLayout {
            Layout.fillWidth: true; Layout.fillHeight: true
            Layout.preferredHeight: 250
            spacing: 0
            Tile { gpu: true }
            Rectangle { Layout.fillHeight: true; implicitWidth: 2; color: win.paper }
            Tile { gpu: false }
        }
        Rectangle { Layout.fillWidth: true; implicitHeight: 2; color: win.paper }
        RowLayout {
            Layout.fillWidth: true; Layout.preferredHeight: 54*win.u
            Layout.leftMargin: win.pad-5; Layout.rightMargin: win.pad-5
            spacing: win.pad
            Key { text: win.paused ? qsTr("[SPACE] Resume") : qsTr("[SPACE] Pause"); onPressed: win.paused = !win.paused }
            Key { text: qsTr("[T] Palette"); onPressed: win.desktop = !win.desktop }
            Item { Layout.fillWidth: true }
            Key { text: qsTr("[?] Keys"); onPressed: help.open() }
            Key { text: qsTr("[Q] Quit"); onPressed: Qt.quit() }
        }
    }
    Popup {
        id: help
        objectName: "help"
        anchors.centerIn: Overlay.overlay
        modal: true; focus: true; padding: 30
        background: Rectangle { color: win.ink; border.color: win.acid; border.width: 2; radius: theme.radius }
        contentItem: Column {
            spacing: 14
            Mono { text: "PULSE / "+qsTr("[?] Keys"); color: win.acid }
            Mono { text: qsTr("[SPACE] Pause")+" / "+qsTr("[SPACE] Resume") }
            Mono { text: qsTr("[T] Palette")+"   ACID ↔ OMARCHY" }
            Mono { text: qsTr("[Q] Quit") }
            Mono { text: qsTr("[ESC] Close"); color: win.dim }
        }
    }
}
