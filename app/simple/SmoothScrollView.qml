import QtQuick
import QtQuick.Controls

ScrollView {
    id: view

    readonly property Flickable viewport: contentItem as Flickable
    ScrollBar.vertical.onSizeChanged: scroll.stop()

    // Keep the wheel area outside the scrollable content. On Wayland both
    // wheel steps and gestures can come from the same TouchPad device.
    readonly property MouseArea wheelArea: MouseArea {
        parent: view
        anchors.fill: parent
        z: 1
        acceptedButtons: Qt.NoButton
        scrollGestureEnabled: false
        enabled: view.enabled && !view.ScrollBar.vertical.pressed && !view.viewport.moving

        onEnabledChanged: if (!enabled) scroll.stop()
        onWheel: event => {
            // Let Qt handle pixel scrolling and touchpad gestures.
            if (event.pixelDelta.y || event.phase !== Qt.NoScrollPhase || !event.angleDelta.y) {
                scroll.stop()
                event.accepted = false
                return
            }

            // Match Qt's 24 pixels per line and 120 angle units per wheel step.
            const pixels = -event.angleDelta.y / 120 * Application.styleHints.wheelScrollLines * 24
            scroll.moveBy(pixels)
        }
    }

    readonly property FrameAnimation wheelAnimation: FrameAnimation {
        id: scroll
        readonly property real stepDuration: 0.26 // seconds
        property real destination: 0
        property var steps: []

        function moveBy(pixels) {
            const pane = view.viewport
            const top = pane.originY - pane.topMargin
            const bottom = pane.originY + pane.contentHeight + pane.bottomMargin - pane.height
            if (bottom <= top || !pixels)
                return

            if (!running || (destination - pane.contentY) * pixels < 0) {
                destination = pane.contentY
                steps = []
            }
            const next = Math.max(top, Math.min(bottom, destination + pixels))
            if (next === destination)
                return

            // Combine events from high-resolution wheels within the same frame.
            const last = steps[steps.length - 1]
            if (last && last.progress === 0)
                last.distance += next - destination
            else
                steps.push({ distance: next - destination, progress: 0 })
            destination = next
            if (!running)
                start()
        }

        onTriggered: {
            // Overlap steps using smoothstep so each starts and ends at zero speed.
            let remaining = 0
            for (const step of steps) {
                step.progress = Math.min(1, step.progress + frameTime / stepDuration)
                const t = 1 - step.progress
                remaining += step.distance * t * t * (3 - 2 * t)
            }
            while (steps.length && steps[0].progress >= 1)
                steps.shift()
            view.viewport.contentY = destination - remaining
            if (!steps.length)
                stop()
        }
    }

    readonly property Binding activeBinding: Binding {
        target: view.ScrollBar.vertical
        property: "active"
        value: true
        when: scroll.running
    }
}
