import QtQuick 2.15
import QtQuick.Window 2.15

Window {
    id: root
    visible: true
    width: 480
    height: 200
    title: "Hello World"

    SystemPalette {
        id: palette
        colorGroup: SystemPalette.Active
    }

    color: palette.window

    Rectangle {
        anchors.fill: parent
        color: root.color

        Text {
            anchors.centerIn: parent
            text: "Hello, World from QML + C++"
            font.pointSize: 20
        }
    }
}

